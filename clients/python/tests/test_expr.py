"""Tests for the expression evaluator (eigen.expr / REPL language)."""

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from eigen import EigenError, Matrix  # noqa: E402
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
