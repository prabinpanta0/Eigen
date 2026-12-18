package eigen

import (
	"math"
	"os"
	"strconv"
	"strings"
	"testing"
)

type vecCase struct {
	name   string
	op     string
	status string // "ok" or "error"
	tol    float64
	scalar float64
	hasA   bool
	a      Matrix
	hasB   bool
	b      Matrix
	expect Matrix
	hasExp bool
}

func parseVectors(t *testing.T, path string) []vecCase {
	t.Helper()
	raw, err := os.ReadFile(path)
	if err != nil {
		t.Fatalf("read vectors: %v", err)
	}
	var tokens []string
	for _, line := range strings.Split(string(raw), "\n") {
		trimmed := strings.TrimSpace(line)
		if strings.HasPrefix(trimmed, "#") {
			continue
		}
		tokens = append(tokens, strings.Fields(trimmed)...)
	}

	pos := 0
	next := func() string {
		if pos >= len(tokens) {
			t.Fatalf("unexpected end of token stream at position %d", pos)
		}
		tok := tokens[pos]
		pos++
		return tok
	}
	nextFloat := func() float64 {
		tok := next()
		v, err := strconv.ParseFloat(tok, 64)
		if err != nil {
			t.Fatalf("parse float %q: %v", tok, err)
		}
		return v
	}
	nextInt := func() int {
		tok := next()
		v, err := strconv.Atoi(tok)
		if err != nil {
			t.Fatalf("parse int %q: %v", tok, err)
		}
		return v
	}
	readMatrix := func() Matrix {
		rows := nextInt()
		cols := nextInt()
		data := make([]float64, 0, rows*cols)
		for i := 0; i < rows*cols; i++ {
			data = append(data, nextFloat())
		}
		m, err := NewMatrix(rows, cols, data...)
		if err != nil {
			t.Fatalf("build matrix %dx%d: %v", rows, cols, err)
		}
		return m
	}

	var cases []vecCase
	for pos < len(tokens) {
		if tok := next(); tok != "case" {
			t.Fatalf("expected 'case', got %q at token %d", tok, pos-1)
		}
		c := vecCase{tol: 1e-9}
		c.name = next()
		c.op = next()
		c.status = next()
		// Optional tol=/scalar= tokens before the 'a' section.
		for pos < len(tokens) && tokens[pos] != "a" {
			tok := next()
			switch {
			case strings.HasPrefix(tok, "tol="):
				v, err := strconv.ParseFloat(strings.TrimPrefix(tok, "tol="), 64)
				if err != nil {
					t.Fatalf("case %s: bad tol %q: %v", c.name, tok, err)
				}
				c.tol = v
			case strings.HasPrefix(tok, "scalar="):
				v, err := strconv.ParseFloat(strings.TrimPrefix(tok, "scalar="), 64)
				if err != nil {
					t.Fatalf("case %s: bad scalar %q: %v", c.name, tok, err)
				}
				c.scalar = v
			default:
				t.Fatalf("case %s: unexpected token %q before operand a", c.name, tok)
			}
		}
		for {
			tok := next()
			switch tok {
			case "a":
				c.a = readMatrix()
				c.hasA = true
			case "b":
				c.b = readMatrix()
				c.hasB = true
			case "expect":
				c.expect = readMatrix()
				c.hasExp = true
			case "end":
				cases = append(cases, c)
				goto nextCase
			default:
				t.Fatalf("case %s: unexpected token %q", c.name, tok)
			}
		}
	nextCase:
	}
	if len(cases) == 0 {
		t.Fatalf("no cases parsed from %s", path)
	}
	return cases
}

func runCase(c vecCase) (Matrix, error) {
	switch c.op {
	case "add":
		return Add(c.a, c.b)
	case "sub":
		return Sub(c.a, c.b)
	case "mul":
		return Mul(c.a, c.b)
	case "scale":
		return Scale(c.a, c.scalar)
	case "transpose":
		return Transpose(c.a)
	case "det":
		d, err := Det(c.a)
		if err != nil {
			return Matrix{}, err
		}
		return Matrix{Rows: 1, Cols: 1, Data: []float64{d}}, nil
	case "inverse":
		return Inverse(c.a)
	default:
		return Matrix{}, errUnknownOp(c.op)
	}
}

type unknownOpError string

func (e unknownOpError) Error() string { return "unknown op: " + string(e) }
func errUnknownOp(op string) error     { return unknownOpError(op) }

func TestVectors(t *testing.T) {
	// cwd during `go test` is this package's directory (clients/go),
	// so the shared vectors live at ../../tests/vectors.txt.
	cases := parseVectors(t, "../../tests/vectors.txt")
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			if !c.hasA {
				t.Fatalf("case %s: missing operand a", c.name)
			}
			got, err := runCase(c)
			switch c.status {
			case "error":
				if err == nil {
					t.Fatalf("case %s (%s): expected error, got result %s", c.name, c.op, Format(got))
				}
				return
			case "ok":
				if err != nil {
					t.Fatalf("case %s (%s): unexpected error: %v", c.name, c.op, err)
				}
				if !c.hasExp {
					t.Fatalf("case %s: ok case missing expect", c.name)
				}
				if got.Rows != c.expect.Rows || got.Cols != c.expect.Cols {
					t.Fatalf("case %s (%s): dimension mismatch: got %dx%d (%s), want %dx%d", c.name, c.op, got.Rows, got.Cols, Format(got), c.expect.Rows, c.expect.Cols)
				}
				for i := range c.expect.Data {
					// NaN comparisons are always false, so check NaN explicitly.
					if math.IsNaN(got.Data[i]) || math.IsNaN(c.expect.Data[i]) || math.IsNaN(got.Data[i]-c.expect.Data[i]) || math.Abs(got.Data[i]-c.expect.Data[i]) > c.tol {
						t.Fatalf("case %s (%s): element %d: got %v, want %v (tol %v); got %s, want %s", c.name, c.op, i, got.Data[i], c.expect.Data[i], c.tol, Format(got), Format(c.expect))
					}
				}
			default:
				t.Fatalf("case %s: unknown status %q", c.name, c.status)
			}
		})
	}
}

func matricesNearEqual(a, b Matrix, tol float64) bool {
	if a.Rows != b.Rows || a.Cols != b.Cols || len(a.Data) != len(b.Data) {
		return false
	}
	for i := range a.Data {
		// NaN comparisons are always false, so check NaN explicitly.
		if math.IsNaN(a.Data[i]) || math.IsNaN(b.Data[i]) || math.IsNaN(a.Data[i]-b.Data[i]) || math.Abs(a.Data[i]-b.Data[i]) > tol {
			return false
		}
	}
	return true
}

func TestParseLiteralFormatRoundTrip(t *testing.T) {
	cases := []struct {
		literal string
		want    Matrix
	}{
		{"1,2;3,4", Matrix{Rows: 2, Cols: 2, Data: []float64{1, 2, 3, 4}}},
		{"-7", Matrix{Rows: 1, Cols: 1, Data: []float64{-7}}},
		{"1,2,3", Matrix{Rows: 1, Cols: 3, Data: []float64{1, 2, 3}}},
		{"1;2;3", Matrix{Rows: 3, Cols: 1, Data: []float64{1, 2, 3}}},
		{"0.5,-2.25;3e2,4", Matrix{Rows: 2, Cols: 2, Data: []float64{0.5, -2.25, 300, 4}}},
		{" 1 , 2 ; 3 , 4 ", Matrix{Rows: 2, Cols: 2, Data: []float64{1, 2, 3, 4}}},
	}
	for _, tc := range cases {
		got, err := ParseLiteral(tc.literal)
		if err != nil {
			t.Errorf("ParseLiteral(%q): unexpected error: %v", tc.literal, err)
			continue
		}
		if !matricesNearEqual(got, tc.want, 1e-12) {
			t.Errorf("ParseLiteral(%q): got %s, want %s", tc.literal, Format(got), Format(tc.want))
		}
		// Format -> Parse must round-trip.
		lit := Format(got)
		again, err := ParseLiteral(lit)
		if err != nil {
			t.Errorf("round-trip ParseLiteral(%q): unexpected error: %v", lit, err)
			continue
		}
		if !matricesNearEqual(again, got, 0) {
			t.Errorf("round-trip %q: got %s, want %s", tc.literal, Format(again), Format(got))
		}
		if got.String() != lit {
			t.Errorf("String() = %q, Format() = %q", got.String(), lit)
		}
	}

	// Format produces the canonical literal.
	m, err := NewMatrix(2, 2, 1, 2, 3, 4)
	if err != nil {
		t.Fatalf("NewMatrix: %v", err)
	}
	if got := Format(m); got != "1,2;3,4" {
		t.Errorf("Format(2x2) = %q, want %q", got, "1,2;3,4")
	}
}

func TestParseLiteralRejectsRagged(t *testing.T) {
	bad := []string{
		"",
		"   ",
		"1,2;3",
		"1;2,3",
		"1,2;",
		";1,2",
		"1,,2",
		"1,2;3,4,5",
		"1,x;3,4",
	}
	for _, s := range bad {
		if m, err := ParseLiteral(s); err == nil {
			t.Errorf("ParseLiteral(%q): expected error, got %s", s, Format(m))
		}
	}
}

func TestConstructorsValidate(t *testing.T) {
	if _, err := NewMatrix(0, 2); err == nil {
		t.Error("NewMatrix(0,2): expected error")
	}
	if _, err := NewMatrix(2, 2, 1, 2, 3); err == nil {
		t.Error("NewMatrix(2,2, 3 values): expected error")
	}
	if _, err := NewMatrix(2, 2, 1, 2, 3, 4, 5); err == nil {
		t.Error("NewMatrix(2,2, 5 values): expected error")
	}
	if _, err := FromRows(nil); err == nil {
		t.Error("FromRows(nil): expected error")
	}
	if _, err := FromRows([][]float64{{1, 2}, {3}}); err == nil {
		t.Error("FromRows ragged: expected error")
	}
	if _, err := FromRows([][]float64{{}}); err == nil {
		t.Error("FromRows empty row: expected error")
	}
	m, err := FromRows([][]float64{{1, 2}, {3, 4}})
	if err != nil {
		t.Fatalf("FromRows valid: %v", err)
	}
	if m.Rows != 2 || m.Cols != 2 || !matricesNearEqual(m, Matrix{Rows: 2, Cols: 2, Data: []float64{1, 2, 3, 4}}, 0) {
		t.Errorf("FromRows valid: got %v", m)
	}
}

func TestOperationErrors(t *testing.T) {
	a, _ := NewMatrix(2, 2, 1, 2, 3, 4)
	rect, _ := NewMatrix(2, 3, 1, 2, 3, 4, 5, 6)
	singular, _ := NewMatrix(2, 2, 1, 2, 2, 4)

	if _, err := Add(a, rect); err == nil {
		t.Error("Add dimension mismatch: expected error")
	}
	if _, err := Sub(a, rect); err == nil {
		t.Error("Sub dimension mismatch: expected error")
	}
	if _, err := Mul(rect, a); err == nil {
		// 2x3 * 2x2 is invalid.
		t.Error("Mul dimension mismatch: expected error")
	}
	if _, err := Det(rect); err == nil {
		t.Error("Det non-square: expected error")
	}
	if _, err := Inverse(rect); err == nil {
		t.Error("Inverse non-square: expected error")
	}
	if _, err := Inverse(singular); err == nil {
		t.Error("Inverse singular: expected error")
	}
	// Det of a singular matrix is 0, not an error.
	d, err := Det(singular)
	if err != nil || math.IsNaN(d) || math.IsInf(d, 0) || math.Abs(d) > 1e-9 {
		t.Errorf("Det(singular) = %v, %v; want 0, nil", d, err)
	}
}

func TestConstructorsRejectNonFinite(t *testing.T) {
	for _, v := range []float64{math.NaN(), math.Inf(1), math.Inf(-1)} {
		if _, err := NewMatrix(1, 2, v, 1); err == nil {
			t.Errorf("NewMatrix with %v: expected error", v)
		}
		if _, err := FromRows([][]float64{{1, v}, {3, 4}}); err == nil {
			t.Errorf("FromRows with %v: expected error", v)
		}
	}
}

func TestParseLiteralRejectsNonFinite(t *testing.T) {
	bad := []string{
		"NaN,1;2,3",
		"Inf",
		"1,2;3,-Inf",
		"+Inf,1;2,3",
		"nan",
	}
	for _, s := range bad {
		if m, err := ParseLiteral(s); err == nil {
			t.Errorf("ParseLiteral(%q): expected error, got %s", s, Format(m))
		}
	}
}

func TestArithmeticRejectsNonFinite(t *testing.T) {
	m, err := NewMatrix(1, 2, 1, 2)
	if err != nil {
		t.Fatalf("NewMatrix: %v", err)
	}
	if _, err := Scale(m, math.NaN()); err == nil {
		t.Error("Scale by NaN: expected error")
	}
	if _, err := Scale(m, math.Inf(1)); err == nil {
		t.Error("Scale by +Inf: expected error")
	}
	if _, err := Scale(m, math.Inf(-1)); err == nil {
		t.Error("Scale by -Inf: expected error")
	}
	big, _ := NewMatrix(1, 2, 1e308, 1e308)
	negBig, _ := NewMatrix(1, 2, -1e308, -1e308)
	if _, err := Add(big, big); err == nil {
		t.Error("Add overflow to +Inf: expected error")
	}
	if _, err := Sub(negBig, big); err == nil {
		t.Error("Sub overflow to -Inf: expected error")
	}
	sq, _ := NewMatrix(2, 2, 1e308, 0, 0, 1e308)
	if _, err := Mul(sq, sq); err == nil {
		t.Error("Mul overflow to +Inf: expected error")
	}
	if _, err := Scale(big, 10); err == nil {
		t.Error("Scale overflow to +Inf: expected error")
	}
}

func TestAtPanicsOutOfRange(t *testing.T) {
	m, err := NewMatrix(2, 2, 1, 2, 3, 4)
	if err != nil {
		t.Fatalf("NewMatrix: %v", err)
	}
	if got := m.At(1, 1); got != 4 {
		t.Errorf("At(1,1) = %v, want 4", got)
	}
	for _, tc := range [][2]int{{0, 2}, {2, 0}, {-1, 0}, {0, -1}, {5, 5}} {
		func() {
			defer func() {
				if recover() == nil {
					t.Errorf("At(%d,%d): expected panic", tc[0], tc[1])
				}
			}()
			_ = m.At(tc[0], tc[1])
		}()
	}
}

func TestFormatNegativeZero(t *testing.T) {
	negZero := math.Copysign(0, -1)
	if !math.Signbit(negZero) {
		t.Fatalf("Copysign(0,-1) = %v, Signbit = false", negZero)
	}
	m, err := NewMatrix(1, 2, negZero, 1)
	if err != nil {
		t.Fatalf("NewMatrix: %v", err)
	}
	if got := Format(m); got != "0,1" {
		t.Errorf("Format(-0,1) = %q, want %q", got, "0,1")
	}
	// Also via a parsed "-0" literal.
	pm, err := ParseLiteral("-0,1")
	if err != nil {
		t.Fatalf("ParseLiteral(-0,1): %v", err)
	}
	if got := Format(pm); got != "0,1" {
		t.Errorf("Format(ParseLiteral(-0,1)) = %q, want %q", got, "0,1")
	}
}

func TestHugeDimensionsRejected(t *testing.T) {
	// (1<<62)*4 wraps to 0 on 64-bit int, matching a zero-length Data
	// slice if the overflow were not checked first.
	if _, err := NewMatrix(1<<62, 4); err == nil {
		t.Error("NewMatrix(1<<62, 4, no data): expected overflow error")
	}
	// Format has no error return: it returns "" for an overflowed
	// hand-built struct.
	hand := Matrix{Rows: 1 << 62, Cols: 4, Data: []float64{}}
	if got := Format(hand); got != "" {
		t.Errorf("Format(overflowed hand-built) = %q, want %q", got, "")
	}
	if _, err := Det(hand); err == nil {
		t.Error("Det(overflowed hand-built): expected error")
	}
}

// checkInverseRel verifies Inverse(m) succeeds and equals want entrywise
// to a relative tolerance (exact equality would be brittle for large
// reciprocals such as 1/1e-12).
func checkInverseRel(t *testing.T, name string, m, want Matrix) {
	t.Helper()
	got, err := Inverse(m)
	if err != nil {
		t.Errorf("%s: unexpected error: %v", name, err)
		return
	}
	if got.Rows != want.Rows || got.Cols != want.Cols || len(got.Data) != len(want.Data) {
		t.Errorf("%s: got %dx%d (%s), want %dx%d", name, got.Rows, got.Cols, Format(got), want.Rows, want.Cols)
		return
	}
	for i := range want.Data {
		w := want.Data[i]
		if math.IsNaN(got.Data[i]) || math.IsInf(got.Data[i], 0) || math.Abs(got.Data[i]-w) > 1e-12*math.Abs(w) {
			t.Errorf("%s: element %d: got %v, want %v (rel tol 1e-12); got %s, want %s", name, i, got.Data[i], w, Format(got), Format(want))
		}
	}
}

func TestScaleAwarePivotBoundary(t *testing.T) {
	// Under the scale-aware policy eps = 1e-12 * maxAbs(input), a 1x1
	// entry equals its own scale, so eps = 1e-24 and the pivot (1e-12)
	// is well above it: [1e-12] is NOT singular. (Under the former
	// absolute 1e-12 cutoff it was treated as singular.)
	m, err := NewMatrix(1, 1, 1e-12)
	if err != nil {
		t.Fatalf("NewMatrix: %v", err)
	}
	d, err := Det(m)
	if err != nil {
		t.Fatalf("Det([1e-12]): unexpected error: %v", err)
	}
	if d != 1e-12 {
		t.Errorf("Det([1e-12]) = %v, want 1e-12", d)
	}
	checkInverseRel(t, "Inverse([1e-12])", m, Matrix{Rows: 1, Cols: 1, Data: []float64{1e12}})

	// [2e-12] likewise succeeds (unchanged outcome from round 1).
	m2, err := NewMatrix(1, 1, 2e-12)
	if err != nil {
		t.Fatalf("NewMatrix: %v", err)
	}
	checkInverseRel(t, "Inverse([2e-12])", m2, Matrix{Rows: 1, Cols: 1, Data: []float64{5e11}})
	if d2, err := Det(m2); err != nil || d2 != 2e-12 {
		t.Errorf("Det([2e-12]) = %v, %v; want 2e-12, nil", d2, err)
	}
}

func TestScaleAwareSingularity(t *testing.T) {
	// Tiny but well-scaled 1x1: not singular under the relative policy.
	tiny, err := NewMatrix(1, 1, 1e-13)
	if err != nil {
		t.Fatalf("NewMatrix: %v", err)
	}
	if d, err := Det(tiny); err != nil || d != 1e-13 {
		t.Errorf("Det([[1e-13]]) = %v, %v; want 1e-13, nil", d, err)
	}
	checkInverseRel(t, "Inverse([[1e-13]])", tiny, Matrix{Rows: 1, Cols: 1, Data: []float64{1e13}})

	singularCases := []struct {
		name string
		m    Matrix
	}{
		{"scaled singular [[1e13,2e13],[2e13,4e13]]", Matrix{Rows: 2, Cols: 2, Data: []float64{1e13, 2e13, 2e13, 4e13}}},
		{"singular [[1,2],[2,4]]", Matrix{Rows: 2, Cols: 2, Data: []float64{1, 2, 2, 4}}},
		{"zero 1x1 [[0]]", Matrix{Rows: 1, Cols: 1, Data: []float64{0}}},
		{"zero 2x2", Matrix{Rows: 2, Cols: 2, Data: []float64{0, 0, 0, 0}}},
	}
	for _, tc := range singularCases {
		d, err := Det(tc.m)
		if err != nil {
			t.Errorf("Det(%s): unexpected error: %v", tc.name, err)
		} else if d != 0 || math.Signbit(d) {
			t.Errorf("Det(%s) = %v, want 0", tc.name, d)
		}
		if _, err := Inverse(tc.m); err == nil {
			t.Errorf("Inverse(%s): expected singular error", tc.name)
		}
	}
}
