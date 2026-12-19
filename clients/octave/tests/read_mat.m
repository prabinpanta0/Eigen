function [m, pos2] = read_mat (toks, pos)
  r = str2double (toks{pos}); pos = pos + 1;
  c = str2double (toks{pos}); pos = pos + 1;
  vals = zeros (1, r * c);
  for i = 1:(r * c)
    vals(i) = str2double (toks{pos});
    pos = pos + 1;
  endfor
  m = reshape (vals, c, r).';
  pos2 = pos;
endfunction
