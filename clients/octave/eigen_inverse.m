function r = eigen_inverse (m)
  % Inverse by Gauss-Jordan elimination with partial pivoting
  % (not inv()): scale-aware singularity check.
  validate_mat (m);
  if (rows (m) != columns (m))
    error ("Eigen:NonSquare", "matrix must be square");
  endif
  n = rows (m);
  eps = pivot_eps (m);
  aug = [m eye(n)];
  for k = 1:n
    colvals = abs (aug(k:n, k));
    [big, off] = max (colvals);
    if (big <= eps)
      error ("Eigen:Singular", "singular matrix");
    endif
    pr = k + off - 1;
    if (pr != k)
      tmp = aug(k, :); aug(k, :) = aug(pr, :); aug(pr, :) = tmp;
    endif
    aug(k, :) = aug(k, :) / aug(k, k);
    nrow = aug(k, :);
    for i = 1:n
      if (i != k)
        f = aug(i, k);
        if (f != 0)
          aug(i, :) = aug(i, :) - f * nrow;
        endif
      endif
    endfor
  endfor
  r = aug(:, (n+1):(2*n));
  if (any (! isfinite (r(:))))
    error ("Eigen:BadArg", "invalid argument");
  endif
endfunction
