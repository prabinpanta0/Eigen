function validate_mat (m)
  % Throw Eigen:BadArg unless m is a non-empty finite real matrix.
  if (! ismatrix (m) || isempty (m) || any (! isfinite (m(:))))
    error ("Eigen:BadArg", "invalid argument");
  endif
endfunction
