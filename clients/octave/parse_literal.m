function m = parse_literal (s)
  % Parse "1,2;3,4" (rows ';', entries ',') into a matrix.
  s = strtrim (s);
  if (isempty (s))
    error ("Eigen:BadArg", "invalid argument");
  endif
  row_strs = strsplit (s, ";", "CollapseDelimiters", false);
  nrows = numel (row_strs);
  rows = {};
  ncols = -1;
  for i = 1:nrows
    cells = strsplit (row_strs{i}, ",", "CollapseDelimiters", false);
    if (ncols == -1)
      ncols = numel (cells);
    elseif (numel (cells) != ncols)
      error ("Eigen:DimMismatch", "dimension mismatch");
    endif
    row = str2double (strtrim (cells));
    if (any (! isfinite (row)) || any (cellfun ("isempty", strtrim (cells))))
      error ("Eigen:BadArg", "invalid argument");
    endif
    rows{i} = row;
  endfor
  if (ncols == 0)
    error ("Eigen:BadArg", "invalid argument");
  endif
  m = vertcat (rows{:});
endfunction
