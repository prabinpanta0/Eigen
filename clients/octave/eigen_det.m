function d = eigen_det (m)
  % Determinant by forward Gaussian elimination with partial
  % pivoting (not det()): scale-aware singularity check.
  validate_mat (m);
  if (rows (m) != columns (m))
    error ("Eigen:NonSquare", "matrix must be square");
  endif
  w = m;
  n = rows (w);
  eps = pivot_eps (m);
  d = 1;
  for k = 1:n
    colvals = abs (w(k:n, k));
    [big, off] = max (colvals);
    if (big <= eps)
      d = 0;
      return;
    endif
    pr = k + off - 1;
    if (pr != k)
      tmp = w(k, :); w(k, :) = w(pr, :); w(pr, :) = tmp;
      d = -d;
    endif
    piv = w(k, k);
    d = d * piv;
    if (k < n)
      for i = (k+1):n
        f = w(i, k) / piv;
        if (f != 0)
          w(i, k:n) = w(i, k:n) - f * w(k, k:n);
        endif
      endfor
    endif
  endfor
endfunction
