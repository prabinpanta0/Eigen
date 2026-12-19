% main.m -- Eigen Octave CLI.
%   octave --no-gui --quiet main.m <op> <a> [b]
%   octave --no-gui --quiet main.m scale <scalar> <a>
% Matrices use the literal format "1,2;3,4" (rows ';', entries ',').
% Errors print "error: <message>" to stderr and exit 1; usage exit 2.
addpath (fileparts (mfilename ("fullpath")));

args = argv ();
if (numel (args) < 2)
  fprintf (2, "usage: eigen <add|sub|mul|transpose|det|inverse> <a> [b]\n");
  fprintf (2, "       eigen scale <scalar> <a>\n");
  fprintf (2, "matrices look like \"1,2;3,4\"\n");
  exit (2);
endif

op = args{1};
try
  switch (op)
    case "scale"
      if (numel (args) != 3)
        fprintf (2, "usage: eigen scale <scalar> <a>\n");
        exit (2);
      endif
      s = str2double (args{2});
      if (! isfinite (s))
        fprintf (2, "error: bad scalar '%s'\n", args{2});
        exit (2);
      endif
      printf ("%s\n", format_matrix (eigen_scale (parse_literal (args{3}), s)));
    case "det"
      if (numel (args) != 2)
        fprintf (2, "usage: eigen det <a>\n");
        exit (2);
      endif
      d = eigen_det (parse_literal (args{2}));
      printf ("%s\n", format_matrix (d));
    case "transpose"
      if (numel (args) != 2)
        fprintf (2, "usage: eigen transpose <a>\n");
        exit (2);
      endif
      printf ("%s\n", format_matrix (eigen_transpose (parse_literal (args{2}))));
    case "inverse"
      if (numel (args) != 2)
        fprintf (2, "usage: eigen inverse <a>\n");
        exit (2);
      endif
      printf ("%s\n", format_matrix (eigen_inverse (parse_literal (args{2}))));
    case {"add", "sub", "mul"}
      if (numel (args) != 3)
        fprintf (2, "usage: eigen %s <a> <b>\n", op);
        exit (2);
      endif
      a = parse_literal (args{2});
      b = parse_literal (args{3});
      switch (op)
        case "add"; r = eigen_add (a, b);
        case "sub"; r = eigen_sub (a, b);
        case "mul"; r = eigen_mul (a, b);
      endswitch
      printf ("%s\n", format_matrix (r));
    otherwise
      fprintf (2, "error: unknown op '%s'\n", op);
      fprintf (2, "usage: eigen <add|sub|mul|transpose|det|inverse> <a> [b]\n");
      exit (2);
  endswitch
catch e
  fprintf (2, "error: %s\n", e.message);
  exit (1);
end_try_catch
