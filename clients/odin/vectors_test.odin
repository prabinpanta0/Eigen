// vectors_test.odin -- runs the shared vectors in tests/vectors.txt
// under `odin test`. Token-stream format documented in that file.
package main

import "core:fmt"
import "core:os"
import "core:strconv"
import "core:strings"
import "core:testing"

Tokens :: struct {
	items: []string,
	pos:   int,
}

peek_tok :: proc(tk: ^Tokens) -> string {
	return tk.items[tk.pos]
}

next_tok :: proc(tk: ^Tokens) -> string {
	s := tk.items[tk.pos]
	tk.pos += 1
	return s
}

read_mat :: proc(tk: ^Tokens) -> [][]f64 {
	rows_i, _ := strconv.parse_int(next_tok(tk))
	cols_i, _ := strconv.parse_int(next_tok(tk))
	rows := int(rows_i)
	cols := int(cols_i)
	m := make([][]f64, rows)
	for i in 0 ..< rows {
		m[i] = make([]f64, cols)
		for j in 0 ..< cols {
			v, _ := strconv.parse_f64(next_tok(tk))
			m[i][j] = v
		}
	}
	return m
}

matrices_close :: proc(a, b: [][]f64, tol: f64) -> bool {
	if len(a) != len(b) do return false
	for i in 0 ..< len(a) {
		if len(a[i]) != len(b[i]) do return false
		for j in 0 ..< len(a[i]) {
			if !(abs(a[i][j] - b[i][j]) <= tol) do return false
		}
	}
	return true
}

@(test)
vectors_shared :: proc(t: ^testing.T) {
	path := ""
	for cand in ([]string{"../../tests/vectors.txt", "tests/vectors.txt", "../../../tests/vectors.txt"}) {
		if os.exists(cand) {
			path = cand
			break
		}
	}
	testing.expect(t, path != "", "vectors.txt not found")
	data, _ := os.read_entire_file_from_path(path, context.allocator)
	testing.expect(t, len(data) > 0, "cannot read vectors.txt")

	// Tokenize: drop #-comment lines, split on whitespace.
	sb: strings.Builder
	for line in strings.split_lines(string(data)) {
		trimmed := strings.trim_space(line)
		if strings.has_prefix(trimmed, "#") || len(trimmed) == 0 do continue
		strings.write_string(&sb, line)
		strings.write_byte(&sb, ' ')
	}
	tk := Tokens{items = strings.fields(strings.to_string(sb))}
	cases := 0
	for tk.pos < len(tk.items) {
		kw := next_tok(&tk)
		testing.expect(t, kw == "case", fmt.tprintf("expected 'case', got %s", kw))
		name := next_tok(&tk)
		op := next_tok(&tk)
		status := next_tok(&tk)
		tol := 1e-9
		scalar := 0.0
		for tk.pos < len(tk.items) && strings.contains(peek_tok(&tk), "=") {
			opt := next_tok(&tk)
			parts := strings.split(opt, "=")
			v, _ := strconv.parse_f64(parts[1])
			if parts[0] == "tol" {
				tol = v
			} else if parts[0] == "scalar" {
				scalar = v
			} else {
				testing.expect(t, false, fmt.tprintf("%s: unknown option %s", name, opt))
			}
		}
		testing.expect(t, next_tok(&tk) == "a", fmt.tprintf("%s: expected 'a'", name))
		a := read_mat(&tk)
		b: [][]f64
		if op == "add" || op == "sub" || op == "mul" {
			testing.expect(t, next_tok(&tk) == "b", fmt.tprintf("%s: expected 'b'", name))
			b = read_mat(&tk)
		}
		expect: [][]f64
		if status == "ok" {
			testing.expect(t, next_tok(&tk) == "expect", fmt.tprintf("%s: expected 'expect'", name))
			expect = read_mat(&tk)
		}
		testing.expect(t, next_tok(&tk) == "end", fmt.tprintf("%s: expected 'end'", name))

		res: [][]f64
		err: Eigen_Error
		switch op {
		case "add": res, err = mat_add(a, b)
		case "sub": res, err = mat_sub(a, b)
		case "mul": res, err = mat_mul(a, b)
		case "scale": res, err = mat_scale(a, scalar)
		case "transpose": res, err = mat_transpose(a)
		case "det":
			d: f64
			d, err = mat_det(a)
			if err == .None {
				res = [][]f64{{d}}
			}
		case "inverse": res, err = mat_inverse(a)
		case: err = .Bad_Arg
		}

		if status == "error" {
			testing.expect(t, err != .None, fmt.tprintf("%s: expected error, got %v", name, res))
		} else {
			testing.expect(t, err == .None, fmt.tprintf("%s: unexpected error %s", name, error_message(err)))
			if err == .None {
				testing.expect(t, matrices_close(res, expect, tol), fmt.tprintf("%s: got %s expect %s", name, format_matrix(res), format_matrix(expect)))
			}
		}
		cases += 1
	}
	testing.expect(t, cases == 30, fmt.tprintf("expected 30 cases, ran %d", cases))
}
