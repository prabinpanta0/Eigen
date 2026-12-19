function r = eigen_sub (a, b)
  validate_mat (a);
  validate_mat (b);
  if (! isequal (size (a), size (b)))
    error ("Eigen:DimMismatch", "dimension mismatch");
  endif
  r = a - b;
  if (any (! isfinite (r(:))))
    error ("Eigen:BadArg", "invalid argument");
  endif
endfunction
