// eigen_test.odin -- unit tests for the Odin matrix library.
package main

import "core:testing"

@(test)
basic_ops :: proc(t: ^testing.T) {
	a := [][]f64{{1, 2}, {3, 4}}
	b := [][]f64{{5, 6}, {7, 8}}
	sum, e1 := mat_add(a, b)
	testing.expect(t, e1 == .None && matrices_close(sum, {{6, 8}, {10, 12}}, 0))
	prod, e2 := mat_mul(a, b)
	testing.expect(t, e2 == .None && matrices_close(prod, {{19, 22}, {43, 50}}, 0))
	tr, e3 := mat_transpose(a)
	testing.expect(t, e3 == .None && matrices_close(tr, {{1, 3}, {2, 4}}, 0))
	d, e4 := mat_det(a)
	testing.expect(t, e4 == .None && d == -2)
}

@(test)
error_cases :: proc(t: ^testing.T) {
	_, e1 := mat_add({{1, 2}, {3, 4}}, {{1, 2, 3}, {4, 5, 6}})
	testing.expect(t, e1 == .Dim_Mismatch)
	_, e2 := mat_det({{1, 2, 3}, {4, 5, 6}})
	testing.expect(t, e2 == .Non_Square)
	_, e3 := mat_inverse({{1, 2}, {2, 4}})
	testing.expect(t, e3 == .Singular)
	_, e4 := mat_add({{1, 2}, {3}}, {{1, 1}, {1, 1}})
	testing.expect(t, e4 == .Bad_Arg)
}

@(test)
scale_aware_pivot :: proc(t: ^testing.T) {
	d, e1 := mat_det({{1e-13}})
	testing.expect(t, e1 == .None && abs(d - 1e-13) <= 1e-18)
	inv, e2 := mat_inverse({{1e-13}})
	testing.expect(t, e2 == .None && matrices_close(inv, {{1e13}}, 1e2))
	_, e3 := mat_inverse({{1e6, 2e6}, {2e6, 4e6}})
	testing.expect(t, e3 == .Singular)
	inv2, e4 := mat_inverse({{1, 0, 0}, {0, 1e-6, 0}, {0, 0, 1e-7}})
	testing.expect(t, e4 == .None && matrices_close(inv2, {{1, 0, 0}, {0, 1e6, 0}, {0, 0, 1e7}}, 1e-3))
}

@(test)
literal_round_trip :: proc(t: ^testing.T) {
	m, err := parse_literal("1,2;3,4")
	testing.expect(t, err == .None)
	testing.expect(t, format_matrix(m) == "1,2;3,4")
	_, e2 := parse_literal("1,2;3")
	testing.expect(t, e2 == .Bad_Arg)
	_, e3 := parse_literal("1,x;3,4")
	testing.expect(t, e3 == .Bad_Arg)
	_, e4 := parse_literal("nan,1;2,3")
	testing.expect(t, e4 == .Bad_Arg)
}
