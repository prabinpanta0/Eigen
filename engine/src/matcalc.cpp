#include "matcalc.h"

#include <cmath>
#include <cstddef>
#include <vector>

namespace {

using matrix = std::vector<double>;

constexpr double k_pivot_eps = 1e-12;

bool valid(size_t rows, size_t cols, const double* data, const double* out) {
    return rows > 0 && cols > 0 && data != nullptr && out != nullptr;
}

matrix copy(std::size_t rows, std::size_t cols, const double* data) {
    matrix m(data, data + rows * cols);
    return m;
}

// Gaussian elimination with partial pivoting on a copy of `a`.
// Returns the determinant; `det` accumulates the pivot product.
double determinant(std::size_t n, matrix a) {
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
        if (best <= k_pivot_eps) {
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

eigen_status eigen_add(std::size_t a_rows, std::size_t a_cols, const double* a,
                       std::size_t b_rows, std::size_t b_cols, const double* b,
                       double* out) {
    try {
        if (!valid(a_rows, a_cols, a, out) || b == nullptr || b_rows == 0 ||
            b_cols == 0) {
            return EIGEN_ERR_BADARG;
        }
        if (a_rows != b_rows || a_cols != b_cols) {
            return EIGEN_ERR_DIM;
        }
        for (std::size_t i = 0; i < a_rows * a_cols; ++i) {
            out[i] = a[i] + b[i];
        }
        return EIGEN_OK;
    } catch (...) {
        return EIGEN_ERR_ALLOC;
    }
}

eigen_status eigen_sub(std::size_t a_rows, std::size_t a_cols, const double* a,
                       std::size_t b_rows, std::size_t b_cols, const double* b,
                       double* out) {
    try {
        if (!valid(a_rows, a_cols, a, out) || b == nullptr || b_rows == 0 ||
            b_cols == 0) {
            return EIGEN_ERR_BADARG;
        }
        if (a_rows != b_rows || a_cols != b_cols) {
            return EIGEN_ERR_DIM;
        }
        for (std::size_t i = 0; i < a_rows * a_cols; ++i) {
            out[i] = a[i] - b[i];
        }
        return EIGEN_OK;
    } catch (...) {
        return EIGEN_ERR_ALLOC;
    }
}

eigen_status eigen_mul(std::size_t a_rows, std::size_t a_cols, const double* a,
                       std::size_t b_rows, std::size_t b_cols, const double* b,
                       double* out) {
    try {
        if (!valid(a_rows, a_cols, a, out) || b == nullptr || b_rows == 0 ||
            b_cols == 0) {
            return EIGEN_ERR_BADARG;
        }
        if (a_cols != b_rows) {
            return EIGEN_ERR_DIM;
        }
        // Materialise the result first: `out` may alias an operand.
        matrix result(a_rows * b_cols, 0.0);
        for (std::size_t i = 0; i < a_rows; ++i) {
            for (std::size_t k = 0; k < a_cols; ++k) {
                double aik = a[i * a_cols + k];
                if (aik == 0.0) {
                    continue;
                }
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

eigen_status eigen_scale(std::size_t rows, std::size_t cols, const double* a,
                         double scalar, double* out) {
    try {
        if (!valid(rows, cols, a, out)) {
            return EIGEN_ERR_BADARG;
        }
        for (std::size_t i = 0; i < rows * cols; ++i) {
            out[i] = a[i] * scalar;
        }
        return EIGEN_OK;
    } catch (...) {
        return EIGEN_ERR_ALLOC;
    }
}

eigen_status eigen_transpose(std::size_t rows, std::size_t cols, const double* a,
                             double* out) {
    try {
        if (!valid(rows, cols, a, out)) {
            return EIGEN_ERR_BADARG;
        }
        matrix result(rows * cols);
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

eigen_status eigen_det(std::size_t rows, std::size_t cols, const double* a,
                       double* out) {
    try {
        if (!valid(rows, cols, a, out)) {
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

eigen_status eigen_inverse(std::size_t rows, std::size_t cols, const double* a,
                           double* out) {
    try {
        if (!valid(rows, cols, a, out)) {
            return EIGEN_ERR_BADARG;
        }
        if (rows != cols) {
            return EIGEN_ERR_DIM;
        }
        std::size_t n = rows;
        // Augment with the identity: [A | I], Gauss-Jordan with pivoting.
        matrix aug(n * 2 * n, 0.0);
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
            if (best <= k_pivot_eps) {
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

const char* eigen_status_str(eigen_status status) {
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
