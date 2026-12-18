"""Eigen matrix calculator: pure-stdlib dense matrix library.

Matrices are built from a non-empty list of equally sized rows::

    >>> from eigen import Matrix
    >>> Matrix([[1, 2], [3, 4]]).rows
    2

All validation failures (ragged/empty operands, dimension mismatch,
non-square det/inverse, singular inverse) raise :class:`EigenError`.
"""

from __future__ import annotations

import math
import re
from typing import List, Sequence, Tuple, Union

__all__ = [
    "EigenError",
    "Matrix",
    "add",
    "sub",
    "mul",
    "scale",
    "transpose",
    "det",
    "determinant",
    "inverse",
    "inv",
    "parse_literal",
    "format_number",
]

Number = Union[int, float]

# Relative pivot tolerance: a pivot is treated as zero when its
# magnitude is at most PIVOT_TOL * max|a_ij| over the input matrix
# (scale-aware; see _pivot_tolerance).
PIVOT_TOL = 1e-12
DEFAULT_TOL = 1e-9


class EigenError(ValueError):
    """Raised for every Eigen validation or evaluation failure."""


def _is_number(value) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def _to_float(value, what: str = "matrix entry") -> float:
    # Error messages deliberately omit any representation of ``value``:
    # formatting a huge int (or an object with a hostile ``__repr__``)
    # can itself raise or hang, masking the real validation failure.
    if not _is_number(value):
        raise EigenError(f"{what} must be a number")
    try:
        result = float(value)
    except OverflowError as exc:
        raise EigenError(f"{what} must be finite") from exc
    if not math.isfinite(result):
        raise EigenError(f"{what} must be finite")
    return result


# Largest magnitude for which every integer is exactly representable
# as a float; integral values within this range print as ints.
_MAX_EXACT_INT = 2**53


def format_number(value) -> str:
    """Format a number using the shortest round-trip representation.

    Integral values within the exact-int range print without a
    trailing ``.0``; everything else uses ``repr``, so parsing the
    formatted text back yields exactly the same float.
    """
    number = _to_float(value, "value to format")
    if number == 0.0:  # also normalises -0.0
        return "0"
    if number == math.floor(number) and abs(number) <= _MAX_EXACT_INT:
        return str(int(number))
    return repr(number)


def _require_matrix(value, name: str = "operand") -> "Matrix":
    if not isinstance(value, Matrix):
        raise EigenError(f"{name} must be a Matrix, got {type(value).__name__}")
    return value


def _shape(matrix: "Matrix") -> str:
    return f"{matrix.rows}x{matrix.cols}"


class Matrix:
    """Dense matrix of floats built from a list of lists.

    ``Matrix([[1, 2], [3, 4]])`` is the primary constructor.  For
    parity with the C++/Java clients the flat form
    ``Matrix(rows, cols, [1, 2, 3, 4])`` is also accepted.
    """

    __slots__ = ("_data",)

    def __init__(self, rows_data=None, *args):
        if args:
            rows_data = self._reshape_flat(rows_data, args)
        if isinstance(rows_data, (str, bytes)) or not isinstance(
            rows_data, (list, tuple)
        ):
            raise EigenError("matrix must be built from a list of lists")
        if len(rows_data) == 0:
            raise EigenError("matrix must be non-empty")
        data: List[List[float]] = []
        cols = None
        for row in rows_data:
            if isinstance(row, (str, bytes)) or not isinstance(row, (list, tuple)):
                raise EigenError("each matrix row must be a list of numbers")
            if len(row) == 0:
                raise EigenError("matrix rows must be non-empty")
            if cols is None:
                cols = len(row)
            elif len(row) != cols:
                raise EigenError("ragged matrix: rows have different lengths")
            data.append([_to_float(v) for v in row])
        self._data = data

    @staticmethod
    def _reshape_flat(rows, args) -> List[List[float]]:
        if len(args) != 2:
            raise EigenError(
                "flat constructor expects Matrix(rows, cols, values)"
            )
        cols, values = args
        if (
            isinstance(rows, bool)
            or not isinstance(rows, int)
            or isinstance(cols, bool)
            or not isinstance(cols, int)
        ):
            raise EigenError("matrix dimensions must be integers")
        if rows <= 0 or cols <= 0:
            raise EigenError("matrix dimensions must be positive")
        if isinstance(values, (str, bytes)) or not isinstance(
            values, (list, tuple)
        ):
            raise EigenError("flat matrix values must be a list of numbers")
        if len(values) != rows * cols:
            raise EigenError(
                f"expected {rows * cols} values, got {len(values)}"
            )
        flat = [_to_float(v, "matrix entry") for v in values]
        return [flat[i * cols : (i + 1) * cols] for i in range(rows)]

    # -- shape / access -------------------------------------------------
    @property
    def rows(self) -> int:
        return len(self._data)

    @property
    def cols(self) -> int:
        return len(self._data[0])

    def to_list(self) -> List[List[float]]:
        """Return a deep copy as a list of lists."""
        return [row[:] for row in self._data]

    # NumPy-style alias.
    def tolist(self) -> List[List[float]]:
        return self.to_list()

    def copy(self) -> "Matrix":
        return Matrix(self.to_list())

    def __getitem__(self, index):
        result = self._data[index]
        if isinstance(index, slice):
            return [row[:] for row in result]
        if isinstance(result, list):
            return result[:]
        return result

    def __iter__(self):
        for row in self._data:
            yield row[:]

    def __len__(self) -> int:
        return self.rows

    def __float__(self) -> float:
        if self.rows == 1 and self.cols == 1:
            return self._data[0][0]
        raise EigenError("only a 1x1 matrix can be converted to a float")

    # -- constructors / literals ----------------------------------------
    @classmethod
    def from_rows(cls, rows_data: Sequence[Sequence[Number]]) -> "Matrix":
        return cls(rows_data)

    @classmethod
    def from_flat(
        cls, rows: int, cols: int, values: Sequence[Number]
    ) -> "Matrix":
        return cls(rows, cols, values)

    @classmethod
    def parse_literal(cls, literal: str) -> "Matrix":
        """Parse ``"1,2;3,4"`` (rows by ``;``, entries by ``,``).

        The bracketed form ``"[[1,2],[3,4]]"`` is accepted as well.
        """
        return parse_literal(literal)

    def format_literal(self) -> str:
        """Format back to the CLI literal form, e.g. ``"1,2;3,4"``."""
        return ";".join(
            ",".join(format_number(v) for v in row) for row in self._data
        )

    # Java-client parity name.
    def format(self) -> str:
        return self.format_literal()

    def to_literal(self) -> str:
        return self.format_literal()

    # -- comparison ------------------------------------------------------
    def __eq__(self, other):
        if isinstance(other, Matrix):
            return self._data == other._data
        if isinstance(other, (list, tuple)):
            try:
                return self._data == Matrix(other)._data
            except EigenError:
                return False
        return NotImplemented

    def __ne__(self, other):
        result = self.__eq__(other)
        if result is NotImplemented:
            return result
        return not result

    def __hash__(self) -> int:
        return hash(tuple(tuple(row) for row in self._data))

    def equals(self, other, tol: float = DEFAULT_TOL) -> bool:
        """True if ``other`` has the same shape and entries within ``tol``."""
        if isinstance(other, (list, tuple)):
            try:
                other = Matrix(other)
            except EigenError:
                return False
        if not isinstance(other, Matrix):
            return False
        tolerance = _to_float(tol, "tolerance")
        if tolerance < 0:
            raise EigenError("tolerance must be non-negative")
        if self.rows != other.rows or self.cols != other.cols:
            return False
        return all(
            abs(a - b) <= tolerance
            for row_a, row_b in zip(self._data, other._data)
            for a, b in zip(row_a, row_b)
        )

    def close_to(self, other, tol: float = DEFAULT_TOL) -> bool:
        return self.equals(other, tol)

    def approx_equal(self, other, tol: float = DEFAULT_TOL) -> bool:
        return self.equals(other, tol)

    def is_close_to(self, other, tol: float = DEFAULT_TOL) -> bool:
        return self.equals(other, tol)

    # -- operators --------------------------------------------------------
    def __add__(self, other):
        if not isinstance(other, Matrix):
            raise EigenError(
                f"cannot add Matrix and {type(other).__name__}"
            )
        return add(self, other)

    def __radd__(self, other):
        raise EigenError(f"cannot add {type(other).__name__} and Matrix")

    def __sub__(self, other):
        if not isinstance(other, Matrix):
            raise EigenError(
                f"cannot subtract {type(other).__name__} from Matrix"
            )
        return sub(self, other)

    def __rsub__(self, other):
        raise EigenError(f"cannot subtract Matrix from {type(other).__name__}")

    def __mul__(self, other):
        if isinstance(other, Matrix):
            return mul(self, other)
        if _is_number(other):
            return scale(self, other)
        raise EigenError(
            f"cannot multiply Matrix by {type(other).__name__}"
        )

    def __rmul__(self, other):
        if _is_number(other):
            return scale(self, other)
        raise EigenError(
            f"cannot multiply {type(other).__name__} by Matrix"
        )

    def __neg__(self) -> "Matrix":
        return scale(self, -1.0)

    def __pos__(self) -> "Matrix":
        return self.copy()

    # -- convenience methods delegating to the module functions ----------
    def transpose(self) -> "Matrix":
        return transpose(self)

    def det(self) -> float:
        return determinant(self)

    def determinant(self) -> float:
        return determinant(self)

    def inverse(self) -> "Matrix":
        return inverse(self)

    def inv(self) -> "Matrix":
        return inverse(self)

    # -- display -----------------------------------------------------------
    def __str__(self) -> str:
        return "\n".join(
            " ".join(format_number(v) for v in row) for row in self._data
        )

    def __repr__(self) -> str:
        return f"Matrix({self._data!r})"


# ---------------------------------------------------------------------------
# Operations
# ---------------------------------------------------------------------------


def add(a: Matrix, b: Matrix) -> Matrix:
    a = _require_matrix(a, "add operand a")
    b = _require_matrix(b, "add operand b")
    if a.rows != b.rows or a.cols != b.cols:
        raise EigenError(
            f"dimension mismatch in add: {_shape(a)} vs {_shape(b)}"
        )
    return Matrix(
        [
            [x + y for x, y in zip(row_a, row_b)]
            for row_a, row_b in zip(a._data, b._data)
        ]
    )


def sub(a: Matrix, b: Matrix) -> Matrix:
    a = _require_matrix(a, "sub operand a")
    b = _require_matrix(b, "sub operand b")
    if a.rows != b.rows or a.cols != b.cols:
        raise EigenError(
            f"dimension mismatch in sub: {_shape(a)} vs {_shape(b)}"
        )
    return Matrix(
        [
            [x - y for x, y in zip(row_a, row_b)]
            for row_a, row_b in zip(a._data, b._data)
        ]
    )


def mul(a, b) -> Matrix:
    """Matrix multiplication; a scalar on either side scales instead."""
    if _is_number(a) and isinstance(b, Matrix):
        return scale(b, a)
    if _is_number(b) and isinstance(a, Matrix):
        return scale(a, b)
    a = _require_matrix(a, "mul operand a")
    b = _require_matrix(b, "mul operand b")
    if a.cols != b.rows:
        raise EigenError(
            f"dimension mismatch in mul: {_shape(a)} vs {_shape(b)}"
        )
    result = [[0.0] * b.cols for _ in range(a.rows)]
    for i in range(a.rows):
        for k in range(a.cols):
            aik = a._data[i][k]
            if aik == 0.0:
                continue
            for j in range(b.cols):
                result[i][j] += aik * b._data[k][j]
    return Matrix(result)


def scale(a, scalar=None) -> Matrix:
    """Scale a matrix by a scalar: ``scale(m, 2.5)`` (order may swap)."""
    if isinstance(scalar, Matrix) and _is_number(a):
        a, scalar = scalar, a
    a = _require_matrix(a, "scale operand")
    factor = _to_float(scalar, "scalar")
    return Matrix([[v * factor for v in row] for row in a._data])


def transpose(a: Matrix) -> Matrix:
    a = _require_matrix(a, "transpose operand")
    return Matrix(
        [[a._data[i][j] for i in range(a.rows)] for j in range(a.cols)]
    )


def _require_square(a: Matrix, op: str) -> int:
    a = _require_matrix(a, f"{op} operand")
    if a.rows != a.cols:
        raise EigenError(f"{op} requires a square matrix, got {_shape(a)}")
    return a.rows


def _pivot_tolerance(data) -> float:
    """Scale-aware pivot threshold: ``PIVOT_TOL * max|a_ij|`` of the input.

    Returns 0.0 for an all-zero matrix, so a zero pivot satisfies
    ``pivot <= eps`` and is treated as singular (det 0 / no inverse).
    """
    max_abs = 0.0
    for row in data:
        for value in row:
            magnitude = abs(value)
            if magnitude > max_abs:
                max_abs = magnitude
    if max_abs == 0.0:
        return 0.0
    return PIVOT_TOL * max_abs


def _require_finite_augmented(aug) -> None:
    """Raise EigenError if any entry of the augmented matrix is non-finite."""
    for row in aug:
        for value in row:
            if not math.isfinite(value):
                raise EigenError("numeric result is not finite (overflow)")


def determinant(a: Matrix) -> float:
    """Determinant via Gaussian elimination with partial pivoting.

    A pivot whose magnitude is at most ``1e-12 * max|a_ij|`` (relative
    to the largest entry of the input) is treated as zero, so a
    well-scaled tiny matrix such as ``[[1e-13]]`` is not spuriously
    singular.  The pivot product is accumulated as a frexp
    mantissa/exponent pair, so intermediate overflow cannot occur
    regardless of pivot order; the final value is reassembled with
    :func:`math.ldexp` and an overflowing determinant raises
    :class:`EigenError`.
    """
    n = _require_square(a, "det")
    eps = _pivot_tolerance(a._data)
    m = [row[:] for row in a._data]
    sign = 1.0
    mantissa = 1.0
    exponent = 0
    for col in range(n):
        pivot = max(range(col, n), key=lambda r: abs(m[r][col]))
        if abs(m[pivot][col]) <= eps:
            return 0.0
        if pivot != col:
            m[col], m[pivot] = m[pivot], m[col]
            sign = -sign
        piv = m[col][col]
        if not math.isfinite(piv):
            raise EigenError("numeric result is not finite (overflow)")
        # Accumulate piv into (mantissa, exponent): piv = pm * 2**pe.
        pm, pe = math.frexp(piv)
        mantissa *= pm
        exponent += pe
        # Renormalise mantissa to [0.5, 1) in magnitude so the product
        # stays well away from overflow/underflow at every step.
        mantissa, me = math.frexp(mantissa)
        exponent += me
        for row in range(col + 1, n):
            factor = m[row][col] / piv
            if factor == 0.0:
                continue
            for j in range(col, n):
                m[row][j] -= factor * m[col][j]
    if not math.isfinite(mantissa):
        raise EigenError("numeric result is not finite (overflow)")
    try:
        return math.ldexp(sign * mantissa, exponent)
    except OverflowError as exc:
        raise EigenError("numeric result is not finite (overflow)") from exc


def det(a: Matrix) -> float:
    """Determinant of a square matrix, returned as a float scalar."""
    return determinant(a)


def inverse(a: Matrix) -> Matrix:
    """Inverse via Gauss-Jordan with partial pivoting.

    A pivot whose magnitude is at most ``1e-12 * max|a_ij|`` (relative
    to the largest entry of the input) is treated as zero, so a
    well-scaled tiny matrix such as ``[[1e-13]]`` still inverts.  The
    entire augmented matrix is checked for non-finite values after
    every normalisation/elimination step; intermediate overflow
    raises :class:`EigenError` rather than silently propagating.
    """
    n = _require_square(a, "inverse")
    eps = _pivot_tolerance(a._data)
    aug = [
        list(a._data[i]) + [1.0 if i == j else 0.0 for j in range(n)]
        for i in range(n)
    ]
    for col in range(n):
        pivot = max(range(col, n), key=lambda r: abs(aug[r][col]))
        if abs(aug[pivot][col]) <= eps:
            raise EigenError("singular matrix: no inverse exists")
        if pivot != col:
            aug[col], aug[pivot] = aug[pivot], aug[col]
        piv = aug[col][col]
        aug[col] = [v / piv for v in aug[col]]
        _require_finite_augmented(aug)
        for row in range(n):
            if row == col:
                continue
            factor = aug[row][col]
            if factor == 0.0:
                continue
            aug[row] = [
                v - factor * pv for v, pv in zip(aug[row], aug[col])
            ]
            _require_finite_augmented(aug)
    return Matrix([row[n:] for row in aug])


def inv(a: Matrix) -> Matrix:
    return inverse(a)


# ---------------------------------------------------------------------------
# CLI literal: "1,2;3,4" (entries by ',', rows by ';')
# ---------------------------------------------------------------------------


def _parse_entry(text: str) -> float:
    token = text.strip()
    if not token:
        raise EigenError("empty entry in matrix literal")
    try:
        return _to_float(float(token), "entry in matrix literal")
    except (ValueError, OverflowError) as exc:
        raise EigenError("bad number in matrix literal") from exc


_NUMBER_TOKEN = r"[+-]?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?"
# Full bracketed grammar: either rows of bracketed numbers separated by
# commas ("[[1,2],[3,4]]") or a single bracketed body with ';' row
# separators ("[1,2;3,4]"). Nothing else may appear in the input.
_BRACKETED_RE = re.compile(
    rf"\[\s*(?:"
    rf"\[\s*{_NUMBER_TOKEN}(?:\s*,\s*{_NUMBER_TOKEN})*\s*\]"
    rf"(?:\s*,\s*\[\s*{_NUMBER_TOKEN}(?:\s*,\s*{_NUMBER_TOKEN})*\s*\])*"
    rf"|{_NUMBER_TOKEN}(?:\s*,\s*{_NUMBER_TOKEN})*"
    rf"(?:\s*;\s*{_NUMBER_TOKEN}(?:\s*,\s*{_NUMBER_TOKEN})*)*"
    rf")\s*\]"
)
_BRACKETED_ROWS_RE = re.compile(r"\[([^\[\]]*)\]")


def parse_literal(literal: str) -> Matrix:
    """Parse a matrix literal such as ``"1,2;3,4"`` into a :class:`Matrix`.

    The bracketed form ``"[[1,2],[3,4]]"`` is also accepted.
    """
    if not isinstance(literal, str):
        raise EigenError("matrix literal must be a string")
    text = literal.strip()
    if not text:
        raise EigenError("empty matrix literal")
    if "[" in text or "]" in text:
        # Any bracketed input must match the bracketed grammar in full;
        # stray text between/around brackets is rejected, not discarded.
        if _BRACKETED_RE.fullmatch(text) is None:
            raise EigenError(f"bad matrix literal {literal!r}")
        if text[1:].lstrip().startswith("["):
            # Validated above, so extracting the inner rows is safe.
            row_texts = _BRACKETED_ROWS_RE.findall(text[1:-1])
        else:
            # Single bracketed form, e.g. "[1,2,3;4,5,6]".
            row_texts = text[1:-1].split(";")
    else:
        row_texts = text.split(";")
    rows = []
    for row_text in row_texts:
        if not row_text.strip():
            raise EigenError(f"empty row in matrix literal {literal!r}")
        rows.append(
            [_parse_entry(entry) for entry in row_text.split(",")]
        )
    return Matrix(rows)  # constructor rejects ragged rows


def __getattr__(name):
    # Lazily expose the expression evaluator without a circular import.
    if name in ("evaluate", "format_value"):
        from . import expr

        return getattr(expr, name)
    raise AttributeError(f"module {__name__!r} has no attribute {name!r}")


def __dir__():
    return sorted(list(globals()) + ["evaluate", "format_value"])
