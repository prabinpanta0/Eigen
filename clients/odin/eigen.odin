// eigen.odin -- Odin matrix library for the Eigen polyglot gathering.
// Matrices are [][]f64 (list of row slices). Errors are Eigen_Error
// values, never trap/panic on bad input. Singularity is scale-aware
// (the cross-client contract): a pivot at or below
// 1e-12 * max|entry| of the input counts as zero.
package main

import "core:fmt"
import "core:math"
import "core:strconv"
import "core:strings"

Eigen_Error :: enum {
	None = 0,
	Dim_Mismatch,
	Non_Square,
	Singular,
	Bad_Arg,
}

error_message :: proc(e: Eigen_Error) -> string {
	switch e {
	case .None: return "ok"
	case .Dim_Mismatch: return "dimension mismatch"
	case .Non_Square: return "matrix must be square"
	case .Singular: return "singular matrix"
	case .Bad_Arg: return "invalid argument"
	}
	return "unknown error"
}

is_finite :: proc(v: f64) -> bool {
	return !math.is_nan(v) && !math.is_inf(v, 0)
}

validate :: proc(m: [][]f64) -> Eigen_Error {
	if len(m) == 0 || len(m[0]) == 0 {
		return .Bad_Arg
	}
	cols := len(m[0])
	for row in m {
		if len(row) != cols {
			return .Bad_Arg
		}
		for v in row {
			if !is_finite(v) {
				return .Bad_Arg
			}
		}
	}
	return .None
}

shape :: proc(m: [][]f64) -> (int, int) {
	return len(m), len(m[0])
}

clone_mat :: proc(m: [][]f64, allocator := context.allocator) -> [][]f64 {
	out := make([][]f64, len(m), allocator)
	for r in 0 ..< len(m) {
		out[r] = make([]f64, len(m[r]), allocator)
		copy(out[r], m[r])
	}
	return out
}

finite_checked :: proc(m: [][]f64) -> Eigen_Error {
	for row in m {
		for v in row {
			if !is_finite(v) {
				return .Bad_Arg
			}
		}
	}
	return .None
}

mat_add :: proc(a, b: [][]f64) -> ([][]f64, Eigen_Error) {
	if e := validate(a); e != .None do return nil, e
	if e := validate(b); e != .None do return nil, e
	ar, ac := shape(a)
	br, bc := shape(b)
	if ar != br || ac != bc do return nil, .Dim_Mismatch
	out := make([][]f64, ar)
	for i in 0 ..< ar {
		out[i] = make([]f64, ac)
		for j in 0 ..< ac {
			out[i][j] = a[i][j] + b[i][j]
		}
	}
	if e := finite_checked(out); e != .None do return nil, e
	return out, .None
}

mat_sub :: proc(a, b: [][]f64) -> ([][]f64, Eigen_Error) {
	if e := validate(a); e != .None do return nil, e
	if e := validate(b); e != .None do return nil, e
	ar, ac := shape(a)
	br, bc := shape(b)
	if ar != br || ac != bc do return nil, .Dim_Mismatch
	out := make([][]f64, ar)
	for i in 0 ..< ar {
		out[i] = make([]f64, ac)
		for j in 0 ..< ac {
			out[i][j] = a[i][j] - b[i][j]
		}
	}
	if e := finite_checked(out); e != .None do return nil, e
	return out, .None
}

mat_mul :: proc(a, b: [][]f64) -> ([][]f64, Eigen_Error) {
	if e := validate(a); e != .None do return nil, e
	if e := validate(b); e != .None do return nil, e
	ar, ac := shape(a)
	br, bc := shape(b)
	if ac != br do return nil, .Dim_Mismatch
	out := make([][]f64, ar)
	for i in 0 ..< ar {
		out[i] = make([]f64, bc)
		for j in 0 ..< bc {
			acc := 0.0
			for k in 0 ..< ac {
				acc += a[i][k] * b[k][j]
			}
			out[i][j] = acc
		}
	}
	if e := finite_checked(out); e != .None do return nil, e
	return out, .None
}

mat_scale :: proc(a: [][]f64, s: f64) -> ([][]f64, Eigen_Error) {
	if !is_finite(s) do return nil, .Bad_Arg
	if e := validate(a); e != .None do return nil, e
	ar, ac := shape(a)
	out := make([][]f64, ar)
	for i in 0 ..< ar {
		out[i] = make([]f64, ac)
		for j in 0 ..< ac {
			out[i][j] = a[i][j] * s
		}
	}
	if e := finite_checked(out); e != .None do return nil, e
	return out, .None
}

mat_transpose :: proc(a: [][]f64) -> ([][]f64, Eigen_Error) {
	if e := validate(a); e != .None do return nil, e
	ar, ac := shape(a)
	out := make([][]f64, ac)
	for j in 0 ..< ac {
		out[j] = make([]f64, ar)
		for i in 0 ..< ar {
			out[j][i] = a[i][j]
		}
	}
	return out, .None
}

max_abs :: proc(m: [][]f64) -> f64 {
	mx := 0.0
	for row in m {
		for v in row {
			av := abs(v)
			if av > mx do mx = av
		}
	}
	return mx
}

pivot_eps :: proc(m: [][]f64) -> f64 {
	return 1e-12 * max_abs(m)
}

// Forward elimination with partial pivoting on a copy of a (square).
// Returns (det, is_singular). det is the pivot product with sign.
det_go :: proc(a: [][]f64) -> (f64, bool) {
	n, _ := shape(a)
	w := clone_mat(a)
	eps := pivot_eps(a)
	det := 1.0
	for k in 0 ..< n {
		pbest := k
		best := abs(w[k][k])
		for i in k + 1 ..< n {
			if abs(w[i][k]) > best {
				best = abs(w[i][k])
				pbest = i
			}
		}
		if best <= eps do return 0.0, true
		if pbest != k {
			w[k], w[pbest] = w[pbest], w[k]
			det = -det
		}
		piv := w[k][k]
		det *= piv
		for i in k + 1 ..< n {
			factor := w[i][k] / piv
			if factor != 0 {
				for j in k ..< n {
					w[i][j] -= factor * w[k][j]
				}
			}
		}
	}
	return det, false
}

mat_det :: proc(a: [][]f64) -> (f64, Eigen_Error) {
	if e := validate(a); e != .None do return 0.0, e
	r, c := shape(a)
	if r != c do return 0.0, .Non_Square
	d, _ := det_go(a)
	return d, .None
}

mat_inverse :: proc(a: [][]f64) -> ([][]f64, Eigen_Error) {
	if e := validate(a); e != .None do return nil, e
	n, nc := shape(a)
	if n != nc do return nil, .Non_Square
	width := 2 * n
	aug := make([][]f64, n)
	for i in 0 ..< n {
		aug[i] = make([]f64, width)
		copy(aug[i], a[i])
		aug[i][n + i] = 1.0
	}
	eps := pivot_eps(a)
	for k in 0 ..< n {
		pbest := k
		best := abs(aug[k][k])
		for i in k + 1 ..< n {
			if abs(aug[i][k]) > best {
				best = abs(aug[i][k])
				pbest = i
			}
		}
		if best <= eps do return nil, .Singular
		if pbest != k {
			aug[k], aug[pbest] = aug[pbest], aug[k]
		}
		piv := aug[k][k]
		for j in 0 ..< width {
			aug[k][j] /= piv
		}
		for i in 0 ..< n {
			if i != k {
				factor := aug[i][k]
				if factor != 0 {
					for j in 0 ..< width {
						aug[i][j] -= factor * aug[k][j]
					}
				}
			}
		}
	}
	out := make([][]f64, n)
	for i in 0 ..< n {
		out[i] = make([]f64, n)
		copy(out[i], aug[i][n:width])
	}
	if e := finite_checked(out); e != .None do return nil, e
	return out, .None
}

// Parse "1,2;3,4" (rows ';', entries ',') into a matrix.
parse_literal :: proc(s: string) -> ([][]f64, Eigen_Error) {
	trimmed := strings.trim_space(s)
	if len(trimmed) == 0 do return nil, .Bad_Arg
	row_strs := strings.split(trimmed, ";")
	out := make([][]f64, len(row_strs))
	for rs, i in row_strs {
		if len(strings.trim_space(rs)) == 0 do return nil, .Bad_Arg
		cell_strs := strings.split(rs, ",")
		row := make([]f64, len(cell_strs))
		for cs, j in cell_strs {
			tok := strings.trim_space(cs)
			if len(tok) == 0 do return nil, .Bad_Arg
			v, ok := strconv.parse_f64(tok)
			if !ok || !is_finite(v) do return nil, .Bad_Arg
			row[j] = v
		}
		out[i] = row
	}
	if e := validate(out); e != .None do return nil, e
	return out, .None
}

format_number :: proc(v: f64, sb: ^strings.Builder) {
	if v == 0 {
		strings.write_string(sb, "0")
		return
	}
	if v == math.floor(v) && abs(v) < 1e15 {
		fmt.sbprintf(sb, "%d", int(v))
		return
	}
	fmt.sbprintf(sb, "%v", v)
}

format_matrix :: proc(m: [][]f64) -> string {
	sb := strings.builder_make()
	for row, i in m {
		if i > 0 do strings.write_byte(&sb, ';')
		for v, j in row {
			if j > 0 do strings.write_byte(&sb, ',')
			format_number(v, &sb)
		}
	}
	return strings.to_string(sb)
}
