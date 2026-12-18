"""Expression evaluator for matrices and scalars.

Grammar (the language's distinctive feature)::

    expr     := assignment | additive
    additive := term (('+' | '-') term)*
    term     := factor ('*' factor)*
    factor   := ('-' | '+') factor | primary
    primary  := NUMBER | IDENT | IDENT '(' args ')'
              | '(' expr ')' | matrix_literal
    matrix_literal := '[' row (',' row)* ']'
    row      := '[' expr (',' expr)* ']'
    assignment := IDENT '=' expr        (top level only)

``*`` is matrix multiplication, or scalar scaling when one side is a
scalar.  Scalars are plain ``float`` values and matrices are
:class:`~eigen.Matrix` values; mixing them in ``+``/``-`` is an error.
Functions: ``det(M)``, ``inv(M)``/``inverse(M)`` and
``transpose(M)``/``T(M)``/``tr(M)``.
"""

from __future__ import annotations

import math
import re
import threading
from collections import namedtuple

from . import EigenError, Matrix, determinant, format_number, inverse, transpose

__all__ = ["evaluate", "format_value"]

# Serialises evaluate() so concurrent calls sharing one env dict cannot
# lose read-modify-write updates. RLock allows safe re-entry.
_EVALUATE_LOCK = threading.RLock()

_Token = namedtuple("_Token", ("kind", "value"))

_NUMBER_RE = re.compile(r"(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?")
_IDENT_RE = re.compile(r"[A-Za-z_][A-Za-z0-9_]*")
_SYMBOLS = "+-*()[],="

_FUNCTIONS = {
    "det": "det",
    "inv": "inverse",
    "inverse": "inverse",
    "transpose": "transpose",
    "t": "transpose",
    "tr": "transpose",
}


def _tokenize(text: str):
    tokens = []
    pos = 0
    while pos < len(text):
        ch = text[pos]
        if ch.isspace():
            pos += 1
            continue
        match = _NUMBER_RE.match(text, pos)
        if match:
            raw = match.group(0)
            try:
                value = float(raw)
            except OverflowError as exc:
                raise EigenError(f"number out of range: {raw!r}") from exc
            if not math.isfinite(value):
                raise EigenError(f"number out of range: {raw!r}")
            tokens.append(_Token("number", value))
            pos = match.end()
            continue
        match = _IDENT_RE.match(text, pos)
        if match:
            tokens.append(_Token("ident", match.group(0)))
            pos = match.end()
            continue
        if ch in _SYMBOLS:
            tokens.append(_Token(ch, ch))
            pos += 1
            continue
        raise EigenError(f"syntax error: unexpected character {ch!r}")
    tokens.append(_Token("eof", None))
    return tokens


def _type_name(value) -> str:
    return "matrix" if isinstance(value, Matrix) else "scalar"


def _require_finite(value):
    """Return ``value`` if finite, else raise EigenError (overflow)."""
    if not math.isfinite(value):
        raise EigenError("numeric result is not finite (overflow)")
    return value


def _require_finite_value(value):
    """Reject non-finite scalars / matrix entries before committing."""
    if isinstance(value, Matrix):
        for row in value:
            for entry in row:
                _require_finite(entry)
        return value
    if isinstance(value, (int, float)) and not isinstance(value, bool):
        try:
            converted = float(value)
        except OverflowError as exc:
            raise EigenError("numeric result is not finite (overflow)") from exc
        _require_finite(converted)
        return value
    return value


def _add_values(a, b, op: str):
    if op == "+":
        if isinstance(a, float) and isinstance(b, float):
            return _require_finite(a + b)
        if isinstance(a, Matrix) and isinstance(b, Matrix):
            return a + b
    else:
        if isinstance(a, float) and isinstance(b, float):
            return _require_finite(a - b)
        if isinstance(a, Matrix) and isinstance(b, Matrix):
            return a - b
    raise EigenError(f"cannot apply '{op}' to {_type_name(a)} and {_type_name(b)}")


def _mul_values(a, b):
    if isinstance(a, float) and isinstance(b, float):
        return _require_finite(a * b)
    if isinstance(a, Matrix) and isinstance(b, Matrix):
        return a * b
    if isinstance(a, Matrix) and isinstance(b, float):
        return a * b
    if isinstance(a, float) and isinstance(b, Matrix):
        return a * b
    raise EigenError(f"cannot multiply {_type_name(a)} by {_type_name(b)}")


def _negate(value):
    if isinstance(value, Matrix):
        return -value
    if isinstance(value, float):
        return _require_finite(-value)
    raise EigenError(f"cannot negate {_type_name(value)}")


def _require_matrix(value, fn_name: str) -> Matrix:
    if not isinstance(value, Matrix):
        raise EigenError(f"{fn_name} expects a matrix, got a scalar")
    return value


class _Parser:
    def __init__(self, tokens, env):
        self.tokens = tokens
        self.pos = 0
        self.env = env

    def _peek(self, ahead=0):
        index = min(self.pos + ahead, len(self.tokens) - 1)
        return self.tokens[index]

    def _advance(self):
        token = self.tokens[self.pos]
        if token.kind != "eof":
            self.pos += 1
        return token

    def _expect(self, kind: str):
        token = self._peek()
        if token.kind != kind:
            found = "end of expression" if token.kind == "eof" else repr(token.value)
            raise EigenError(f"syntax error: expected {kind!r}, found {found}")
        return self._advance()

    def _at_end(self) -> bool:
        return self._peek().kind == "eof"

    def parse(self):
        if self._at_end():
            raise EigenError("syntax error: empty expression")
        # Top-level assignment: IDENT '=' expr
        if self._peek().kind == "ident" and self._peek(1).kind == "=":
            name = self._advance().value
            self._advance()  # '='
            value = self._parse_expr()
            if not self._at_end():
                raise EigenError(
                    f"syntax error: unexpected {self._peek().value!r} "
                    "after expression"
                )
            _require_finite_value(value)
            self.env[name] = value
            return value
        value = self._parse_expr()
        if not self._at_end():
            raise EigenError(
                f"syntax error: unexpected {self._peek().value!r} "
                "after expression"
            )
        return value

    def _parse_expr(self):
        value = self._parse_term()
        while self._peek().kind in ("+", "-"):
            op = self._advance().kind
            rhs = self._parse_term()
            value = _add_values(value, rhs, op)
        return value

    def _parse_term(self):
        value = self._parse_factor()
        while self._peek().kind == "*":
            self._advance()
            rhs = self._parse_factor()
            value = _mul_values(value, rhs)
        return value

    def _parse_factor(self):
        if self._peek().kind == "-":
            self._advance()
            return _negate(self._parse_factor())
        if self._peek().kind == "+":
            self._advance()
            return self._parse_factor()
        return self._parse_primary()

    def _parse_primary(self):
        token = self._peek()
        if token.kind == "number":
            self._advance()
            return float(token.value)
        if token.kind == "ident":
            if self._peek(1).kind == "(":
                return self._parse_call()
            self._advance()
            name = token.value
            if name not in self.env:
                raise EigenError(f"undefined variable {name!r}")
            value = self.env[name]
            if isinstance(value, bool):
                raise EigenError(f"invalid value for variable {name!r}")
            if isinstance(value, int):
                try:
                    converted = float(value)
                except OverflowError as exc:
                    raise EigenError(
                        f"invalid value for variable {name!r}"
                    ) from exc
                return _require_finite(converted)
            if isinstance(value, float):
                return _require_finite(value)
            if isinstance(value, Matrix):
                return value
            raise EigenError(f"invalid value for variable {name!r}")
        if token.kind == "(":
            self._advance()
            value = self._parse_expr()
            self._expect(")")
            return value
        if token.kind == "[":
            return self._parse_matrix_literal()
        found = "end of expression" if token.kind == "eof" else repr(token.value)
        raise EigenError(f"syntax error: unexpected {found}")

    def _parse_call(self):
        name = self._advance().value
        fn = _FUNCTIONS.get(name.lower())
        self._expect("(")
        if fn is None:
            raise EigenError(f"unknown function {name!r}")
        args = []
        if self._peek().kind != ")":
            args.append(self._parse_expr())
            while self._peek().kind == ",":
                self._advance()
                args.append(self._parse_expr())
        self._expect(")")
        if len(args) != 1:
            raise EigenError(
                f"{name} expects one argument, got {len(args)}"
            )
        matrix = _require_matrix(args[0], name)
        if fn == "det":
            try:
                det_value = float(determinant(matrix))
            except OverflowError as exc:
                raise EigenError(
                    "numeric result is not finite (overflow)"
                ) from exc
            return _require_finite(det_value)
        if fn == "inverse":
            return inverse(matrix)
        return transpose(matrix)

    def _parse_matrix_literal(self) -> Matrix:
        self._expect("[")
        if self._peek().kind == "]":
            raise EigenError("matrix literal must be non-empty")
        rows = []
        while True:
            self._expect("[")
            if self._peek().kind == "]":
                raise EigenError("matrix rows must be non-empty")
            row = []
            while True:
                entry = self._parse_expr()
                if isinstance(entry, Matrix) or isinstance(entry, bool):
                    raise EigenError("matrix entries must be scalars")
                try:
                    entry_value = float(entry)
                except (OverflowError, TypeError, ValueError) as exc:
                    raise EigenError(
                        "matrix entries must be scalars"
                    ) from exc
                row.append(_require_finite(entry_value))
                if self._peek().kind == ",":
                    self._advance()
                    continue
                break
            self._expect("]")
            rows.append(row)
            if self._peek().kind == ",":
                self._advance()
                continue
            break
        self._expect("]")
        return Matrix(rows)  # constructor rejects ragged literals


def evaluate(expr, env=None):
    """Evaluate ``expr`` against ``env`` and return a float or Matrix.

    ``env`` maps variable names to values; assignments (``A = expr``)
    store into it and also return the assigned value.  When ``env`` is
    omitted a fresh, throw-away environment is used.
    """
    with _EVALUATE_LOCK:
        if not isinstance(expr, str):
            raise EigenError("expression must be a string")
        if env is None:
            env = {}
        if not isinstance(env, dict):
            raise EigenError("env must be a dict")
        parser = _Parser(_tokenize(expr), env)
        return parser.parse()


def format_value(value) -> str:
    """Format a scalar or Matrix for display.

    Scalars use the shortest round-trip formatting of
    :func:`~eigen.format_number` (no trailing ``.0`` for integral
    values); matrices print rows space-separated on separate lines.
    """
    if isinstance(value, Matrix):
        return "\n".join(
            " ".join(format_number(v) for v in row) for row in value
        )
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        raise EigenError(
            f"cannot format value of type {type(value).__name__}"
        )
    return format_number(value)
