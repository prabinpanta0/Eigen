use std::fmt;

/// Relative pivot tolerance factor for singularity checks in [`det`] and
/// [`inverse`].
///
/// The check is scale-aware: a pivot is treated as singular when
/// `pivot_abs <= PIVOT_TOLERANCE * max|a_ij|`, where `max|a_ij|` is the
/// largest absolute entry of the input matrix (see `pivot_epsilon`).
/// This is *not* an absolute threshold, so a well-scaled tiny matrix such
/// as `[[1e-13]]` is not singular, while a large-magnitude singular matrix
/// is still detected.
pub const PIVOT_TOLERANCE: f64 = 1e-12;

/// Scale-aware singularity threshold for `m`:
/// `eps = PIVOT_TOLERANCE * max|a_ij|` over the input matrix.
///
/// For the all-zero matrix `max|a_ij| == 0`, hence `eps == 0`, and the
/// subsequent `pivot <= eps` check (`0 <= 0`) still reports singularity.
fn pivot_epsilon(m: &Matrix) -> f64 {
    let max_abs = m.data.iter().fold(0.0f64, |acc, &v| acc.max(v.abs()));
    PIVOT_TOLERANCE * max_abs
}

#[derive(Debug, Clone, PartialEq)]
pub struct Matrix {
    rows: usize,
    cols: usize,
    data: Vec<f64>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum EigenError {
    DimensionMismatch,
    NonSquare,
    Singular,
    RaggedLiteral,
    EmptyLiteral,
    ParseFloat,
    InvalidDimensions,
    NonFiniteEntry,
}

impl fmt::Display for EigenError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        let msg = match self {
            EigenError::DimensionMismatch => "dimension mismatch",
            EigenError::NonSquare => "matrix is not square",
            EigenError::Singular => "matrix is singular",
            EigenError::RaggedLiteral => "ragged matrix literal: rows have different lengths",
            EigenError::EmptyLiteral => "empty matrix literal",
            EigenError::ParseFloat => "failed to parse float",
            EigenError::InvalidDimensions => "invalid matrix dimensions or data length",
            EigenError::NonFiniteEntry => "non-finite matrix entry or scalar",
        };
        write!(f, "{}", msg)
    }
}

impl std::error::Error for EigenError {}

pub type Result<T> = std::result::Result<T, EigenError>;

impl Matrix {
    pub fn new(rows: usize, cols: usize, data: Vec<f64>) -> Result<Matrix> {
        if rows == 0 || cols == 0 {
            return Err(EigenError::InvalidDimensions);
        }
        let expected = rows
            .checked_mul(cols)
            .ok_or(EigenError::InvalidDimensions)?;
        if data.len() != expected {
            return Err(EigenError::InvalidDimensions);
        }
        if !data.iter().all(|v| v.is_finite()) {
            return Err(EigenError::NonFiniteEntry);
        }
        Ok(Matrix { rows, cols, data })
    }

    pub fn from_rows(rows_slice: &[&[f64]]) -> Result<Matrix> {
        if rows_slice.is_empty() || rows_slice[0].is_empty() {
            return Err(EigenError::EmptyLiteral);
        }
        let cols = rows_slice[0].len();
        if rows_slice.iter().any(|r| r.len() != cols) {
            return Err(EigenError::RaggedLiteral);
        }
        let capacity = rows_slice
            .len()
            .checked_mul(cols)
            .ok_or(EigenError::InvalidDimensions)?;
        let mut data = Vec::with_capacity(capacity);
        for r in rows_slice {
            data.extend_from_slice(r);
        }
        // Finiteness is validated by Matrix::new.
        Matrix::new(rows_slice.len(), cols, data)
    }

    pub fn rows(&self) -> usize {
        self.rows
    }

    pub fn cols(&self) -> usize {
        self.cols
    }

    pub fn data(&self) -> &[f64] {
        &self.data
    }

    pub fn get(&self, row: usize, col: usize) -> f64 {
        assert!(
            row < self.rows,
            "matrix row index out of bounds: row={} for {}x{} matrix",
            row,
            self.rows,
            self.cols
        );
        assert!(
            col < self.cols,
            "matrix column index out of bounds: col={} for {}x{} matrix",
            col,
            self.rows,
            self.cols
        );
        self.data[row * self.cols + col]
    }

    // Method wrappers delegating to the free functions.
    pub fn add(&self, other: &Matrix) -> Result<Matrix> {
        crate::add(self, other)
    }

    pub fn sub(&self, other: &Matrix) -> Result<Matrix> {
        crate::sub(self, other)
    }

    pub fn mul(&self, other: &Matrix) -> Result<Matrix> {
        crate::mul(self, other)
    }

    pub fn scale(&self, scalar: f64) -> Result<Matrix> {
        crate::scale(self, scalar)
    }

    pub fn transpose(&self) -> Result<Matrix> {
        crate::transpose(self)
    }

    pub fn det(&self) -> Result<f64> {
        crate::det(self)
    }

    pub fn inverse(&self) -> Result<Matrix> {
        crate::inverse(self)
    }
}

pub fn add(a: &Matrix, b: &Matrix) -> Result<Matrix> {
    if a.rows != b.rows || a.cols != b.cols {
        return Err(EigenError::DimensionMismatch);
    }
    let data = a
        .data
        .iter()
        .zip(b.data.iter())
        .map(|(x, y)| x + y)
        .collect();
    Matrix::new(a.rows, a.cols, data)
}

pub fn sub(a: &Matrix, b: &Matrix) -> Result<Matrix> {
    if a.rows != b.rows || a.cols != b.cols {
        return Err(EigenError::DimensionMismatch);
    }
    let data = a
        .data
        .iter()
        .zip(b.data.iter())
        .map(|(x, y)| x - y)
        .collect();
    Matrix::new(a.rows, a.cols, data)
}

pub fn mul(a: &Matrix, b: &Matrix) -> Result<Matrix> {
    if a.cols != b.rows {
        return Err(EigenError::DimensionMismatch);
    }
    let len = a
        .rows
        .checked_mul(b.cols)
        .ok_or(EigenError::InvalidDimensions)?;
    let mut data = vec![0.0; len];
    for i in 0..a.rows {
        for k in 0..a.cols {
            let aik = a.data[i * a.cols + k];
            if aik == 0.0 {
                continue;
            }
            for j in 0..b.cols {
                data[i * b.cols + j] += aik * b.data[k * b.cols + j];
            }
        }
    }
    Matrix::new(a.rows, b.cols, data)
}

pub fn scale(m: &Matrix, scalar: f64) -> Result<Matrix> {
    if !scalar.is_finite() {
        return Err(EigenError::NonFiniteEntry);
    }
    let data = m.data.iter().map(|x| x * scalar).collect();
    // Matrix::new also rejects a non-finite result (e.g. overflow to inf).
    Matrix::new(m.rows, m.cols, data)
}

pub fn transpose(m: &Matrix) -> Result<Matrix> {
    let len = m
        .rows
        .checked_mul(m.cols)
        .ok_or(EigenError::InvalidDimensions)?;
    let mut data = vec![0.0; len];
    for i in 0..m.rows {
        for j in 0..m.cols {
            data[j * m.rows + i] = m.data[i * m.cols + j];
        }
    }
    Matrix::new(m.cols, m.rows, data)
}

/// Determinant via Gaussian elimination with partial pivoting.
///
/// Singularity uses a scale-aware threshold: with
/// `eps = PIVOT_TOLERANCE * max|a_ij|` over the input matrix
/// (`eps = 0` for the all-zero matrix), a pivot with `pivot_abs <= eps`
/// makes the determinant `0.0` rather than erroring.
pub fn det(m: &Matrix) -> Result<f64> {
    if m.rows != m.cols {
        return Err(EigenError::NonSquare);
    }
    let n = m.rows;
    let mut a = m.data.clone();
    let mut result = 1.0f64;
    let eps = pivot_epsilon(m);

    for col in 0..n {
        // Partial pivoting: find row with largest absolute value in this column.
        let mut pivot_row = col;
        let mut pivot_abs = a[col * n + col].abs();
        for r in (col + 1)..n {
            let v = a[r * n + col].abs();
            if v > pivot_abs {
                pivot_abs = v;
                pivot_row = r;
            }
        }
        if pivot_abs <= eps {
            return Ok(0.0);
        }
        if pivot_row != col {
            for j in 0..n {
                a.swap(col * n + j, pivot_row * n + j);
            }
            result = -result;
        }
        let pivot = a[col * n + col];
        result *= pivot;
        // Eliminate below.
        for r in (col + 1)..n {
            let factor = a[r * n + col] / pivot;
            if factor != 0.0 {
                for j in col..n {
                    let v = a[col * n + j] * factor;
                    a[r * n + j] -= v;
                }
            }
        }
    }
    Ok(result)
}

/// Inverse via Gauss-Jordan elimination with partial pivoting.
///
/// Singularity uses a scale-aware threshold: with
/// `eps = PIVOT_TOLERANCE * max|a_ij|` over the input matrix
/// (`eps = 0` for the all-zero matrix, computed before augmentation so
/// the identity block does not affect the scale), a pivot with
/// `pivot_abs <= eps` yields `Err(EigenError::Singular)`.
pub fn inverse(m: &Matrix) -> Result<Matrix> {
    if m.rows != m.cols {
        return Err(EigenError::NonSquare);
    }
    let eps = pivot_epsilon(m);
    let n = m.rows;
    // Build augmented matrix [m | I], width 2n.
    let width = n
        .checked_mul(2)
        .ok_or(EigenError::InvalidDimensions)?;
    let aug_len = n
        .checked_mul(width)
        .ok_or(EigenError::InvalidDimensions)?;
    let mut a = vec![0.0; aug_len];
    for i in 0..n {
        for j in 0..n {
            a[i * width + j] = m.data[i * m.cols + j];
        }
        a[i * width + n + i] = 1.0;
    }

    for col in 0..n {
        let mut pivot_row = col;
        let mut pivot_abs = a[col * width + col].abs();
        for r in (col + 1)..n {
            let v = a[r * width + col].abs();
            if v > pivot_abs {
                pivot_abs = v;
                pivot_row = r;
            }
        }
        if pivot_abs <= eps {
            return Err(EigenError::Singular);
        }
        if pivot_row != col {
            for j in 0..width {
                a.swap(col * width + j, pivot_row * width + j);
            }
        }
        let pivot = a[col * width + col];
        for j in 0..width {
            a[col * width + j] /= pivot;
        }
        // Eliminate other rows (Gauss-Jordan).
        for r in 0..n {
            if r == col {
                continue;
            }
            let factor = a[r * width + col];
            if factor != 0.0 {
                for j in 0..width {
                    let v = a[col * width + j] * factor;
                    a[r * width + j] -= v;
                }
            }
        }
    }

    let len = n.checked_mul(n).ok_or(EigenError::InvalidDimensions)?;
    let mut data = vec![0.0; len];
    for i in 0..n {
        for j in 0..n {
            data[i * n + j] = a[i * width + n + j];
        }
    }
    Matrix::new(n, n, data)
}

pub fn parse_literal(s: &str) -> Result<Matrix> {
    let trimmed = s.trim();
    if trimmed.is_empty() {
        return Err(EigenError::EmptyLiteral);
    }
    let mut rows_data: Vec<Vec<f64>> = Vec::new();
    for row_str in trimmed.split(';') {
        let row_str = row_str.trim();
        if row_str.is_empty() {
            return Err(EigenError::EmptyLiteral);
        }
        let mut row = Vec::new();
        for entry in row_str.split(',') {
            let entry = entry.trim();
            if entry.is_empty() {
                return Err(EigenError::ParseFloat);
            }
            match entry.parse::<f64>() {
                Ok(v) if v.is_finite() => row.push(v),
                Ok(_) => return Err(EigenError::NonFiniteEntry),
                Err(_) => return Err(EigenError::ParseFloat),
            }
        }
        if row.is_empty() {
            return Err(EigenError::EmptyLiteral);
        }
        rows_data.push(row);
    }
    if rows_data.is_empty() {
        return Err(EigenError::EmptyLiteral);
    }
    let cols = rows_data[0].len();
    if rows_data.iter().any(|r| r.len() != cols) {
        return Err(EigenError::RaggedLiteral);
    }
    let capacity = rows_data
        .len()
        .checked_mul(cols)
        .ok_or(EigenError::InvalidDimensions)?;
    let mut data = Vec::with_capacity(capacity);
    for r in &rows_data {
        data.extend_from_slice(r);
    }
    Matrix::new(rows_data.len(), cols, data)
}

pub fn format(m: &Matrix) -> String {
    m.to_string()
}

fn fmt_entry(v: f64) -> String {
    // Normalize -0.0 to 0 for cleaner output.
    let v = if v == 0.0 { 0.0 } else { v };
    format!("{}", v)
}

impl fmt::Display for Matrix {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        for i in 0..self.rows {
            if i > 0 {
                write!(f, ";")?;
            }
            for j in 0..self.cols {
                if j > 0 {
                    write!(f, ",")?;
                }
                write!(f, "{}", fmt_entry(self.data[i * self.cols + j]))?;
            }
        }
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn literal_round_trip() {
        let m = parse_literal("1,2;3,4").expect("parse should succeed");
        assert_eq!(m.rows(), 2);
        assert_eq!(m.cols(), 2);
        assert_eq!(m.data(), &[1.0, 2.0, 3.0, 4.0]);
        assert_eq!(format(&m), "1,2;3,4");
        let m2 = parse_literal(&format(&m)).expect("reparse should succeed");
        assert_eq!(m, m2);
    }

    #[test]
    fn literal_round_trip_rect_and_negative() {
        let s = "1,-2,3.5;0,4,-5";
        let m = parse_literal(s).expect("parse should succeed");
        assert_eq!(m.rows(), 2);
        assert_eq!(m.cols(), 3);
        assert_eq!(format(&m), s);
        let m2 = parse_literal(&format(&m)).expect("reparse");
        assert_eq!(m, m2);
    }

    #[test]
    fn literal_single_entry() {
        let m = parse_literal("42").expect("parse");
        assert_eq!(m.rows(), 1);
        assert_eq!(m.cols(), 1);
        assert_eq!(format(&m), "42");
    }

    #[test]
    fn literal_whitespace_tolerated() {
        let m = parse_literal(" 1 , 2 ; 3 , 4 ").expect("parse");
        assert_eq!(format(&m), "1,2;3,4");
    }

    #[test]
    fn literal_ragged_rejected() {
        assert_eq!(
            parse_literal("1,2;3"),
            Err(EigenError::RaggedLiteral)
        );
        assert_eq!(
            parse_literal("1;2,3"),
            Err(EigenError::RaggedLiteral)
        );
        assert_eq!(
            parse_literal("1,2,3;4,5"),
            Err(EigenError::RaggedLiteral)
        );
    }

    #[test]
    fn literal_empty_rejected() {
        assert_eq!(parse_literal(""), Err(EigenError::EmptyLiteral));
        assert_eq!(parse_literal("   "), Err(EigenError::EmptyLiteral));
    }

    #[test]
    fn literal_bad_float_rejected() {
        assert_eq!(parse_literal("1,x;3,4"), Err(EigenError::ParseFloat));
    }

    #[test]
    fn from_rows_ragged_rejected() {
        let rows: [&[f64]; 2] = [&[1.0, 2.0], &[3.0]];
        assert_eq!(Matrix::from_rows(&rows), Err(EigenError::RaggedLiteral));
    }

    #[test]
    fn from_rows_empty_rejected() {
        assert_eq!(Matrix::from_rows(&[]), Err(EigenError::EmptyLiteral));
        let rows: [&[f64]; 1] = [&[]];
        assert_eq!(Matrix::from_rows(&rows), Err(EigenError::EmptyLiteral));
    }

    #[test]
    fn new_wrong_length_rejected() {
        assert!(Matrix::new(2, 2, vec![1.0, 2.0, 3.0]).is_err());
    }

    #[test]
    fn basic_ops() {
        let a = Matrix::from_rows(&[&[1.0, 2.0], &[3.0, 4.0]]).unwrap();
        let b = Matrix::from_rows(&[&[5.0, 6.0], &[7.0, 8.0]]).unwrap();
        assert_eq!(format(&add(&a, &b).unwrap()), "6,8;10,12");
        assert_eq!(format(&sub(&b, &a).unwrap()), "4,4;4,4");
        assert_eq!(format(&mul(&a, &b).unwrap()), "19,22;43,50");
        assert_eq!(format(&scale(&a, 2.5).unwrap()), "2.5,5;7.5,10");
        assert_eq!(format(&transpose(&a).unwrap()), "1,3;2,4");
        assert!((det(&a).unwrap() - (-2.0)).abs() < 1e-12);
        let inv = inverse(&a).unwrap();
        let prod = mul(&a, &inv).unwrap();
        let ident = [1.0, 0.0, 0.0, 1.0];
        for (g, e) in prod.data().iter().zip(ident.iter()) {
            assert!((g - e).abs() < 1e-12, "identity product: {} vs {}", g, e);
        }
    }

    #[test]
    fn error_cases() {
        let a = Matrix::from_rows(&[&[1.0, 2.0]]).unwrap();
        let b = Matrix::from_rows(&[&[1.0], &[2.0]]).unwrap();
        assert_eq!(add(&a, &b), Err(EigenError::DimensionMismatch));
        assert_eq!(det(&a), Err(EigenError::NonSquare));
        assert_eq!(inverse(&a), Err(EigenError::NonSquare));
        let sing =
            Matrix::from_rows(&[&[1.0, 2.0], &[2.0, 4.0]]).unwrap();
        assert_eq!(inverse(&sing), Err(EigenError::Singular));
        assert_eq!(det(&sing), Ok(0.0));
    }

    #[test]
    fn det_tiny_entry_not_singular() {
        // Scale-aware: eps = 1e-12 * 1e-13 = 1e-25 < pivot 1e-13.
        // (The old absolute 1e-12 threshold would wrongly return 0.0.)
        let m = Matrix::from_rows(&[&[1e-13]]).unwrap();
        assert_eq!(det(&m), Ok(1e-13));
    }

    #[test]
    fn inverse_tiny_entry_not_singular() {
        let m = Matrix::from_rows(&[&[1e-13]]).unwrap();
        let inv = inverse(&m).expect("tiny-but-well-scaled inverse should succeed");
        let expected = Matrix::from_rows(&[&[1e13]]).unwrap();
        assert_eq!(inv.data(), expected.data());
    }

    #[test]
    fn scaled_singular_is_singular() {
        // Exactly singular at large scale: eps = 1e-12 * 4e13 = 40.
        let m =
            Matrix::from_rows(&[&[1e13, 2e13], &[2e13, 4e13]]).unwrap();
        assert_eq!(inverse(&m), Err(EigenError::Singular));
        assert_eq!(det(&m), Ok(0.0));
    }

    #[test]
    fn zero_matrix_is_singular() {
        // All-zero: max|a_ij| = 0, so eps = 0, and pivot 0 <= 0.
        let one = Matrix::from_rows(&[&[0.0]]).unwrap();
        assert_eq!(inverse(&one), Err(EigenError::Singular));
        assert_eq!(det(&one), Ok(0.0));
        let two = Matrix::from_rows(&[&[0.0, 0.0], &[0.0, 0.0]]).unwrap();
        assert_eq!(inverse(&two), Err(EigenError::Singular));
        assert_eq!(det(&two), Ok(0.0));
    }

    #[test]
    fn error_display_and_trait() {
        let e = EigenError::Singular;
        assert!(!format!("{}", e).is_empty());
        let _: &dyn std::error::Error = &e;
    }

    #[test]
    fn new_overflow_dims_rejected() {
        // (usize::MAX/2 + 1) * 2 wraps to 0 on 64-bit; must not panic in debug.
        let rows = usize::MAX / 2 + 1;
        let cols = 2usize;
        let wrapped = rows.wrapping_mul(cols);
        let data = vec![0.0; wrapped];
        assert_eq!(
            Matrix::new(rows, cols, data),
            Err(EigenError::InvalidDimensions)
        );
        assert_eq!(
            Matrix::new(usize::MAX, usize::MAX, Vec::new()),
            Err(EigenError::InvalidDimensions)
        );
    }

    #[test]
    fn new_zero_dims_rejected() {
        assert_eq!(
            Matrix::new(0, 2, Vec::new()),
            Err(EigenError::InvalidDimensions)
        );
        assert_eq!(
            Matrix::new(2, 0, Vec::new()),
            Err(EigenError::InvalidDimensions)
        );
        assert_eq!(
            Matrix::new(0, 0, Vec::new()),
            Err(EigenError::InvalidDimensions)
        );
    }

    #[test]
    fn get_in_bounds() {
        let m = Matrix::from_rows(&[&[1.0, 2.0], &[3.0, 4.0]]).unwrap();
        assert_eq!(m.get(0, 0), 1.0);
        assert_eq!(m.get(0, 1), 2.0);
        assert_eq!(m.get(1, 0), 3.0);
        assert_eq!(m.get(1, 1), 4.0);
    }

    #[test]
    #[should_panic(expected = "matrix column index out of bounds")]
    fn get_col_out_of_bounds_panics() {
        // Flat index 0*2+2 == 2 is within data range but col is out of range.
        let m = Matrix::from_rows(&[&[1.0, 2.0], &[3.0, 4.0]]).unwrap();
        let _ = m.get(0, 2);
    }

    #[test]
    #[should_panic(expected = "matrix row index out of bounds")]
    fn get_row_out_of_bounds_panics() {
        let m = Matrix::from_rows(&[&[1.0, 2.0], &[3.0, 4.0]]).unwrap();
        let _ = m.get(2, 0);
    }

    #[test]
    fn parse_literal_non_finite_rejected() {
        assert_eq!(
            parse_literal("NaN,1;2,3"),
            Err(EigenError::NonFiniteEntry)
        );
        assert_eq!(
            parse_literal("inf,1;2,3"),
            Err(EigenError::NonFiniteEntry)
        );
        assert_eq!(
            parse_literal("-inf,1;2,3"),
            Err(EigenError::NonFiniteEntry)
        );
        assert_eq!(
            parse_literal("infinity,1;2,3"),
            Err(EigenError::NonFiniteEntry)
        );
    }

    #[test]
    fn constructors_non_finite_rejected() {
        assert_eq!(
            Matrix::new(1, 2, vec![f64::NAN, 1.0]),
            Err(EigenError::NonFiniteEntry)
        );
        assert_eq!(
            Matrix::new(1, 2, vec![f64::INFINITY, 1.0]),
            Err(EigenError::NonFiniteEntry)
        );
        let rows: [&[f64]; 1] = [&[f64::NEG_INFINITY, 1.0]];
        assert_eq!(
            Matrix::from_rows(&rows),
            Err(EigenError::NonFiniteEntry)
        );
    }

    #[test]
    fn scale_non_finite_rejected() {
        let a = Matrix::from_rows(&[&[1.0, 2.0], &[3.0, 4.0]]).unwrap();
        assert_eq!(scale(&a, f64::NAN), Err(EigenError::NonFiniteEntry));
        assert_eq!(
            scale(&a, f64::INFINITY),
            Err(EigenError::NonFiniteEntry)
        );
        assert_eq!(
            a.scale(f64::NEG_INFINITY),
            Err(EigenError::NonFiniteEntry)
        );
    }
}
