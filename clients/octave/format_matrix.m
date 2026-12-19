function s = format_matrix (m)
  % Format a matrix back to the shared literal format "1,2;3,4".
  row_strs = {};
  for i = 1:rows (m)
    cells = {};
    for j = 1:columns (m)
      cells{j} = fmt_num (m(i, j));
    endfor
    row_strs{i} = strjoin (cells, ",");
  endfor
  s = strjoin (row_strs, ";");
endfunction

function s = fmt_num (v)
  if (v == 0)
    s = "0";
  elseif (v == round (v) && abs (v) < 1e15)
    s = sprintf ("%d", round (v));
  else
    s = strtrim (num2str (v, 15));
  endif
endfunction
