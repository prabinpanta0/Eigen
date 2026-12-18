%% Shared-vectors test runner.
%%
%%   erl -noshell -pa <ebin> -s vectors_test main -- [vectors.txt]
%%
%% Default vectors path is "../../tests/vectors.txt" (relative to
%% clients/erlang, the usual working directory for this client).
%% Token stream format (lines starting with '#' are comments):
%%   case <name> <op> <ok|error> [tol=<float>] [scalar=<float>]
%%   a <rows> <cols> <rows*cols numbers>
%%   b <rows> <cols> <...>          (add/sub/mul only)
%%   expect <rows> <cols> <...>     (ok only; det expects 1x1)
%%   end
%% Prints one "ok <name>" / "FAIL <name>: ..." line per case plus a
%% summary, and halts with 0 (all passed) or 1.

-module(vectors_test).
-export([main/0]).

-define(DEFAULT_PATH, "../../tests/vectors.txt").
-define(DEFAULT_TOL, 1.0e-9).

main() ->
    Path = case init:get_plain_arguments() of
               [Arg | _] -> Arg;
               [] -> ?DEFAULT_PATH
           end,
    case file:read_file(Path) of
        {ok, Binary} ->
            run_all(Path, binary_to_list(Binary));
        {error, Reason} ->
            io:format("FAIL ~s: cannot read vectors file: ~p~n",
                      [Path, Reason]),
            io:format("0/0 cases passed~n", []),
            halt_flush(1)
    end.

run_all(_Path, Content) ->
    Tokens = tokenize(Content),
    case parse_cases(Tokens) of
        {ok, Cases} ->
            Results = [run_case(Case) || Case <- Cases],
            Passed = length([ok || ok <- Results]),
            Total = length(Cases),
            io:format("~B/~B cases passed~n", [Passed, Total]),
            case Total > 0 andalso Passed =:= Total of
                true -> halt_flush(0);
                false -> halt_flush(1)
            end;
        {error, Reason} ->
            io:format("FAIL vectors: parse error: ~p~n", [Reason]),
            io:format("0/0 cases passed~n", []),
            halt_flush(1)
    end.

%% ---------------------------------------------------------------------------
%% Tokeniser: skip '#' comment lines, split the rest on whitespace.
%% ---------------------------------------------------------------------------

tokenize(Content) ->
    Lines = string:split(Content, "\n", all),
    Kept = [Line || Line <- Lines,
                    not is_comment(Line)],
    lists:flatmap(fun(Line) -> string:lexemes(Line, " \t\r") end, Kept).

is_comment(Line) ->
    case string:trim(Line, leading) of
        [$# | _] -> true;
        _ -> false
    end.

%% ---------------------------------------------------------------------------
%% Token-stream parser
%% ---------------------------------------------------------------------------

parse_cases(Tokens) ->
    parse_cases(Tokens, []).

parse_cases([], Acc) ->
    {ok, lists:reverse(Acc)};
parse_cases(Tokens, Acc) ->
    case parse_case(Tokens) of
        {ok, Case, Rest} -> parse_cases(Rest, [Case | Acc]);
        {error, _} = Err -> Err
    end.

parse_case(["case", Name, Op, Status | Rest0]) ->
    case parse_options(Rest0, ?DEFAULT_TOL, undefined) of
        {ok, Tol, Scalar, Rest1} ->
            case parse_block(Rest1, "a") of
                {ok, A, Rest2} ->
                    case parse_optional_b(Op, Rest2) of
                        {ok, B, Rest3} ->
                            case parse_optional_expect(Status, Rest3) of
                                {ok, Expect, Rest4} ->
                                    case Rest4 of
                                        ["end" | Rest5] ->
                                            {ok, #{name => Name, op => Op,
                                                   status => Status, tol => Tol,
                                                   scalar => Scalar, a => A,
                                                   b => B, expect => Expect},
                                             Rest5};
                                        _ ->
                                            {error, {expected_end, Name}}
                                    end;
                                {error, _} = Err -> Err
                            end;
                        {error, _} = Err -> Err
                    end;
                {error, _} = Err -> Err
            end;
        {error, _} = Err ->
            Err
    end;
parse_case(Other) ->
    {error, {expected_case, Other}}.

parse_options([Token | Rest], Tol, Scalar) ->
    case string:prefix(Token, "tol=") of
        nomatch ->
            case string:prefix(Token, "scalar=") of
                nomatch ->
                    {ok, Tol, Scalar, [Token | Rest]};
                Value ->
                    case parse_number(Value) of
                        {ok, F} -> parse_options(Rest, Tol, F);
                        {error, _} = Err -> Err
                    end
            end;
        Value ->
            case parse_number(Value) of
                {ok, F} -> parse_options(Rest, F, Scalar);
                {error, _} = Err -> Err
            end
    end;
parse_options([], _Tol, _Scalar) ->
    {error, unexpected_end_in_case_header}.

parse_optional_b(Op, Tokens) ->
    case Op of
        "add" -> parse_block(Tokens, "b");
        "sub" -> parse_block(Tokens, "b");
        "mul" -> parse_block(Tokens, "b");
        _ -> {ok, undefined, Tokens}
    end.

parse_optional_expect("ok", Tokens) ->
    parse_block(Tokens, "expect");
parse_optional_expect(_Status, Tokens) ->
    {ok, undefined, Tokens}.

parse_block([Tag, RowsStr, ColsStr | Rest], Tag) ->
    case {parse_int(RowsStr), parse_int(ColsStr)} of
        {{ok, Rows}, {ok, Cols}} when Rows > 0, Cols > 0 ->
            N = Rows * Cols,
            case take_numbers(Rest, N, []) of
                {ok, Values, Rest1} ->
                    {ok, chunk_rows(Values, Cols), Rest1};
                {error, _} = Err -> Err
            end;
        _ ->
            {error, {bad_dimensions, Tag, RowsStr, ColsStr}}
    end;
parse_block(Tokens, Tag) ->
    {error, {expected_block, Tag, Tokens}}.

take_numbers(Tokens, 0, Acc) ->
    {ok, lists:reverse(Acc), Tokens};
take_numbers([Token | Rest], N, Acc) when N > 0 ->
    case parse_number(Token) of
        {ok, Value} -> take_numbers(Rest, N - 1, [Value | Acc]);
        {error, _} = Err -> Err
    end;
take_numbers([], _N, _Acc) ->
    {error, unexpected_end_of_numbers}.

chunk_rows([], _Cols) ->
    [];
chunk_rows(Values, Cols) ->
    {Row, Rest} = lists:split(Cols, Values),
    [Row | chunk_rows(Rest, Cols)].

%% ---------------------------------------------------------------------------
%% Case execution
%% ---------------------------------------------------------------------------

run_case(Case) ->
    Name = maps:get(name, Case),
    try execute(Case) of
        {pass, Detail} ->
            io:format("ok ~s~n", [Name]),
            _ = Detail,
            ok;
        {fail, Detail} ->
            io:format("FAIL ~s: ~s~n", [Name, Detail]),
            fail
    catch
        Class:Reason:Stack ->
            io:format("FAIL ~s: exception ~p:~p ~p~n",
                      [Name, Class, Reason, hd(Stack)]),
            fail
    end.

execute(Case) ->
    Op = maps:get(op, Case),
    Status = maps:get(status, Case),
    A = maps:get(a, Case),
    B = maps:get(b, Case),
    Result = compute(Op, A, B, maps:get(scalar, Case)),
    case Status of
        "error" ->
            case Result of
                {error, {unknown_op, Op}} ->
                    {fail, lists:flatten(io_lib:format(
                               "unknown op ~p in error vector", [Op]))};
                {error, _Reason} -> {pass, ""};
                {ok, Value} ->
                    {fail, lists:flatten(io_lib:format(
                               "expected error, got ~p", [Value]))}
            end;
        "ok" ->
            case Result of
                {error, Reason} ->
                    {fail, lists:flatten(io_lib:format(
                               "unexpected error ~p", [Reason]))};
                {ok, Got} ->
                    check_close(name_of(Case), Got,
                                maps:get(expect, Case),
                                maps:get(tol, Case))
            end;
        _ ->
            {fail, "unknown status " ++ Status}
    end.

name_of(Case) -> maps:get(name, Case).

compute("add", A, B, _Scalar) -> eigen:add(A, B);
compute("sub", A, B, _Scalar) -> eigen:sub(A, B);
compute("mul", A, B, _Scalar) -> eigen:mul(A, B);
compute("scale", A, _B, Scalar) ->
    case Scalar of
        undefined -> {error, invalid_scalar};
        _ -> eigen:scale(A, Scalar)
    end;
compute("transpose", A, _B, _Scalar) -> eigen:transpose(A);
compute("det", A, _B, _Scalar) ->
    case eigen:det(A) of
        {ok, Value} -> {ok, [[Value]]};
        {error, _} = Err -> Err
    end;
compute("inverse", A, _B, _Scalar) -> eigen:inverse(A);
compute(Op, _A, _B, _Scalar) -> {error, {unknown_op, Op}}.

check_close(_Name, Got, Expect, Tol) ->
    case {shape_of(Got), shape_of(Expect), rows_uniform(Got), rows_uniform(Expect)} of
        {{R, C}, {R, C}, true, true} ->
            case max_diff(Got, Expect) of
                Diff when Diff =< Tol ->
                    {pass, ""};
                Diff ->
                    {fail, lists:flatten(io_lib:format(
                               "max diff ~p exceeds tol ~p: got ~s expect ~s",
                               [Diff, Tol, safe_format(Got),
                                safe_format(Expect)]))}
            end;
        {GS, ES, _, _} ->
            {fail, lists:flatten(io_lib:format(
                       "shape mismatch: got ~p expect ~p", [GS, ES]))}
    end.

safe_format(Matrix) ->
    case eigen:format(Matrix) of
        Str when is_list(Str) -> Str;
        Other -> lists:flatten(io_lib:format("~p", [Other]))
    end.

shape_of(Matrix) ->
    {length(Matrix), length(hd(Matrix))}.

%% True iff every row has the same length as the first row, so a
%% ragged result cannot slip through the first-row shape check.
rows_uniform([]) ->
    true;
rows_uniform([Row | Rest]) ->
    Width = length(Row),
    lists:all(fun(R) -> length(R) =:= Width end, Rest) andalso
        lists:all(fun(R) -> lists:all(fun erlang:is_number/1, R) end, [Row | Rest]).

max_diff(Got, Expect) ->
    Diffs = [abs(G - E) || {RowG, RowE} <- lists:zip(Got, Expect),
                           {G, E} <- lists:zip(RowG, RowE)],
    case Diffs of
        [] -> 0.0;
        _ -> lists:max(Diffs)
    end.

%% ---------------------------------------------------------------------------
%% Number helpers (independent of eigen:parse_literal on purpose)
%% ---------------------------------------------------------------------------

parse_number(Token) ->
    case string:to_float(Token) of
        {Value, []} ->
            {ok, Value};
        {error, _} ->
            case normalize_exponent(Token) of
                Token ->
                    parse_integer_number(Token);
                Normalized ->
                    case string:to_float(Normalized) of
                        {Value2, []} -> {ok, Value2};
                        _ -> parse_integer_number(Token)
                    end
            end;
        {Value, Rest} ->
            case string:trim(Rest) of
                [] -> {ok, Value};
                _ -> {error, {bad_number, Token}}
            end
    end.

parse_integer_number(Token) ->
    case string:to_integer(Token) of
        {Int, []} ->
            try {ok, float(Int)}
            catch error:badarg -> {error, {bad_number, Token}}
            end;
        {error, _} -> {error, {bad_number, Token}};
        {Int, Rest} ->
            case string:trim(Rest) of
                [] ->
                    try {ok, float(Int)}
                    catch error:badarg -> {error, {bad_number, Token}}
                    end;
                _ -> {error, {bad_number, Token}}
            end
    end.

%% Insert ".0" before e/E when there is an exponent but no decimal
%% point, so string:to_float/1 accepts forms like "1e3".
normalize_exponent(Token) ->
    case {string:find(Token, "."), string:find(Token, "e"), string:find(Token, "E")} of
        {nomatch, Suffix, _} when Suffix =/= nomatch ->
            insert_decimal(Token, Suffix);
        {nomatch, nomatch, Suffix} when Suffix =/= nomatch ->
            insert_decimal(Token, Suffix);
        _ ->
            Token
    end.

insert_decimal(Token, Suffix) ->
    PrefixLen = length(Token) - length(Suffix),
    {Prefix, _} = lists:split(PrefixLen, Token),
    Prefix ++ ".0" ++ Suffix.

parse_int(Token) ->
    case string:to_integer(Token) of
        {Int, []} -> {ok, Int};
        {error, _} -> {error, {bad_int, Token}};
        {Int, Rest} ->
            case string:trim(Rest) of
                [] -> {ok, Int};
                _ -> {error, {bad_int, Token}}
            end
    end.

halt_flush(Code) ->
    try erlang:halt(Code, [{flush, true}])
    catch
        _:_ -> erlang:halt(Code)
    end.
