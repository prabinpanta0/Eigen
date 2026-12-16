package eigen

import (
	"fmt"
	"math"
	"strconv"
	"strings"
)

// pivotTolerance is the threshold below which a pivot is treated as zero.
const pivotTolerance = 1e-12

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
	if len(data) != rows*cols {
		return Matrix{}, fmt.Errorf("invalid data length %d for %dx%d matrix: expected %d values", len(data), rows, cols, rows*cols)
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
	if len(m.Data) != m.Rows*m.Cols {
		return fmt.Errorf("invalid data length %d for %dx%d matrix: expected %d values", len(m.Data), m.Rows, m.Cols, m.Rows*m.Cols)
	}
	return nil
}

// At returns the element at row i, column j. It panics if out of range,
// mirroring slice indexing.
func (m Matrix) At(i, j int) float64 {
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
	return Matrix{Rows: a.Rows, Cols: b.Cols, Data: data}, nil
}

// Scale returns scalar*m.
func Scale(m Matrix, scalar float64) (Matrix, error) {
	if err := m.validate(); err != nil {
		return Matrix{}, err
	}
	data := make([]float64, len(m.Data))
	for i, v := range m.Data {
		data[i] = scalar * v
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
	a := make([]float64, len(m.Data))
	copy(a, m.Data)
	det := 1.0
	for col := 0; col < n; col++ {
		pivot := col
		maxAbs := math.Abs(a[col*n+col])
		for r := col + 1; r < n; r++ {
			if v := math.Abs(a[r*n+col]); v > maxAbs {
				maxAbs = v
				pivot = r
			}
		}
		if maxAbs < pivotTolerance {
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
		maxAbs := math.Abs(aug[col*width+col])
		for r := col + 1; r < n; r++ {
			if v := math.Abs(aug[r*width+col]); v > maxAbs {
				maxAbs = v
				pivot = r
			}
		}
		if maxAbs < pivotTolerance {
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
// separated by ';', entries by ','.
func Format(m Matrix) string {
	if m.Rows <= 0 || m.Cols <= 0 || len(m.Data) != m.Rows*m.Cols {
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
			sb.WriteString(strconv.FormatFloat(m.Data[i*m.Cols+j], 'g', -1, 64))
		}
	}
	return sb.String()
}

// String returns m in the literal format (see Format).
func (m Matrix) String() string {
	return Format(m)
}
