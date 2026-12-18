package eigen

import (
	"fmt"
	"math"
	"strconv"
	"strings"
)

// pivotTolerance is the relative factor used for the scale-aware
// singularity threshold: a pivot is treated as zero/singular when its
// magnitude is <= pivotTolerance * maxAbs, where maxAbs is the largest
// absolute entry of the input matrix. This makes the criterion scale
// invariant: scaling the input by a non-zero factor scales both the
// pivots and the threshold by the same factor, so a well-conditioned
// tiny matrix such as [1e-13] is not singular merely for being small in
// absolute terms, while a scaled singular matrix such as
// [[1e13,2e13],[2e13,4e13]] is still singular. For an all-zero matrix
// maxAbs is 0, the threshold is 0, and a zero pivot (0 <= 0) is singular.
const pivotTolerance = 1e-12

// maxAbsEntry returns the largest absolute value among data (0 if all zero).
func maxAbsEntry(data []float64) float64 {
	maxAbs := 0.0
	for _, v := range data {
		if a := math.Abs(v); a > maxAbs {
			maxAbs = a
		}
	}
	return maxAbs
}

// singularEps returns the scale-aware pivot threshold for a matrix with
// the given entries: pivotTolerance * maxAbs(entries), or 0 for an
// all-zero matrix.
func singularEps(data []float64) float64 {
	return pivotTolerance * maxAbsEntry(data)
}

// maxInt is the maximum int value, used for dimension-overflow checks.
const maxInt = int(^uint(0) >> 1)

// dimsOverflow reports whether rows*cols would overflow int.
func dimsOverflow(rows, cols int) bool {
	return cols != 0 && rows > maxInt/cols
}

func isFinite(v float64) bool {
	return !math.IsNaN(v) && !math.IsInf(v, 0)
}

// validateFinite reports an error if any entry of data is NaN or ±Inf.
func validateFinite(data []float64) error {
	for i, v := range data {
		if !isFinite(v) {
			return fmt.Errorf("non-finite matrix entry at index %d: %v", i, v)
		}
	}
	return nil
}

// normalizeZero maps -0.0 to 0.0 so it formats as "0", not "-0".
func normalizeZero(v float64) float64 {
	if v == 0 {
		v = 0
	}
	return v
}

func formatNumber(v float64) string {
	return strconv.FormatFloat(normalizeZero(v), 'g', -1, 64)
}

// Matrix is a dense matrix stored in row-major order.
type Matrix struct {
	Rows int
	Cols int
	Data []float64
}

// NewMatrix creates a Matrix from a flat, row-major slice of values.
// It validates that rows and cols are positive and that the number of
// values is exactly rows*cols.
func NewMatrix(rows, cols int, data ...float64) (Matrix, error) {
	if rows <= 0 || cols <= 0 {
		return Matrix{}, fmt.Errorf("invalid matrix dimensions %dx%d: rows and cols must be positive", rows, cols)
	}
	if dimsOverflow(rows, cols) {
		return Matrix{}, fmt.Errorf("invalid matrix dimensions %dx%d: rows*cols overflows int", rows, cols)
	}
	if len(data) != rows*cols {
		return Matrix{}, fmt.Errorf("invalid data length %d for %dx%d matrix: expected %d values", len(data), rows, cols, rows*cols)
	}
	if err := validateFinite(data); err != nil {
		return Matrix{}, err
	}
	cp := make([]float64, len(data))
	copy(cp, data)
	return Matrix{Rows: rows, Cols: cols, Data: cp}, nil
}

// FromRows creates a Matrix from a slice of rows. All rows must be
// non-empty and have the same length.
func FromRows(rows [][]float64) (Matrix, error) {
	if len(rows) == 0 {
		return Matrix{}, fmt.Errorf("invalid matrix: at least one row is required")
	}
	cols := len(rows[0])
	if cols == 0 {
		return Matrix{}, fmt.Errorf("invalid matrix: rows must not be empty")
	}
	if dimsOverflow(len(rows), cols) {
		return Matrix{}, fmt.Errorf("invalid matrix dimensions %dx%d: rows*cols overflows int", len(rows), cols)
	}
	data := make([]float64, 0, len(rows)*cols)
	for i, row := range rows {
		if len(row) != cols {
			return Matrix{}, fmt.Errorf("ragged matrix: row %d has %d columns, expected %d", i, len(row), cols)
		}
		data = append(data, row...)
	}
	return NewMatrix(len(rows), cols, data...)
}

// validate checks that m has positive dimensions and a consistent Data slice.
func (m Matrix) validate() error {
	if m.Rows <= 0 || m.Cols <= 0 {
		return fmt.Errorf("invalid matrix dimensions %dx%d: rows and cols must be positive", m.Rows, m.Cols)
	}
	if dimsOverflow(m.Rows, m.Cols) {
		return fmt.Errorf("invalid matrix dimensions %dx%d: rows*cols overflows int", m.Rows, m.Cols)
	}
	if len(m.Data) != m.Rows*m.Cols {
		return fmt.Errorf("invalid data length %d for %dx%d matrix: expected %d values", len(m.Data), m.Rows, m.Cols, m.Rows*m.Cols)
	}
	return validateFinite(m.Data)
}

// At returns the element at row i, column j. It panics if out of range,
// mirroring slice indexing.
func (m Matrix) At(i, j int) float64 {
	if i < 0 || i >= m.Rows {
		panic(fmt.Sprintf("matrix index out of range: row %d out of bounds for %dx%d matrix", i, m.Rows, m.Cols))
	}
	if j < 0 || j >= m.Cols {
		panic(fmt.Sprintf("matrix index out of range: column %d out of bounds for %dx%d matrix", j, m.Rows, m.Cols))
	}
	return m.Data[i*m.Cols+j]
}

// Add returns a+b.
func Add(a, b Matrix) (Matrix, error) {
	if err := a.validate(); err != nil {
		return Matrix{}, err
	}
	if err := b.validate(); err != nil {
		return Matrix{}, err
	}
	if a.Rows != b.Rows || a.Cols != b.Cols {
		return Matrix{}, fmt.Errorf("dimension mismatch: cannot add %dx%d and %dx%d matrices", a.Rows, a.Cols, b.Rows, b.Cols)
	}
	data := make([]float64, len(a.Data))
	for i := range a.Data {
		data[i] = a.Data[i] + b.Data[i]
	}
	if err := validateFinite(data); err != nil {
		return Matrix{}, fmt.Errorf("add: %w", err)
	}
	return Matrix{Rows: a.Rows, Cols: a.Cols, Data: data}, nil
}

// Sub returns a-b.
func Sub(a, b Matrix) (Matrix, error) {
	if err := a.validate(); err != nil {
		return Matrix{}, err
	}
	if err := b.validate(); err != nil {
		return Matrix{}, err
	}
	if a.Rows != b.Rows || a.Cols != b.Cols {
		return Matrix{}, fmt.Errorf("dimension mismatch: cannot subtract %dx%d and %dx%d matrices", a.Rows, a.Cols, b.Rows, b.Cols)
	}
	data := make([]float64, len(a.Data))
	for i := range a.Data {
		data[i] = a.Data[i] - b.Data[i]
	}
	if err := validateFinite(data); err != nil {
		return Matrix{}, fmt.Errorf("sub: %w", err)
	}
	return Matrix{Rows: a.Rows, Cols: a.Cols, Data: data}, nil
}

// Mul returns a*b.
func Mul(a, b Matrix) (Matrix, error) {
	if err := a.validate(); err != nil {
		return Matrix{}, err
	}
	if err := b.validate(); err != nil {
		return Matrix{}, err
	}
	if a.Cols != b.Rows {
		return Matrix{}, fmt.Errorf("dimension mismatch: cannot multiply %dx%d and %dx%d matrices", a.Rows, a.Cols, b.Rows, b.Cols)
	}
	data := make([]float64, a.Rows*b.Cols)
	for i := 0; i < a.Rows; i++ {
		for k := 0; k < a.Cols; k++ {
			aik := a.Data[i*a.Cols+k]
			if aik == 0 {
				continue
			}
			for j := 0; j < b.Cols; j++ {
				data[i*b.Cols+j] += aik * b.Data[k*b.Cols+j]
			}
		}
	}
	if err := validateFinite(data); err != nil {
		return Matrix{}, fmt.Errorf("mul: %w", err)
	}
	return Matrix{Rows: a.Rows, Cols: b.Cols, Data: data}, nil
}

// Scale returns scalar*m.
func Scale(m Matrix, scalar float64) (Matrix, error) {
	if err := m.validate(); err != nil {
		return Matrix{}, err
	}
	if !isFinite(scalar) {
		return Matrix{}, fmt.Errorf("scale: non-finite scalar: %v", scalar)
	}
	data := make([]float64, len(m.Data))
	for i, v := range m.Data {
		data[i] = scalar * v
	}
	if err := validateFinite(data); err != nil {
		return Matrix{}, fmt.Errorf("scale: %w", err)
	}
	return Matrix{Rows: m.Rows, Cols: m.Cols, Data: data}, nil
}

// Transpose returns m transposed.
func Transpose(m Matrix) (Matrix, error) {
	if err := m.validate(); err != nil {
		return Matrix{}, err
	}
	data := make([]float64, len(m.Data))
	for i := 0; i < m.Rows; i++ {
		for j := 0; j < m.Cols; j++ {
			data[j*m.Rows+i] = m.Data[i*m.Cols+j]
		}
	}
	return Matrix{Rows: m.Cols, Cols: m.Rows, Data: data}, nil
}

// Det returns the determinant of a square matrix, computed by Gaussian
// elimination with partial pivoting. A singular matrix has determinant 0.
func Det(m Matrix) (float64, error) {
	if err := m.validate(); err != nil {
		return 0, err
	}
	if m.Rows != m.Cols {
		return 0, fmt.Errorf("non-square matrix: determinant requires a square matrix, got %dx%d", m.Rows, m.Cols)
	}
	n := m.Rows
	// Compute the scale-aware threshold from the input matrix before
	// the working copy is mutated by elimination.
	eps := singularEps(m.Data)
	a := make([]float64, len(m.Data))
	copy(a, m.Data)
	det := 1.0
	for col := 0; col < n; col++ {
		pivot := col
		pivotAbs := math.Abs(a[col*n+col])
		for r := col + 1; r < n; r++ {
			if v := math.Abs(a[r*n+col]); v > pivotAbs {
				pivotAbs = v
				pivot = r
			}
		}
		if pivotAbs <= eps {
			return 0, nil
		}
		if pivot != col {
			for j := 0; j < n; j++ {
				a[col*n+j], a[pivot*n+j] = a[pivot*n+j], a[col*n+j]
			}
			det = -det
		}
		piv := a[col*n+col]
		det *= piv
		for r := col + 1; r < n; r++ {
			factor := a[r*n+col] / piv
			if factor == 0 {
				continue
			}
			for j := col; j < n; j++ {
				a[r*n+j] -= factor * a[col*n+j]
			}
		}
	}
	return det, nil
}

// Inverse returns the inverse of a square, non-singular matrix, computed
// by Gauss-Jordan elimination with partial pivoting.
func Inverse(m Matrix) (Matrix, error) {
	if err := m.validate(); err != nil {
		return Matrix{}, err
	}
	if m.Rows != m.Cols {
		return Matrix{}, fmt.Errorf("non-square matrix: inverse requires a square matrix, got %dx%d", m.Rows, m.Cols)
	}
	n := m.Rows
	// Compute the scale-aware threshold from the input matrix before
	// the augmented working copy is mutated by elimination.
	eps := singularEps(m.Data)
	width := 2 * n
	aug := make([]float64, n*width)
	for i := 0; i < n; i++ {
		for j := 0; j < n; j++ {
			aug[i*width+j] = m.Data[i*n+j]
		}
		aug[i*width+n+i] = 1
	}
	for col := 0; col < n; col++ {
		pivot := col
		pivotAbs := math.Abs(aug[col*width+col])
		for r := col + 1; r < n; r++ {
			if v := math.Abs(aug[r*width+col]); v > pivotAbs {
				pivotAbs = v
				pivot = r
			}
		}
		if pivotAbs <= eps {
			return Matrix{}, fmt.Errorf("singular matrix: cannot invert a singular matrix (pivot %d too small)", col)
		}
		if pivot != col {
			for j := 0; j < width; j++ {
				aug[col*width+j], aug[pivot*width+j] = aug[pivot*width+j], aug[col*width+j]
			}
		}
		piv := aug[col*width+col]
		for j := 0; j < width; j++ {
			aug[col*width+j] /= piv
		}
		for r := 0; r < n; r++ {
			if r == col {
				continue
			}
			factor := aug[r*width+col]
			if factor == 0 {
				continue
			}
			for j := 0; j < width; j++ {
				aug[r*width+j] -= factor * aug[col*width+j]
			}
		}
	}
	data := make([]float64, n*n)
	for i := 0; i < n; i++ {
		for j := 0; j < n; j++ {
			data[i*n+j] = aug[i*width+n+j]
		}
	}
	return Matrix{Rows: n, Cols: n, Data: data}, nil
}

// Method forms of the package-level operations, for convenience.

func (m Matrix) Add(other Matrix) (Matrix, error)     { return Add(m, other) }
func (m Matrix) Sub(other Matrix) (Matrix, error)     { return Sub(m, other) }
func (m Matrix) Mul(other Matrix) (Matrix, error)     { return Mul(m, other) }
func (m Matrix) Scale(scalar float64) (Matrix, error) { return Scale(m, scalar) }
func (m Matrix) Transpose() (Matrix, error)           { return Transpose(m) }
func (m Matrix) Det() (float64, error)                { return Det(m) }
func (m Matrix) Inverse() (Matrix, error)             { return Inverse(m) }

// ParseLiteral parses a matrix literal: rows separated by ';', entries by
// ',', e.g. "1,2;3,4". Whitespace around rows and entries is ignored.
func ParseLiteral(s string) (Matrix, error) {
	trimmed := strings.TrimSpace(s)
	if trimmed == "" {
		return Matrix{}, fmt.Errorf("invalid matrix literal: empty string")
	}
	rowStrs := strings.Split(trimmed, ";")
	rows := make([][]float64, 0, len(rowStrs))
	cols := -1
	for i, rowStr := range rowStrs {
		rowStr = strings.TrimSpace(rowStr)
		if rowStr == "" {
			return Matrix{}, fmt.Errorf("invalid matrix literal: row %d is empty", i)
		}
		entryStrs := strings.Split(rowStr, ",")
		row := make([]float64, 0, len(entryStrs))
		for j, entryStr := range entryStrs {
			entryStr = strings.TrimSpace(entryStr)
			if entryStr == "" {
				return Matrix{}, fmt.Errorf("invalid matrix literal: empty entry at row %d, column %d", i, j)
			}
			v, err := strconv.ParseFloat(entryStr, 64)
			if err != nil {
				return Matrix{}, fmt.Errorf("invalid matrix literal: cannot parse %q at row %d, column %d: %v", entryStr, i, j, err)
			}
			// ParseFloat accepts "NaN"/"±Inf" spellings; reject them.
			if !isFinite(v) {
				return Matrix{}, fmt.Errorf("invalid matrix literal: non-finite entry %q at row %d, column %d", entryStr, i, j)
			}
			row = append(row, v)
		}
		if cols == -1 {
			cols = len(row)
		} else if len(row) != cols {
			return Matrix{}, fmt.Errorf("ragged matrix literal: row %d has %d entries, expected %d", i, len(row), cols)
		}
		rows = append(rows, row)
	}
	return FromRows(rows)
}

// Format renders m in the literal format parsed by ParseLiteral: rows
// separated by ';', entries by ','. Negative zero is normalized to "0".
// Format has no error return, so it returns "" for invalid matrices
// (including hand-built structs whose dimensions overflow int, where
// rows*cols could otherwise wrap around and spuriously match len(Data)).
func Format(m Matrix) string {
	if m.Rows <= 0 || m.Cols <= 0 || dimsOverflow(m.Rows, m.Cols) || len(m.Data) != m.Rows*m.Cols {
		return ""
	}
	var sb strings.Builder
	for i := 0; i < m.Rows; i++ {
		if i > 0 {
			sb.WriteByte(';')
		}
		for j := 0; j < m.Cols; j++ {
			if j > 0 {
				sb.WriteByte(',')
			}
			sb.WriteString(formatNumber(m.Data[i*m.Cols+j]))
		}
	}
	return sb.String()
}

// String returns m in the literal format (see Format).
func (m Matrix) String() string {
	return Format(m)
}
