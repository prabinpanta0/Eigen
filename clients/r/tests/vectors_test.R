# vectors_test.R -- runs the shared vectors in tests/vectors.txt
# in-process under base R. Usage:
#   Rscript clients/r/tests/vectors_test.R [path/to/vectors.txt]
# (default: tests/vectors.txt relative to the working directory)
# Prints ok/FAIL per case + SUMMARY; exits 1 on any failure.
# Error cases pass only when the operation raises an error.

args_all <- commandArgs(trailingOnly = FALSE)
file_arg <- grep("^--file=", args_all, value = TRUE)
script_dir <- if (length(file_arg) > 0) dirname(sub("^--file=", "", file_arg[1])) else "."
source(file.path(script_dir, "..", "eigen.R"))

args <- commandArgs(trailingOnly = TRUE)
path <- if (length(args) >= 1) args[1] else "tests/vectors.txt"

lines <- readLines(path, warn = FALSE)
kept <- lines[!grepl("^\\s*#", lines) & trimws(lines) != ""]
toks <- unlist(strsplit(paste(kept, collapse = " "), "\\s+"))
toks <- toks[nzchar(toks)]

e <- new.env(parent = emptyenv())
e$pos <- 1
peek_tok <- function() toks[e$pos]
next_tok <- function() { t <- toks[e$pos]; e$pos <- e$pos + 1; t }

read_mat <- function() {
  r <- as.integer(next_tok())
  c <- as.integer(next_tok())
  vals <- numeric(r * c)
  for (i in seq_len(r * c)) vals[i] <- as.numeric(next_tok())
  matrix(vals, nrow = r, ncol = c, byrow = TRUE)
}

matrices_close <- function(a, b, tol) {
  if (!is.matrix(a) || !identical(dim(a), dim(b))) return(FALSE)
  md <- max(abs(a - b))
  isTRUE(is.finite(md) && md <= tol)
}

run_op <- function(op, a, b, scalar) {
  switch(op,
    add = mat_add(a, b),
    sub = mat_sub(a, b),
    mul = mat_mul(a, b),
    scale = mat_scale(a, scalar),
    transpose = mat_transpose(a),
    det = matrix(mat_det(a), 1, 1),
    inverse = mat_inverse(a),
    eigen_error("invalid argument"))
}

total <- 0
fails <- 0
while (e$pos <= length(toks)) {
  kw <- next_tok()
  stopifnot(kw == "case")
  name <- next_tok()
  op <- next_tok()
  status <- next_tok()
  tol <- 1e-9
  scalar <- 0
  while (e$pos <= length(toks) && grepl("=", peek_tok(), fixed = TRUE)) {
    opt <- next_tok()
    kv <- strsplit(opt, "=", fixed = TRUE)[[1]]
    if (kv[1] == "tol") tol <- as.numeric(kv[2])
    if (kv[1] == "scalar") scalar <- as.numeric(kv[2])
  }
  stopifnot(next_tok() == "a")
  a <- read_mat()
  b <- NULL
  if (op %in% c("add", "sub", "mul")) {
    stopifnot(next_tok() == "b")
    b <- read_mat()
  }
  expect <- NULL
  if (status == "ok") {
    stopifnot(next_tok() == "expect")
    expect <- read_mat()
  }
  stopifnot(next_tok() == "end")

  total <- total + 1
  result <- tryCatch(run_op(op, a, b, scalar), error = function(err) err)
  ok <- if (status == "error") {
    inherits(result, "error")
  } else {
    !inherits(result, "error") && matrices_close(result, expect, tol)
  }
  if (ok) {
    cat(sprintf("ok %s\n", name))
  } else {
    cat(sprintf("FAIL %s\n", name))
    fails <- fails + 1
  }
}

cat(sprintf("SUMMARY total=%d pass=%d fail=%d\n", total, total - fails, fails))
quit(save = "no", status = if (fails > 0) 1 else 0)
