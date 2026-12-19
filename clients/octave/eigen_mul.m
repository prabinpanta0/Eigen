function r = eigen_mul (a, b)
  validate_mat (a);
  validate_mat (b);
  if (columns (a) != rows (b))
    error ("Eigen:DimMismatch", "dimension mismatch");
  endif
  r = a * b;
  if (any (! isfinite (r(:))))
    error ("Eigen:BadArg", "invalid argument");
  endif
endfunction
