%% CLI entry point: erl -noshell -pa <ebin> -s eigen_cli main -- <args>
%%
%%   eigen <op> <a> [b]
%%   eigen scale <scalar> <a>
%%
%% ops: add sub mul transpose det inverse
%% Matrix literals: rows by ';', entries by ',' (e.g. "1,2;3,4").
%% Prints the literal result on stdout. Errors go to stderr as
%% "error: ..." with exit code 1; usage errors exit with code 2.

-module(eigen_cli).
-export([main/0]).

main() ->
    Args = init:get_plain_arguments(),
    run(Args).

run(["add", AStr, BStr]) ->
    {A, B} = {matrix_or_fail(AStr), matrix_or_fail(BStr)},
    print_result(eigen:add(A, B));
run(["sub", AStr, BStr]) ->
    {A, B} = {matrix_or_fail(AStr), matrix_or_fail(BStr)},
    print_result(eigen:sub(A, B));
run(["mul", AStr, BStr]) ->
    {A, B} = {matrix_or_fail(AStr), matrix_or_fail(BStr)},
    print_result(eigen:mul(A, B));
run(["scale", ScalarStr, AStr]) ->
    Scalar = scalar_or_fail(ScalarStr),
    A = matrix_or_fail(AStr),
    print_result(eigen:scale(A, Scalar));
run(["transpose", AStr]) ->
    print_result(eigen:transpose(matrix_or_fail(AStr)));
run(["inverse", AStr]) ->
    print_result(eigen:inverse(matrix_or_fail(AStr)));
run(["det", AStr]) ->
    case eigen:det(matrix_or_fail(AStr)) of
        {ok, Value} ->
            io:format("~s~n", [eigen:format_number(Value)]),
            halt_flush(0);
        {error, Reason} ->
            fail(Reason)
    end;
run(_) ->
    usage_fail().

print_result({ok, Matrix}) ->
    io:format("~s~n", [eigen:format(Matrix)]),
    halt_flush(0);
print_result({error, Reason}) ->
    fail(Reason).

matrix_or_fail(Str) ->
    case eigen:parse_literal(Str) of
        {ok, Matrix} -> Matrix;
        {error, Reason} -> fail(Reason)
    end.

scalar_or_fail(Str) ->
    case eigen:parse_literal(Str) of
        {ok, [[Value]]} -> Value;
        _ -> fail(invalid_scalar)
    end.

fail(Reason) ->
    io:format(standard_error, "error: ~s~n", [eigen:format_error(Reason)]),
    halt_flush(1).

usage_fail() ->
    io:format(standard_error,
              "usage: eigen <op> <a> [b]~n"
              "  eigen add|sub|mul <a> <b>~n"
              "  eigen scale <scalar> <a>~n"
              "  eigen transpose|det|inverse <a>~n"
              "  matrix literal: rows separated by ';', entries by ',' "
              "(e.g. \"1,2;3,4\")~n", []),
    halt_flush(2).

halt_flush(Code) ->
    try erlang:halt(Code, [{flush, true}])
    catch
        _:_ -> erlang:halt(Code)
    end.
