% vectors_test.pl -- runs the shared vectors in tests/vectors.txt
% in-process under SWI-Prolog. Usage:
%   swipl -q -s eigen.pl -s tests/vectors_test.pl
% The vectors path comes from $EIGEN_VECTORS or defaults to
% tests/vectors.txt (relative to the working directory).
% Prints ok/FAIL per case + SUMMARY; halt(1) on any failure.
% Expected-error cases pass only on eigen_error/1 exceptions from
% the library; any other exception crashes the runner loudly.
:- use_module('../eigen.pl').
:- initialization(main, main).

main :-
    vectors_path(Path),
    read_file_to_string(Path, Text, []),
    split_string(Text, "\n", "", Lines0),
    exclude(is_comment_or_empty, Lines0, Lines),
    atomic_list_concat(Lines, ' ', Joined),
    split_string(Joined, " \t\r", "", Parts0),
    exclude(==( ""), Parts0, Parts),
    !,
    run_cases(Parts, 0, 0, Total, Fails),
    Pass is Total - Fails,
    format('SUMMARY total=~w pass=~w fail=~w~n', [Total, Pass, Fails]),
    (   Fails > 0 -> halt(1) ; halt(0) ).

vectors_path(Path) :-
    getenv('EIGEN_VECTORS', Path),
    !.
vectors_path("tests/vectors.txt").

is_comment_or_empty(Line) :-
    sub_string(Line, 0, 1, _, "#"),
    !.
is_comment_or_empty(Line) :-
    split_string(Line, " \t\r", "", Parts),
    Parts == [""].

% Streaming case execution over the token list.
run_cases([], Total, Fails, Total, Fails) :- !.
run_cases(Toks0, Total0, Fails0, Total, Fails) :-
    parse_one(Toks0, Toks1, Case),
    Case = vec_case(Name, _, _, _, _, _, _, _),
    Total1 is Total0 + 1,
    (   execute(Case)
    ->  format('ok ~w~n', [Name]),
        Fails1 = Fails0
    ;   format('FAIL ~w~n', [Name]),
        Fails1 is Fails0 + 1
    ),
    run_cases(Toks1, Total1, Fails1, Total, Fails).

parse_one(["case", Name, Op, Status|T0], Rest, Case) :-
    parse_opts(T0, 1.0e-9, 0, T1, Tol, Scalar),
    expect_tok("a", T1, T2),
    read_mat(T2, T3, A),
    (   (Op == "add" ; Op == "sub" ; Op == "mul")
    ->  expect_tok("b", T3, T4),
        read_mat(T4, T5, B)
    ;   T5 = T3, B = []
    ),
    (   Status == "ok"
    ->  expect_tok("expect", T5, T6),
        read_mat(T6, T7, Exp)
    ;   T7 = T5, Exp = []
    ),
    expect_tok("end", T7, Rest),
    Case = vec_case(Name, Op, Status, Tol, Scalar, A, B, Exp).

parse_opts([Tok|Rest0], Tol0, Scalar0, Rest, Tol, Scalar) :-
    split_string(Tok, "=", "", Parts),
    Parts = [Key, Value],
    (   Key == "tol"
    ->  number_string(Tol, Value),
        parse_opts(Rest0, Tol, Scalar0, Rest, Tol, Scalar)
    ;   Key == "scalar"
    ->  number_string(Scalar, Value),
        parse_opts(Rest0, Tol0, Scalar, Rest, Tol, Scalar)
    ;   Rest = [Tok|Rest0], Tol = Tol0, Scalar = Scalar0
    ),
    !.
parse_opts(Toks, Tol, Scalar, Toks, Tol, Scalar).

expect_tok(Expected, [Tok|Rest0], Rest0) :-
    Tok == Expected,
    !.
expect_tok(Expected, [Tok|_], _) :-
    format(user_error, 'bad vectors: expected ~w, got ~w~n', [Expected, Tok]),
    halt(1).

read_mat([RowsS, ColsS|T0], Rest, Mat) :-
    number_string(Rows, RowsS),
    number_string(Cols, ColsS),
    Count is Rows * Cols,
    take_numbers(Count, T0, Rest, Flat),
    chunk(Cols, Flat, Mat).

take_numbers(0, T, T, []) :- !.
take_numbers(N, [Tok|T0], T, [V|Vs]) :-
    number_string(V, Tok),
    N1 is N - 1,
    take_numbers(N1, T0, T, Vs).

chunk(_, [], []).
chunk(N, L, [Row|Rows]) :-
    take(N, L, Row, Rest),
    chunk(N, Rest, Rows).

take(0, L, [], L) :- !.
take(N, [X|Xs], [X|Ys], Rest) :-
    N > 0,
    N1 is N - 1,
    take(N1, Xs, Ys, Rest).

% Execute one case; succeeds iff it passes.
execute(vec_case(_, Op, Status, Tol, Scalar, A, B, Exp)) :-
    catch(call_op(Op, A, B, Scalar, Result), error(eigen_error(_), _), Result = error),
    (   Status == "error"
    ->  Result == error
    ;   Result \== error,
        matrices_close(Result, Exp, Tol)
    ).

call_op(Op, A, B, _, Result) :- Op == "add", !, mat_add(A, B, Result).
call_op(Op, A, B, _, Result) :- Op == "sub", !, mat_sub(A, B, Result).
call_op(Op, A, B, _, Result) :- Op == "mul", !, mat_mul(A, B, Result).
call_op(Op, A, _, Scalar, Result) :- Op == "scale", !, mat_scale(A, Scalar, Result).
call_op(Op, A, _, _, Result) :- Op == "transpose", !, mat_transpose(A, Result).
call_op(Op, A, _, _, Result) :-
    Op == "det", !,
    mat_det(A, D),
    Result = [[D]].
call_op(Op, A, _, _, Result) :- Op == "inverse", !, mat_inverse(A, Result).
call_op(_, _, _, _, _) :- throw(error(eigen_error(bad_arg), _)).

matrices_close([], [], _) :- !.
matrices_close([R1|Rs1], [R2|Rs2], Tol) :-
    rows_close(R1, R2, Tol),
    matrices_close(Rs1, Rs2, Tol).

rows_close([], [], _) :- !.
rows_close([X|Xs], [Y|Ys], Tol) :-
    D is abs(X - Y),
    D =< Tol,
    rows_close(Xs, Ys, Tol).
