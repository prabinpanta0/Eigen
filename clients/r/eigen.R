# eigen.R -- R matrix library for the Eigen polyglot gathering.
#
# Matrices are native R matrices (column-major storage; literals are
# parsed row-by-row with byrow=TRUE). Operations stop() with a clear
# message on dimension mismatch / non-square / singular / bad input.
# det/inverse use our own pivoted elimination (not det()/solve()) so
# the singularity policy matches the cross-client contract exactly:
# a pivot at or below 1e-12 * max|entry| of the input is singular.
#
# Literal format: "1,2;3,4" (rows ';', entries ',').

eigen_error <- function(kind) {
  stop(kind, call. = FALSE)
}

validate <- function(m) {
  if (!is.matrix(m) || nrow(m) == 0 || ncol(m) == 0 || any(!is.finite(m))) {
    eigen_error("invalid argument")
  }
  invisible(m)
}

check_finite_result <- function(m) {
  if (any(!is.finite(m))) eigen_error("invalid argument")
  m
}

mat_add <- function(a, b) {
  validate(a); validate(b)
  if (nrow(a) != nrow(b) || ncol(a) != ncol(b)) eigen_error("dimension mismatch")
  check_finite_result(a + b)
}

mat_sub <- function(a, b) {
  validate(a); validate(b)
  if (nrow(a) != nrow(b) || ncol(a) != ncol(b)) eigen_error("dimension mismatch")
  check_finite_result(a - b)
}

mat_mul <- function(a, b) {
  validate(a); validate(b)
  if (ncol(a) != nrow(b)) eigen_error("dimension mismatch")
  check_finite_result(a %*% b)
}

mat_scale <- function(a, s) {
  if (length(s) != 1 || !is.finite(s)) eigen_error("invalid argument")
  validate(a)
  check_finite_result(a * s)
}

mat_transpose <- function(a) {
  validate(a)
  t(a)
}

pivot_eps <- function(m) 1e-12 * max(abs(m))

mat_det <- function(m) {
  validate(m)
  if (nrow(m) != ncol(m)) eigen_error("matrix must be square")
  w <- m
  n <- nrow(w)
  eps <- pivot_eps(m)
  detv <- 1
  for (k in seq_len(n)) {
    colvals <- abs(w[k:n, k])
    big <- max(colvals)
    if (big <= eps) return(0)
    piv_off <- which.max(colvals)
    pr <- k + piv_off - 1
    if (pr != k) {
      tmp <- w[k, ]; w[k, ] <- w[pr, ]; w[pr, ] <- tmp
      detv <- -detv
    }
    piv <- w[k, k]
    detv <- detv * piv
    if (k < n) {
      for (i in (k + 1):n) {
        f <- w[i, k] / piv
        if (f != 0) w[i, k:n] <- w[i, k:n] - f * w[k, k:n]
      }
    }
  }
  detv
}

mat_inverse <- function(m) {
  validate(m)
  if (nrow(m) != ncol(m)) eigen_error("matrix must be square")
  n <- nrow(m)
  eps <- pivot_eps(m)
  aug <- cbind(m, diag(n))
  for (k in seq_len(n)) {
    colvals <- abs(aug[k:n, k])
    big <- max(colvals)
    if (big <= eps) eigen_error("singular matrix")
    piv_off <- which.max(colvals)
    pr <- k + piv_off - 1
    if (pr != k) {
      tmp <- aug[k, ]; aug[k, ] <- aug[pr, ]; aug[pr, ] <- tmp
    }
    piv <- aug[k, k]
    aug[k, ] <- aug[k, ] / piv
    nrow_k <- aug[k, ]
    for (i in seq_len(n)) {
      if (i != k) {
        f <- aug[i, k]
        if (f != 0) aug[i, ] <- aug[i, ] - f * nrow_k
      }
    }
  }
  check_finite_result(aug[, (n + 1):(2 * n), drop = FALSE])
}

parse_literal <- function(s) {
  s <- trimws(s)
  if (!nzchar(s)) eigen_error("invalid argument")
  row_strs <- strsplit(s, ";", fixed = TRUE)[[1]]
  rows <- lapply(row_strs, function(rs) {
    cells <- strsplit(rs, ",", fixed = TRUE)[[1]]
    vals <- suppressWarnings(as.numeric(trimws(cells)))
    if (length(vals) == 0 || any(!is.finite(vals))) eigen_error("invalid argument")
    vals
  })
  widths <- lengths(rows)
  if (any(widths != widths[1])) eigen_error("dimension mismatch")
  matrix(unlist(rows), nrow = length(rows), ncol = widths[1], byrow = TRUE)
}

format_number <- function(v) {
  if (v == 0) {
    "0"
  } else if (v == round(v) && abs(v) < 1e15) {
    format(v, scientific = FALSE, trim = TRUE, nsmall = 0)
  } else {
    format(v, trim = TRUE)
  }
}

format_matrix <- function(m) {
  rows <- apply(m, 1, function(r) paste(vapply(r, format_number, character(1)), collapse = ","))
  paste(rows, collapse = ";")
}
