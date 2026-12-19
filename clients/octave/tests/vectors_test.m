% vectors_test.m -- runs the shared vectors in tests/vectors.txt
% in-process. Usage:
%   octave --no-gui --quiet tests/vectors_test.m [path/to/vectors.txt]
% Prints ok/FAIL per case + SUMMARY; exits 1 on any failure.
% Error cases pass only when the operation raises an Eigen error.

addpath (fileparts (fileparts (mfilename ("fullpath"))));
addpath (fileparts (mfilename ("fullpath")));

args = argv ();
if (numel (args) >= 1)
  path = args{1};
else
  path = "tests/vectors.txt";
endif

text = fileread (path);
lines = strsplit (text, "\n", "CollapseDelimiters", false);
kept = {};
for i = 1:numel (lines)
  ln = lines{i};
  if (isempty (strtrim (ln)) || strncmp (strtrim (ln), "#", 1))
    continue;
  endif
  kept{end + 1} = ln;
endfor
joined = strjoin (kept, " ");
joined = regexprep (joined, "[\t\r]", " ");
toks = strsplit (joined, " ");
toks = toks(! cellfun ("isempty", toks));

pos = 1;
total = 0;
fails = 0;
while (pos <= numel (toks))
  kw = toks{pos}; pos = pos + 1;
  name = toks{pos}; pos = pos + 1;
  op = toks{pos}; pos = pos + 1;
  status = toks{pos}; pos = pos + 1;
  tol = 1e-9;
  scalar = 0;
  while (pos <= numel (toks) && ! isempty (strfind (toks{pos}, "=")))
    opt = toks{pos}; pos = pos + 1;
    kv = strsplit (opt, "=");
    if (strcmp (kv{1}, "tol"))
      tol = str2double (kv{2});
    elseif (strcmp (kv{1}, "scalar"))
      scalar = str2double (kv{2});
    endif
  endwhile
  % operand a
  pos = pos + 1;  % "a"
  [a, pos] = read_mat (toks, pos);
  b = [];
  if (ismember (op, {"add", "sub", "mul"}))
    pos = pos + 1;  % "b"
    [b, pos] = read_mat (toks, pos);
  endif
  expect = [];
  if (strcmp (status, "ok"))
    pos = pos + 1;  % "expect"
    [expect, pos] = read_mat (toks, pos);
  endif
  pos = pos + 1;  % "end"

  total = total + 1;
  result = [];
  is_err = false;
  try
    switch (op)
      case "add"; result = eigen_add (a, b);
      case "sub"; result = eigen_sub (a, b);
      case "mul"; result = eigen_mul (a, b);
      case "scale"; result = eigen_scale (a, scalar);
      case "transpose"; result = eigen_transpose (a);
      case "det"; result = eigen_det (a);
      case "inverse"; result = eigen_inverse (a);
      otherwise; error ("Eigen:BadArg", "invalid argument");
    endswitch
  catch e
    is_err = true;
    if (! strncmp (e.identifier, "Eigen:", 6))
      rethrow (e);
    endif
  end_try_catch

  ok = false;
  if (strcmp (status, "error"))
    ok = is_err;
  elseif (! is_err)
    if (isequal (size (result), size (expect)))
      md = max (abs (result(:) - expect(:)));
      ok = isfinite (md) && md <= tol;
    endif
  endif

  if (ok)
    printf ("ok %s\n", name);
  else
    printf ("FAIL %s\n", name);
    fails = fails + 1;
  endif
endwhile

printf ("SUMMARY total=%d pass=%d fail=%d\n", total, total - fails, fails);
if (fails > 0)
  exit (1);
endif
