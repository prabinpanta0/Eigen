#include "matcalc.h"

#include <cmath>
#include <cstddef>
#include <cstdint>
#include <limits>
#include <vector>

namespace {

using matrix = std::vector<double>;

// Relative pivot tolerance: a pivot is treated as zero (singular) iff
// best <= k_pivot_rel_eps * scale, where scale is the largest absolute
// entry of the ORIGINAL input matrix (0 for an all-zero matrix, giving
// eps == 0 so a zero pivot is singular). This is scale-aware: a tiny
// but well-scaled matrix such as [1e-13] is invertible, while a
// genuinely singular matrix such as [[1,2],[2,4]] is still detected.
constexpr double k_pivot_rel_eps = 1e-12;

// Checked size_t multiplication: returns false (no value written that
// callers may use) if rows * cols would overflow. Division-based so it
// is portable (MSVC has no __builtin_mul_overflow).
bool mul_ok(std::size_t rows, std::size_t cols, std::size_t* count) {
#if defined(__clang__) || defined(__GNUC__)
    std::size_t result = 0;
    if (__builtin_mul_overflow(rows, cols, &result)) {
        return false;
    }
    *count = result;
    return true;
#else
    if (cols != 0 && rows > std::numeric_limits<std::size_t>::max() / cols) {
        return false;
    }
    *count = rows * cols;
    return true;
#endif
}

bool valid(size_t rows, size_t cols, const double* data, const double* out) {
    return rows > 0 && cols > 0 && data != nullptr && out != nullptr;
}

// Precondition: mul_ok(rows, cols, ...) has already succeeded at the
// call site, so rows * cols cannot overflow here.
matrix copy(std::size_t rows, std::size_t cols, const double* data) {
    std::size_t count = 0;
    mul_ok(rows, cols, &count);  // validated by caller; count now safe
    matrix m(data, data + count);
    return m;
}

double max_abs(const double* data, std::size_t count) {
    double scale = 0.0;
    for (std::size_t i = 0; i < count; ++i) {
        double v = std::abs(data[i]);
        if (v > scale) {
            scale = v;
        }
    }
    return scale;
}

// Gaussian elimination with partial pivoting on a copy of `a`.
// Returns the determinant; `det` accumulates the pivot product.
// Scale-aware pivot policy: eps = k_pivot_rel_eps * scale, where scale
// is max |a_ij| of the original (copied, pre-elimination) input.
double determinant(std::size_t n, matrix a) {
    const double scale = max_abs(a.data(), a.size());
    const double eps = k_pivot_rel_eps * scale;
    double det = 1.0;
    for (std::size_t col = 0; col < n; ++col) {
        std::size_t pivot = col;
        double best = std::abs(a[col * n + col]);
        for (std::size_t row = col + 1; row < n; ++row) {
            double v = std::abs(a[row * n + col]);
            if (v > best) {
                best = v;
                pivot = row;
            }
        }
        if (best <= eps) {
            return 0.0;
        }
        if (pivot != col) {
            for (std::size_t j = 0; j < n; ++j) {
                std::swap(a[col * n + j], a[pivot * n + j]);
            }
            det = -det;
        }
        double piv = a[col * n + col];
        det *= piv;
        for (std::size_t row = col + 1; row < n; ++row) {
            double factor = a[row * n + col] / piv;
            if (factor == 0.0) {
                continue;
            }
            for (std::size_t j = col; j < n; ++j) {
                a[row * n + j] -= factor * a[col * n + j];
            }
        }
    }
    return det;
}

}  // namespace

extern "C" {

EIGEN_API eigen_status eigen_add(std::size_t a_rows, std::size_t a_cols,
                                 const double* a, std::size_t b_rows,
                                 std::size_t b_cols, const double* b,
                                 double* out) {
    try {
        if (!valid(a_rows, a_cols, a, out) || b == nullptr || b_rows == 0 ||
            b_cols == 0) {
            return EIGEN_ERR_BADARG;
        }
        std::size_t count = 0;
        std::size_t b_count = 0;
        if (!mul_ok(a_rows, a_cols, &count) ||
            !mul_ok(b_rows, b_cols, &b_count)) {
            return EIGEN_ERR_BADARG;
        }
        if (a_rows != b_rows || a_cols != b_cols) {
            return EIGEN_ERR_DIM;
        }
        // Materialise first: `out` may (partially) alias a or b.
        matrix result(count);
        for (std::size_t i = 0; i < count; ++i) {
            result[i] = a[i] + b[i];
        }
        for (std::size_t i = 0; i < count; ++i) {
            out[i] = result[i];
        }
        return EIGEN_OK;
    } catch (...) {
        return EIGEN_ERR_ALLOC;
    }
}

EIGEN_API eigen_status eigen_sub(std::size_t a_rows, std::size_t a_cols,
                                 const double* a, std::size_t b_rows,
                                 std::size_t b_cols, const double* b,
                                 double* out) {
    try {
        if (!valid(a_rows, a_cols, a, out) || b == nullptr || b_rows == 0 ||
            b_cols == 0) {
            return EIGEN_ERR_BADARG;
        }
        std::size_t count = 0;
        std::size_t b_count = 0;
        if (!mul_ok(a_rows, a_cols, &count) ||
            !mul_ok(b_rows, b_cols, &b_count)) {
            return EIGEN_ERR_BADARG;
        }
        if (a_rows != b_rows || a_cols != b_cols) {
            return EIGEN_ERR_DIM;
        }
        // Materialise first: `out` may (partially) alias a or b.
        matrix result(count);
        for (std::size_t i = 0; i < count; ++i) {
            result[i] = a[i] - b[i];
        }
        for (std::size_t i = 0; i < count; ++i) {
            out[i] = result[i];
        }
        return EIGEN_OK;
    } catch (...) {
        return EIGEN_ERR_ALLOC;
    }
}

EIGEN_API eigen_status eigen_mul(std::size_t a_rows, std::size_t a_cols,
                                 const double* a, std::size_t b_rows,
                                 std::size_t b_cols, const double* b,
                                 double* out) {
    try {
        if (!valid(a_rows, a_cols, a, out) || b == nullptr || b_rows == 0 ||
            b_cols == 0) {
            return EIGEN_ERR_BADARG;
        }
        std::size_t a_count = 0;
        std::size_t b_count = 0;
        if (!mul_ok(a_rows, a_cols, &a_count) ||
            !mul_ok(b_rows, b_cols, &b_count)) {
            return EIGEN_ERR_BADARG;
        }
        if (a_cols != b_rows) {
            return EIGEN_ERR_DIM;
        }
        std::size_t result_count = 0;
        if (!mul_ok(a_rows, b_cols, &result_count)) {
            return EIGEN_ERR_BADARG;
        }
        // Materialise the result first: `out` may alias an operand.
        // No zero-skip: 0 * Inf/NaN must propagate per IEEE 754.
        matrix result(result_count, 0.0);
        for (std::size_t i = 0; i < a_rows; ++i) {
            for (std::size_t k = 0; k < a_cols; ++k) {
                double aik = a[i * a_cols + k];
                for (std::size_t j = 0; j < b_cols; ++j) {
                    result[i * b_cols + j] += aik * b[k * b_cols + j];
                }
            }
        }
        for (std::size_t i = 0; i < result.size(); ++i) {
            out[i] = result[i];
        }
        return EIGEN_OK;
    } catch (...) {
        return EIGEN_ERR_ALLOC;
    }
}

EIGEN_API eigen_status eigen_scale(std::size_t rows, std::size_t cols,
                                   const double* a, double scalar,
                                   double* out) {
    try {
        if (!valid(rows, cols, a, out)) {
            return EIGEN_ERR_BADARG;
        }
        std::size_t count = 0;
        if (!mul_ok(rows, cols, &count)) {
            return EIGEN_ERR_BADARG;
        }
        // Materialise first: `out` may alias a.
        matrix result(count);
        for (std::size_t i = 0; i < count; ++i) {
            result[i] = a[i] * scalar;
        }
        for (std::size_t i = 0; i < count; ++i) {
            out[i] = result[i];
        }
        return EIGEN_OK;
    } catch (...) {
        return EIGEN_ERR_ALLOC;
    }
}

EIGEN_API eigen_status eigen_transpose(std::size_t rows, std::size_t cols,
                                       const double* a, double* out) {
    try {
        if (!valid(rows, cols, a, out)) {
            return EIGEN_ERR_BADARG;
        }
        std::size_t count = 0;
        if (!mul_ok(rows, cols, &count)) {
            return EIGEN_ERR_BADARG;
        }
        matrix result(count);
        for (std::size_t i = 0; i < rows; ++i) {
            for (std::size_t j = 0; j < cols; ++j) {
                result[j * rows + i] = a[i * cols + j];
            }
        }
        for (std::size_t i = 0; i < result.size(); ++i) {
            out[i] = result[i];
        }
        return EIGEN_OK;
    } catch (...) {
        return EIGEN_ERR_ALLOC;
    }
}

EIGEN_API eigen_status eigen_det(std::size_t rows, std::size_t cols,
                                 const double* a, double* out) {
    try {
        if (!valid(rows, cols, a, out)) {
            return EIGEN_ERR_BADARG;
        }
        std::size_t count = 0;
        if (!mul_ok(rows, cols, &count)) {
            return EIGEN_ERR_BADARG;
        }
        if (rows != cols) {
            return EIGEN_ERR_DIM;
        }
        *out = determinant(rows, copy(rows, cols, a));
        return EIGEN_OK;
    } catch (...) {
        return EIGEN_ERR_ALLOC;
    }
}

EIGEN_API eigen_status eigen_inverse(std::size_t rows, std::size_t cols,
                                     const double* a, double* out) {
    try {
        if (!valid(rows, cols, a, out)) {
            return EIGEN_ERR_BADARG;
        }
        std::size_t count = 0;
        if (!mul_ok(rows, cols, &count)) {
            return EIGEN_ERR_BADARG;
        }
        if (rows != cols) {
            return EIGEN_ERR_DIM;
        }
        std::size_t n = rows;
        std::size_t width = 0;
        std::size_t aug_count = 0;
        if (!mul_ok(2, n, &width) || !mul_ok(n, width, &aug_count)) {
            return EIGEN_ERR_BADARG;
        }
        const double eps = k_pivot_rel_eps * max_abs(a, count);
        // Augment with the identity: [A | I], Gauss-Jordan with pivoting.
        matrix aug(aug_count, 0.0);
        for (std::size_t i = 0; i < n; ++i) {
            for (std::size_t j = 0; j < n; ++j) {
                aug[i * 2 * n + j] = a[i * n + j];
            }
            aug[i * 2 * n + n + i] = 1.0;
        }
        for (std::size_t col = 0; col < n; ++col) {
            std::size_t pivot = col;
            double best = std::abs(aug[col * 2 * n + col]);
            for (std::size_t row = col + 1; row < n; ++row) {
                double v = std::abs(aug[row * 2 * n + col]);
                if (v > best) {
                    best = v;
                    pivot = row;
                }
            }
            if (best <= eps) {
                return EIGEN_ERR_SINGULAR;
            }
            if (pivot != col) {
                for (std::size_t j = 0; j < 2 * n; ++j) {
                    std::swap(aug[col * 2 * n + j], aug[pivot * 2 * n + j]);
                }
            }
            double piv = aug[col * 2 * n + col];
            for (std::size_t j = 0; j < 2 * n; ++j) {
                aug[col * 2 * n + j] /= piv;
            }
            for (std::size_t row = 0; row < n; ++row) {
                if (row == col) {
                    continue;
                }
                double factor = aug[row * 2 * n + col];
                if (factor == 0.0) {
                    continue;
                }
                for (std::size_t j = 0; j < 2 * n; ++j) {
                    aug[row * 2 * n + j] -= factor * aug[col * 2 * n + j];
                }
            }
        }
        for (std::size_t i = 0; i < n; ++i) {
            for (std::size_t j = 0; j < n; ++j) {
                out[i * n + j] = aug[i * 2 * n + n + j];
            }
        }
        return EIGEN_OK;
    } catch (...) {
        return EIGEN_ERR_ALLOC;
    }
}

EIGEN_API const char* eigen_status_str(eigen_status status) {
    switch (status) {
        case EIGEN_OK: return "ok";
        case EIGEN_ERR_DIM: return "dimension mismatch";
        case EIGEN_ERR_BADARG: return "invalid argument";
        case EIGEN_ERR_SINGULAR: return "singular matrix";
        case EIGEN_ERR_ALLOC: return "allocation failure";
    }
    return "unknown error";
}

}  // extern "C"
