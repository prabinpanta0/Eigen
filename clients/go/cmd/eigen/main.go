package main

import (
	"fmt"
	"os"
	"strconv"

	"eigen"
)

const usage = "usage: eigen <op> <a> [b]\n" +
	"  eigen add|sub|mul <a> <b>\n" +
	"  eigen scale <scalar> <a>\n" +
	"  eigen transpose|det|inverse <a>\n" +
	"matrix literal: rows separated by ';', entries by ',' (e.g. \"1,2;3,4\")"

func fail(msg string) {
	fmt.Fprintf(os.Stderr, "error: %s\n", msg)
	os.Exit(1)
}

func usageFail() {
	fmt.Fprintln(os.Stderr, usage)
	os.Exit(2)
}

func parseMatrix(s string) eigen.Matrix {
	m, err := eigen.ParseLiteral(s)
	if err != nil {
		fail(err.Error())
	}
	return m
}

func main() {
	args := os.Args[1:]
	if len(args) < 1 {
		usageFail()
	}
	op := args[0]
	rest := args[1:]

	switch op {
	case "add", "sub", "mul":
		if len(rest) != 2 {
			usageFail()
		}
		a := parseMatrix(rest[0])
		b := parseMatrix(rest[1])
		var (
			result eigen.Matrix
			err    error
		)
		switch op {
		case "add":
			result, err = eigen.Add(a, b)
		case "sub":
			result, err = eigen.Sub(a, b)
		case "mul":
			result, err = eigen.Mul(a, b)
		}
		if err != nil {
			fail(err.Error())
		}
		fmt.Println(eigen.Format(result))
	case "scale":
		if len(rest) != 2 {
			usageFail()
		}
		scalar, err := strconv.ParseFloat(rest[0], 64)
		if err != nil {
			fail(fmt.Sprintf("invalid scalar %q: %v", rest[0], err))
		}
		a := parseMatrix(rest[1])
		result, err := eigen.Scale(a, scalar)
		if err != nil {
			fail(err.Error())
		}
		fmt.Println(eigen.Format(result))
	case "transpose", "det", "inverse":
		if len(rest) != 1 {
			usageFail()
		}
		a := parseMatrix(rest[0])
		switch op {
		case "transpose":
			result, err := eigen.Transpose(a)
			if err != nil {
				fail(err.Error())
			}
			fmt.Println(eigen.Format(result))
		case "det":
			d, err := eigen.Det(a)
			if err != nil {
				fail(err.Error())
			}
			// Normalize -0.0 to 0, same as eigen.Format does for entries.
			if d == 0 {
				d = 0
			}
			fmt.Println(strconv.FormatFloat(d, 'g', -1, 64))
		case "inverse":
			result, err := eigen.Inverse(a)
			if err != nil {
				fail(err.Error())
			}
			fmt.Println(eigen.Format(result))
		}
	default:
		usageFail()
	}
}
