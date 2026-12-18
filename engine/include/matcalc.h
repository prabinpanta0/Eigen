#ifndef EIGEN_MATCALC_H
#define EIGEN_MATCALC_H

// C ABI of the Eigen matrix engine.
//
// Matrices are dense, row-major arrays of doubles with `rows * cols`
// elements. `out` must point to a caller-owned buffer of the result size
// (for binary ops the caller guarantees it matches operand A for
// add/sub/scale/transpose-adjusted shapes, operand dimensions are
// validated before anything is written). `out` may alias an operand
// (exactly or partially): elementwise/binary results are materialised
// into a temporary buffer before being copied to `out`.
//
// No C++ exception ever crosses this boundary: failures are reported as
// an eigen_status code. See CONTRIBUTING.md, rule 2.

#include <stddef.h>

#if defined(_WIN32) || defined(_WIN64)
#if defined(EIGEN_BUILDING_ENGINE)
#define EIGEN_API __declspec(dllexport)
#else
#define EIGEN_API __declspec(dllimport)
#endif
#else
#define EIGEN_API __attribute__((visibility("default")))
#endif

#ifdef __cplusplus
extern "C" {
#endif

typedef enum {
    EIGEN_OK = 0,
    EIGEN_ERR_DIM = 1,       // shape mismatch / non-square where square required
    EIGEN_ERR_BADARG = 2,    // null pointer or zero-sized dimension
    EIGEN_ERR_SINGULAR = 3,  // matrix has no inverse
    EIGEN_ERR_ALLOC = 4      // allocation failure inside the engine
} eigen_status;

EIGEN_API eigen_status eigen_add(size_t a_rows, size_t a_cols, const double* a,
                                 size_t b_rows, size_t b_cols, const double* b,
                                 double* out);

EIGEN_API eigen_status eigen_sub(size_t a_rows, size_t a_cols, const double* a,
                                 size_t b_rows, size_t b_cols, const double* b,
                                 double* out);

EIGEN_API eigen_status eigen_mul(size_t a_rows, size_t a_cols, const double* a,
                                 size_t b_rows, size_t b_cols, const double* b,
                                 double* out);

EIGEN_API eigen_status eigen_scale(size_t rows, size_t cols, const double* a,
                                   double scalar, double* out);

EIGEN_API eigen_status eigen_transpose(size_t rows, size_t cols, const double* a,
                                       double* out);

// det/inverse require a square matrix.
EIGEN_API eigen_status eigen_det(size_t rows, size_t cols, const double* a,
                                 double* out);

EIGEN_API eigen_status eigen_inverse(size_t rows, size_t cols, const double* a,
                                     double* out);

EIGEN_API const char* eigen_status_str(eigen_status status);

#ifdef __cplusplus
}
#endif

#endif  // EIGEN_MATCALC_H
