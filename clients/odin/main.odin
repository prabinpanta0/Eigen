// main.odin -- Eigen Odin CLI.
//   eigen <op> <a> [b]        op in add/sub/mul/transpose/det/inverse
//   eigen scale <scalar> <a>
// Matrices use the literal format "1,2;3,4" (rows ';', entries ',').
// Errors print "error: <message>" to stderr and exit 1; usage exit 2.
package main

import "core:fmt"
import "core:os"
import "core:strconv"

fail :: proc(e: Eigen_Error) -> ! {
	fmt.eprintfln("error: %s", error_message(e))
	os.exit(1)
}

usage :: proc() -> ! {
	fmt.eprintfln("usage: eigen <add|sub|mul|transpose|det|inverse> <a> [b]")
	fmt.eprintfln("       eigen scale <scalar> <a>")
	fmt.eprintfln("matrices look like \"1,2;3,4\"")
	os.exit(2)
}

must_parse :: proc(s: string) -> [][]f64 {
	m, err := parse_literal(s)
	if err != .None do fail(err)
	return m
}

main :: proc() {
	args := os.args
	if len(args) < 3 do usage()
	op := args[1]
	switch op {
	case "add", "sub", "mul":
		if len(args) != 4 do usage()
		a := must_parse(args[2])
		b := must_parse(args[3])
		res: [][]f64
		err: Eigen_Error
		switch op {
		case "add": res, err = mat_add(a, b)
		case "sub": res, err = mat_sub(a, b)
		case "mul": res, err = mat_mul(a, b)
		}
		if err != .None do fail(err)
		fmt.println(format_matrix(res))
	case "scale":
		if len(args) != 4 do usage()
		scalar, ok := strconv.parse_f64(args[2])
		if !ok || !is_finite(scalar) {
			fmt.eprintfln("error: bad scalar '%s'", args[2])
			os.exit(2)
		}
		a := must_parse(args[3])
		res, err := mat_scale(a, scalar)
		if err != .None do fail(err)
		fmt.println(format_matrix(res))
	case "transpose", "inverse":
		if len(args) != 3 do usage()
		a := must_parse(args[2])
		res: [][]f64
		err: Eigen_Error
		if op == "transpose" {
			res, err = mat_transpose(a)
		} else {
			res, err = mat_inverse(a)
		}
		if err != .None do fail(err)
		fmt.println(format_matrix(res))
	case "det":
		if len(args) != 3 do usage()
		a := must_parse(args[2])
		d, err := mat_det(a)
		if err != .None do fail(err)
		sb := fmt.tprintf("%v", d)
		fmt.println(sb)
	case:
		fmt.eprintfln("error: unknown op '%s'", op)
		usage()
	}
}
