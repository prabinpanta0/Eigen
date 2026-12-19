% main.pl -- Eigen Prolog CLI.
%
% SWI-Prolog's argv is parsed as terms (a literal like 1,2;3,4 is
% mangled by the reader), so this CLI reads one operation line from
% stdin instead:
%   echo 'det 1,2;3,4' | swipl -q -s eigen.pl -s main.pl
%   echo 'mul 1,2;3,4 5,6;7,8' | swipl -q -s eigen.pl -s main.pl
%   echo 'scale 2.5 1,-2;0,4' | swipl -q -s eigen.pl -s main.pl
% (The flake wrapper pipes its argv through the same stdin line.)
%
% Success prints the formatted result and exits 0. Eigen errors
% print "error: <kind>" to stderr and exit 1; usage errors exit 2.
:- use_module(eigen).
:- initialization(main, main).

main :-
    read_line_to_string(user_input, Line),
    (   Line == end_of_file
    ->  usage
    ;   split_string(Line, " \t", "", Parts0),
        exclude(is_empty_string, Parts0, Parts),
        (   Parts = []
        ->  usage
        ;   catch(run_op(Parts), error(eigen_error(Kind), _),
                (   format(user_error, 'false.~n', []), _ = Kind,
                    halt(1)
                ))
        )
    ).

usage :-
    format(user_error, 'usage: eigen <add|sub|mul|transpose|det|inverse> <a> [b]~n', []),
    format(user_error, '       eigen scale <scalar> <a>~n', []),
    halt(2).

is_empty_string(S) :- S == "".

run_op([Op, Astr, Bstr]) :-
    member(Op, ["add", "sub", "mul"]),
    !,
    parse_literal(Astr, A),
    parse_literal(Bstr, B),
    (   Op == "add" -> mat_add(A, B, R)
    ;   Op == "sub" -> mat_sub(A, B, R)
    ;   mat_mul(A, B, R)
    ),
    eigen:format_matrix(R, Out),
    format('~w~n', [Out]),
    halt(0).
run_op(["scale", Sstr, Astr]) :-
    !,
    catch(number_string(S, Sstr), _, throw(error(eigen_error(bad_arg), _))),
    parse_literal(Astr, A),
    mat_scale(A, S, R),
    eigen:format_matrix(R, Out),
    format('~w~n', [Out]),
    halt(0).
run_op(["det", Astr]) :-
    !,
    parse_literal(Astr, A),
    mat_det(A, D),
    eigen:format_number(D, Out),
    format('~w~n', [Out]),
    halt(0).
run_op(["transpose", Astr]) :-
    !,
    parse_literal(Astr, A),
    mat_transpose(A, R),
    eigen:format_matrix(R, Out),
    format('~w~n', [Out]),
    halt(0).
run_op(["inverse", Astr]) :-
    !,
    parse_literal(Astr, A),
    mat_inverse(A, R),
    eigen:format_matrix(R, Out),
    format('~w~n', [Out]),
    halt(0).
run_op(_) :-
    format(user_error, 'error: unknown op or wrong arguments~n', []),
    halt(2).
