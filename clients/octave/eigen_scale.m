function r = eigen_scale (a, s)
  if (numel (s) != 1 || ! isfinite (s))
    error ("Eigen:BadArg", "invalid argument");
  endif
  validate_mat (a);
  r = a * s;
  if (any (! isfinite (r(:))))
    error ("Eigen:BadArg", "invalid argument");
  endif
endfunction
