"""Tests for the expression evaluator (eigen.expr / REPL language)."""

import io
import math
import sys
import unittest
from contextlib import redirect_stderr, redirect_stdout
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from eigen import EigenError, Matrix, format_number, parse_literal  # noqa: E402
from eigen.expr import evaluate, format_value  # noqa: E402


class TestEvaluate(unittest.TestCase):
    def setUp(self):
        self.env = {}

    def test_scalar_arithmetic_and_precedence(self):
        self.assertEqual(evaluate("1 + 2 * 3", self.env), 7.0)
        self.assertEqual(evaluate("(1 + 2) * 3", self.env), 9.0)
        self.assertEqual(evaluate("-2 * 3", self.env), -6.0)
        self.assertEqual(evaluate("2 * -3 + 1", self.env), -5.0)

    def test_assignment_stores_and_returns(self):
        value = evaluate("A = [[1,2],[3,4]]", self.env)
        self.assertEqual(value, Matrix([[1, 2], [3, 4]]))
        self.assertEqual(self.env["A"], Matrix([[1, 2], [3, 4]]))
        self.assertEqual(evaluate("A + A", self.env), Matrix([[2, 4], [6, 8]]))

    def test_matrix_multiplication_precedence(self):
        evaluate("A = [[1,2],[3,4]]", self.env)
        evaluate("B = [[5,6],[7,8]]", self.env)
        self.assertEqual(
            evaluate("A + A * B", self.env),
            Matrix([[1, 2], [3, 4]]) + Matrix([[19, 22], [43, 50]]),
        )
        self.assertAlmostEqual(evaluate("det(A * B)", self.env), 4.0)
        self.assertAlmostEqual(
            evaluate("det(A*B)", self.env),
            evaluate("det(A) * det(B)", self.env),
        )

    def test_scalar_multiplication_both_sides(self):
        evaluate("A = [[1,2],[3,4]]", self.env)
        expected = Matrix([[2, 4], [6, 8]])
        self.assertEqual(evaluate("2 * A", self.env), expected)
        self.assertEqual(evaluate("A * 2", self.env), expected)
        self.assertEqual(evaluate("2.5 * A", self.env),
                         Matrix([[2.5, 5.0], [7.5, 10.0]]))
        self.assertEqual(evaluate("-A", self.env),
                         Matrix([[-1, -2], [-3, -4]]))

    def test_functions_and_aliases(self):
        evaluate("A = [[4,7],[2,6]]", self.env)
        self.assertAlmostEqual(evaluate("det(A)", self.env), 10.0)
        inv = evaluate("inv(A)", self.env)
        self.assertTrue(
            inv.equals(Matrix([[0.6, -0.7], [-0.2, 0.4]]), tol=1e-12)
        )
        self.assertEqual(evaluate("inverse(A)", self.env), inv)
        transposed = Matrix([[4, 2], [7, 6]])
        self.assertEqual(evaluate("transpose(A)", self.env), transposed)
        self.assertEqual(evaluate("T(A)", self.env), transposed)
        self.assertEqual(evaluate("tr(A)", self.env), transposed)

    def test_matrix_literal_with_expressions_and_negatives(self):
        self.assertEqual(
            evaluate("[[-1, 1+2],[3*2, 4]]", self.env),
            Matrix([[-1, 3], [6, 4]]),
        )

    def test_variable_names(self):
        evaluate("Ab = 3", self.env)
        self.assertEqual(evaluate("Ab * Ab", self.env), 9.0)
        self.assertEqual(evaluate("ab", {"ab": 5}), 5.0)

    def test_errors(self):
        evaluate("A = [[1,2],[3,4]]", self.env)
        bad = [
            "B",                      # undefined variable
            "A + [[1,2,3]]",          # dimension mismatch
            "A + 1",                  # matrix + scalar
            "1 + A",                  # scalar + matrix
            "det(2)",                 # det of scalar
            "det(A, A)",              # wrong arg count
            "nosuchfn(A)",            # unknown function
            "inv([[1,2],[2,4]])",     # singular
            "inv([[1,2,3],[4,5,6]])",  # non-square
            "[[1,2],[3]]",            # ragged literal
            "[[1,2],",                # truncated literal
            "A *",                    # missing operand
            "(A",                     # unbalanced paren
            "A B",                    # trailing token
            "",                       # empty expression
            "3 + * 2",                # bad operator sequence
            "[]",                     # empty matrix
            "[[]]",                   # empty row
            "A = ",                   # missing RHS
            "= 3",                    # missing LHS
        ]
        for expr in bad:
            with self.subTest(expr=expr):
                with self.assertRaises(EigenError):
                    evaluate(expr, self.env)


class TestReviewFixes(unittest.TestCase):
    def setUp(self):
        self.env = {}

    def test_malformed_bracketed_literal_rejected(self):
        bad = [
            "[[1,2]] junk [[3,4]]",
            "x[[1,2]]",
            "[[1,2] junk [3,4]]",
            "[[1,2],[3,4]] extra",
            "[[1,2] [3,4]]",
            "[[1,2],]",
            "[[1,2]]]",
            "[[1,2],[3,4]",
            "[1,2]]",
            "1,2;[3,4]",
        ]
        for literal in bad:
            with self.subTest(literal=literal):
                with self.assertRaises(EigenError):
                    parse_literal(literal)
        # Valid forms still parse.
        self.assertEqual(
            parse_literal("[[1,2],[3,4]]"), Matrix([[1, 2], [3, 4]])
        )
        self.assertEqual(
            parse_literal("[[1, 2], [3, 4]]"), Matrix([[1, 2], [3, 4]])
        )

    def test_huge_int_raises_eigen_error(self):
        huge = 10**400
        with self.assertRaises(EigenError):
            Matrix([[huge]])
        with self.assertRaises(EigenError):
            format_number(huge)
        with self.assertRaises(EigenError):
            evaluate("x", {"x": huge})

    def test_slice_returns_deep_copy(self):
        m = Matrix([[1, 2], [3, 4]])
        original_hash = hash(m)
        sliced = m[:]
        sliced[0][0] = 9
        self.assertEqual(m.to_list(), [[1.0, 2.0], [3.0, 4.0]])
        self.assertEqual(hash(m), original_hash)

    def test_format_round_trip_precision(self):
        # >12 significant digits: %.12g would lose precision here.
        value = 1.2345678901234567
        self.assertEqual(float(format_number(value)), value)
        self.assertEqual(float(format_value(value)), value)
        m = Matrix([[value, 0.12345678901234568]])
        self.assertEqual(parse_literal(m.format_literal()), m)
        # Integral floats print as ints within exact-int range.
        self.assertEqual(format_number(2.0), "2")
        self.assertEqual(float(format_number(1e16)), 1e16)

    def test_non_finite_env_value_rejected(self):
        for bad_value in (math.inf, -math.inf, math.nan):
            with self.subTest(value=bad_value):
                with self.assertRaises(EigenError):
                    evaluate("x", {"x": bad_value})

    def test_assignment_overflow_does_not_poison_env(self):
        with self.assertRaises(EigenError):
            evaluate("X = 1e308 * 10", self.env)
        self.assertNotIn("X", self.env)
        evaluate("Y = 5", self.env)
        with self.assertRaises(EigenError):
            evaluate("Y = 1e308 + 1e308", self.env)
        self.assertEqual(self.env["Y"], 5.0)
        # Scalar overflow in a plain expression is also rejected.
        with self.assertRaises(EigenError):
            evaluate("1e308 * 10", self.env)
        with self.assertRaises(EigenError):
            evaluate("-1e308 - 1e308", self.env)

    def test_evaluate_plus_format_overflow_path(self):
        # The evaluate+format path used by REPL/argv must raise
        # EigenError (handleable) rather than leaking/poisoning.
        with self.assertRaises(EigenError):
            format_value(evaluate("1e308 * 10", self.env))
        with self.assertRaises(EigenError):
            format_value(math.inf)

    def test_argv_formatting_error_does_not_crash(self):
        from eigen.__main__ import main

        stderr = io.StringIO()
        with mock.patch(
            "eigen.__main__.format_value",
            side_effect=EigenError("cannot format result"),
        ):
            with redirect_stdout(io.StringIO()), redirect_stderr(stderr):
                code = main(["1 + 1"])
        self.assertEqual(code, 1)
        self.assertIn("error: cannot format result", stderr.getvalue())

    def test_repl_formatting_error_does_not_crash(self):
        from eigen.__main__ import main

        stdout = io.StringIO()
        stdin = io.StringIO("1 + 1\n2 + 2\n")
        with mock.patch(
            "eigen.__main__.format_value",
            side_effect=EigenError("cannot format result"),
        ):
            with mock.patch.object(sys, "stdin", stdin):
                with redirect_stdout(stdout):
                    code = main([])
        self.assertEqual(code, 0)
        self.assertEqual(
            stdout.getvalue().count("error: cannot format result"), 2
        )


class TestFormatValue(unittest.TestCase):
    def test_scalars(self):
        self.assertEqual(format_value(2.0), "2")
        self.assertEqual(format_value(-3.0), "-3")
        self.assertEqual(format_value(0.0), "0")
        self.assertEqual(format_value(-0.0), "0")
        self.assertEqual(format_value(2.5), "2.5")
        self.assertEqual(format_value(0.6), "0.6")

    def test_matrix(self):
        self.assertEqual(
            format_value(Matrix([[1, 2], [3, 4]])), "1 2\n3 4"
        )
        self.assertEqual(format_value(Matrix([[1.5]])), "1.5")


if __name__ == "__main__":
    unittest.main()
