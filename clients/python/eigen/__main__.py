"""CLI / REPL entry point: ``python3 -m eigen [expr ...]``."""

from __future__ import annotations

import sys

from . import EigenError
from .expr import evaluate, format_value

__all__ = ["evaluate", "format_value", "main"]


def _run_repl(env) -> int:
    interactive = sys.stdin.isatty()
    while True:
        try:
            if interactive:
                line = input("eigen> ")
            else:
                line = sys.stdin.readline()
                if line == "":
                    break
        except EOFError:
            break
        except KeyboardInterrupt:
            if interactive:
                print()
                continue
            break
        text = line.strip()
        if not text:
            continue
        try:
            result = evaluate(text, env)
            print(format_value(result))
        except EigenError as exc:
            print(f"error: {exc}")
            continue
        except Exception as exc:  # defensive: REPL must continue
            print(f"error: {exc}")
            continue
    return 0


def main(argv=None) -> int:
    args = list(sys.argv[1:] if argv is None else argv)
    env = {}
    if not args:
        return _run_repl(env)
    for expr in args:
        try:
            result = evaluate(expr, env)
            print(format_value(result))
        except EigenError as exc:
            print(f"error: {exc}", file=sys.stderr)
            return 1
        except Exception as exc:  # defensive: report, do not traceback
            print(f"error: {exc}", file=sys.stderr)
            return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
