"""Run the shared test vectors (../../../tests/vectors.txt) against the API."""

import math
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from eigen import (  # noqa: E402
    EigenError,
    Matrix,
    add,
    det,
    inverse,
    mul,
    parse_literal,
    scale,
    sub,
    transpose,
)

VECTORS_PATH = Path(__file__).resolve().parents[3] / "tests" / "vectors.txt"


def _tokenize(path):
    tokens = []
    for line in path.read_text().splitlines():
        stripped = line.strip()
        if stripped.startswith("#"):
            continue
        for token in stripped.split():
            if token.startswith("#"):
                break
            tokens.append(token)
    return tokens


def _parse_cases(tokens):
    cases = []
    pos = 0

    def take():
        nonlocal pos
        token = tokens[pos]
        pos += 1
        return token

    def take_matrix(tag):
        rows = int(take())
        cols = int(take())
        values = [float(take()) for _ in range(rows * cols)]
        return Matrix(
            [values[i * cols : (i + 1) * cols] for i in range(rows)]
        )

    while pos < len(tokens):
        keyword = take()
        if keyword != "case":
            raise AssertionError(f"expected 'case', got {keyword!r} at {pos}")
        name = take()
        op = take()
        status = take()
        tol = 1e-9
        scalar = None
        # Optional tol=/scalar= tokens follow the case header.
        while pos < len(tokens) and "=" in tokens[pos]:
            key, _, value = take().partition("=")
            if key == "tol":
                tol = float(value)
            elif key == "scalar":
                scalar = float(value)
            else:  # pragma: no cover - guards the shared file format
                raise AssertionError(f"unknown case option {key!r}")
        case = {"name": name, "op": op, "status": status, "tol": tol,
                "scalar": scalar, "a": None, "b": None, "expect": None}
        while True:
            tag = take()
            if tag == "end":
                break
            if tag == "a":
                case["a"] = take_matrix(tag)
            elif tag == "b":
                case["b"] = take_matrix(tag)
            elif tag == "expect":
                case["expect"] = take_matrix(tag)
            else:  # pragma: no cover
                raise AssertionError(f"unknown tag {tag!r} in case {name}")
        cases.append(case)
    return cases


def _run_case(case):
    op = case["op"]
    a, b = case["a"], case["b"]
    if op == "add":
        return add(a, b)
    if op == "sub":
        return sub(a, b)
    if op == "mul":
        return mul(a, b)
    if op == "scale":
        if case["scalar"] is None:
            raise AssertionError(f"scale case {case['name']} lacks scalar=")
        return scale(a, case["scalar"])
    if op == "transpose":
        return transpose(a)
    if op == "det":
        # The shared format expects a 1x1 matrix holding the determinant.
        return Matrix([[det(a)]])
    if op == "inverse":
        return inverse(a)
    raise AssertionError(f"unknown op {op!r}")  # pragma: no cover


class TestSharedVectors(unittest.TestCase):
    def test_all_vectors(self):
        self.assertTrue(VECTORS_PATH.exists(), f"missing {VECTORS_PATH}")
        cases = _parse_cases(_tokenize(VECTORS_PATH))
        self.assertGreaterEqual(len(cases), 20)
        for case in cases:
            with self.subTest(case=case["name"], op=case["op"]):
                if case["status"] == "error":
                    with self.assertRaises(EigenError):
                        _run_case(case)
                elif case["status"] == "ok":
                    result = _run_case(case)
                    self.assertIsNotNone(case["expect"])
                    self.assertTrue(
                        result.equals(case["expect"], case["tol"]),
                        f"{case['name']}: got {result.to_list()}, "
                        f"want {case['expect'].to_list()} "
                        f"(tol={case['tol']})",
                    )
                else:  # pragma: no cover
                    self.fail(f"unknown status {case['status']!r}")


class TestMatrixApi(unittest.TestCase):
    def test_constructor_validation(self):
        with self.assertRaises(EigenError):
            Matrix([])
        with self.assertRaises(EigenError):
            Matrix([[]])
        with self.assertRaises(EigenError):
            Matrix([[1, 2], [3]])
        with self.assertRaises(EigenError):
            Matrix([["x"]])
        with self.assertRaises(EigenError):
            Matrix("1,2;3,4")

    def test_shape_and_copy(self):
        m = Matrix([[1, 2, 3], [4, 5, 6]])
        self.assertEqual((m.rows, m.cols), (2, 3))
        rows = m.to_list()
        rows[0][0] = 99
        self.assertEqual(m.to_list()[0][0], 1)

    def test_operators(self):
        a = Matrix([[1, 2], [3, 4]])
        b = Matrix([[5, 6], [7, 8]])
        self.assertTrue((a + b).equals(Matrix([[6, 8], [10, 12]])))
        self.assertTrue((b - a).equals(Matrix([[4, 4], [4, 4]])))
        self.assertTrue((a * b).equals(Matrix([[19, 22], [43, 50]])))
        self.assertTrue((a * 2).equals(Matrix([[2, 4], [6, 8]])))
        self.assertTrue((2 * a).equals(Matrix([[2, 4], [6, 8]])))
        self.assertTrue((-a).equals(Matrix([[-1, -2], [-3, -4]])))
        with self.assertRaises(EigenError):
            a + Matrix([[1, 2, 3]])
        with self.assertRaises(EigenError):
            a * Matrix([[1, 2, 3]])
        with self.assertRaises(EigenError):
            a + 1

    def test_equality(self):
        a = Matrix([[1.0, 2.0]])
        self.assertEqual(a, Matrix([[1, 2]]))
        self.assertNotEqual(a, Matrix([[1, 2.5]]))
        self.assertTrue(a.equals(Matrix([[1 + 1e-10, 2]]), tol=1e-9))
        self.assertFalse(a.equals(Matrix([[1 + 1e-8, 2]]), tol=1e-9))
        self.assertFalse(a.equals(Matrix([[1], [2]])))

    def test_parse_literal(self):
        m = parse_literal("1,2;3,4")
        self.assertEqual(m, Matrix([[1, 2], [3, 4]]))
        self.assertEqual(Matrix.parse_literal("1,2;3,4"), m)
        self.assertEqual(parse_literal("[[1,2],[3,4]]"), m)
        self.assertEqual(parse_literal("5"), Matrix([[5]]))
        self.assertEqual(m.format_literal(), "1,2;3,4")
        self.assertEqual(parse_literal(m.format_literal()), m)
        for bad in ("", "1,,2", "1,2;", "1,2;3", "a,b", "1,x;3,4"):
            with self.subTest(literal=bad):
                with self.assertRaises(EigenError):
                    parse_literal(bad)

    def test_det_and_inverse_validation(self):
        self.assertAlmostEqual(det(Matrix([[1, 2], [3, 4]])), -2.0)
        with self.assertRaises(EigenError):
            det(Matrix([[1, 2, 3], [4, 5, 6]]))
        with self.assertRaises(EigenError):
            inverse(Matrix([[1, 2, 3], [4, 5, 6]]))
        with self.assertRaises(EigenError):
            inverse(Matrix([[1, 2], [2, 4]]))


if __name__ == "__main__":
    unittest.main()
