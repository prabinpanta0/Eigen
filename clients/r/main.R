# main.R -- Eigen R CLI.
#   Rscript main.R <op> <a> [b]        op in add/sub/mul/transpose/det/inverse
#   Rscript main.R scale <scalar> <a>
# Matrices use the literal format "1,2;3,4" (rows ';', entries ',').
# Errors print "error: <message>" to stderr and exit 1; usage exit 2.

source_dir <- local({
  args_all <- commandArgs(trailingOnly = FALSE)
  file_arg <- grep("^--file=", args_all, value = TRUE)
  if (length(file_arg) > 0) dirname(sub("^--file=", "", file_arg[1])) else "."
})
source(file.path(source_dir, "eigen.R"))

args <- commandArgs(trailingOnly = TRUE)

usage <- function() {
  cat("usage: eigen <add|sub|mul|transpose|det|inverse> <a> [b]\n", file = stderr())
  cat("       eigen scale <scalar> <a>\n", file = stderr())
  cat("matrices look like \"1,2;3,4\"\n", file = stderr())
  quit(save = "no", status = 2)
}

fail <- function(e) {
  cat(sprintf("error: %s\n", conditionMessage(e)), file = stderr())
  quit(save = "no", status = 1)
}

if (length(args) < 2) usage()

op <- args[1]
tryCatch({
  if (op == "scale") {
    if (length(args) != 3) usage()
    s <- suppressWarnings(as.numeric(args[2]))
    if (length(s) != 1 || is.na(s) || !is.finite(s)) {
      cat(sprintf("error: bad scalar '%s'\n", args[2]), file = stderr())
      quit(save = "no", status = 2)
    }
    cat(format_matrix(mat_scale(parse_literal(args[3]), s)), "\n", sep = "")
  } else if (op == "det") {
    if (length(args) != 2) usage()
    cat(format_number(mat_det(parse_literal(args[2]))), "\n", sep = "")
  } else if (op == "transpose" || op == "inverse") {
    if (length(args) != 2) usage()
    a <- parse_literal(args[2])
    r <- if (op == "transpose") mat_transpose(a) else mat_inverse(a)
    cat(format_matrix(r), "\n", sep = "")
  } else if (op %in% c("add", "sub", "mul")) {
    if (length(args) != 3) usage()
    a <- parse_literal(args[2])
    b <- parse_literal(args[3])
    r <- switch(op, add = mat_add(a, b), sub = mat_sub(a, b), mul = mat_mul(a, b))
    cat(format_matrix(r), "\n", sep = "")
  } else {
    cat(sprintf("error: unknown op '%s'\n", op), file = stderr())
    usage()
  }
}, error = fail)
