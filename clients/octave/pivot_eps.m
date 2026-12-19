function eps = pivot_eps (m)
  % Scale-aware pivot tolerance: 1e-12 * max|entry| (0 if all-zero).
  eps = 1e-12 * max (abs (m(:)));
endfunction
