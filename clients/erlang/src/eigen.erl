%% Eigen matrix calculator: pure-stdlib dense matrix library.
%%
%% Matrices are plain list-of-lists of floats, e.g. [[1.0, 2.0], [3.0, 4.0]].
%% Integer entries are accepted and normalised to floats.
%%
%% Every operation returns {ok, Result} | {error, Reason} where Reason is
%% one of: dimension_mismatch | non_square | singular | ragged_literal |
%% ragged_matrix | empty_literal | empty_matrix | parse_float |
%% invalid_matrix | invalid_scalar.
%% det/1 returns {ok, Float} | {error, non_square}, with 0.0 for singular.

-module(eigen).
-export([add/2, sub/2, mul/2, scale/2, transpose/1, det/1, inverse/1,
         parse_literal/1, format/1, format_number/1, format_error/1,
         validate/1]).

-define(PIVOT_TOL, 1.0e-12).

-type matrix() :: [[float()]].
-type op_result() :: {ok, matrix()} | {error, atom()}.
-export_type([matrix/0]).

%% ---------------------------------------------------------------------------
%% Validation
%% ---------------------------------------------------------------------------

-spec validate(matrix()) -> {ok, matrix()} | {error, atom()}.
validate([]) ->
    {error, empty_matrix};
validate(Matrix) when is_list(Matrix) ->
    validate_rows(Matrix, undefined);
validate(_) ->
    {error, invalid_matrix}.

validate_rows([], {_, Acc}) ->
    {ok, lists:reverse(Acc)};
validate_rows([], undefined) ->
    {error, empty_matrix};
validate_rows([Row | Rest], Cols) when is_list(Row) ->
    case Row of
        [] ->
            {error, empty_matrix};
        _ ->
            case to_floats(Row) of
                {ok, Floats} ->
                    case Cols of
                        undefined ->
                            validate_rows(Rest, {length(Floats), [Floats]});
                        {N, Acc} when length(Floats) =:= N ->
                            validate_rows(Rest, {N, [Floats | Acc]});
                        {_N, _Acc} ->
                            {error, ragged_matrix}
                    end;
                {error, _} = Err ->
                    Err
            end
    end;
validate_rows([_ | _], _Cols) ->
    {error, invalid_matrix}.

to_floats(Row) ->
    to_floats(Row, []).

to_floats([], Acc) ->
    {ok, lists:reverse(Acc)};
to_floats([V | Rest], Acc) when is_integer(V) ->
    to_floats(Rest, [float(V) | Acc]);
to_floats([V | Rest], Acc) when is_float(V) ->
    to_floats(Rest, [V | Acc]);
to_floats([_ | _], _Acc) ->
    {error, invalid_matrix}.

shape(Matrix) ->
    {length(Matrix), length(hd(Matrix))}.

%% ---------------------------------------------------------------------------
%% Operations
%% ---------------------------------------------------------------------------

-spec add(matrix(), matrix()) -> op_result().
add(A, B) ->
    binary_op(A, B, fun(X, Y) -> X + Y end).

-spec sub(matrix(), matrix()) -> op_result().
sub(A, B) ->
    binary_op(A, B, fun(X, Y) -> X - Y end).

binary_op(A, B, Fun) ->
    case {validate(A), validate(B)} of
        {{ok, MA}, {ok, MB}} ->
            {Ra, Ca} = shape(MA),
            {Rb, Cb} = shape(MB),
            if
                Ra =:= Rb, Ca =:= Cb ->
                    {ok, lists:zipwith(
                           fun(RowA, RowB) ->
                               lists:zipwith(Fun, RowA, RowB)
                           end, MA, MB)};
                true ->
                    {error, dimension_mismatch}
            end;
        {{error, Reason}, _} ->
            {error, Reason};
        {_, {error, Reason}} ->
            {error, Reason}
    end.

-spec mul(matrix(), matrix()) -> op_result().
mul(A, B) ->
    case {validate(A), validate(B)} of
        {{ok, MA}, {ok, MB}} ->
            {_Ra, Ca} = shape(MA),
            {Rb, _Cb} = shape(MB),
            if
                Ca =:= Rb ->
                    BT = transpose_norm(MB),
                    {ok, [[dot(Row, Col) || Col <- BT] || Row <- MA]};
                true ->
                    {error, dimension_mismatch}
            end;
        {{error, Reason}, _} ->
            {error, Reason};
        {_, {error, Reason}} ->
            {error, Reason}
    end.

dot(RowA, RowB) ->
    lists:foldl(fun({X, Y}, Acc) -> Acc + X * Y end, 0.0,
                lists:zip(RowA, RowB)).

%% scale(Matrix, Scalar) is the primary order; scale(Scalar, Matrix)
%% is accepted too, mirroring other clients' tolerance of either order.
-spec scale(matrix() | number(), number() | matrix()) -> op_result().
scale(Matrix, Scalar) when is_number(Scalar) ->
    do_scale(Matrix, float(Scalar));
scale(Scalar, Matrix) when is_number(Scalar), is_list(Matrix) ->
    do_scale(Matrix, float(Scalar));
scale(_, _) ->
    {error, invalid_scalar}.

do_scale(Matrix, Factor) ->
    case validate(Matrix) of
        {ok, M} ->
            {ok, [[V * Factor || V <- Row] || Row <- M]};
        {error, _} = Err ->
            Err
    end.

-spec transpose(matrix()) -> op_result().
transpose(Matrix) ->
    case validate(Matrix) of
        {ok, M} -> {ok, transpose_norm(M)};
        {error, _} = Err -> Err
    end.

%% M is already validated: non-empty and rectangular.
transpose_norm(M) ->
    transpose_cols(M).

transpose_cols(M) ->
    case lists:any(fun(R) -> R =/= [] end, M) of
        false -> [];
        true ->
            Heads = [hd(R) || R <- M],
            Tails = [tl(R) || R <- M],
            [Heads | transpose_cols(Tails)]
    end.

%% ---------------------------------------------------------------------------
%% Determinant: Gaussian elimination with partial pivoting.
%% A pivot of magnitude <= 1e-12 is treated as zero (det = 0.0).
%% ---------------------------------------------------------------------------

-spec det(matrix()) -> {ok, float()} | {error, atom()}.
det(Matrix) ->
    case validate(Matrix) of
        {ok, M} ->
            {R, C} = shape(M),
            if
                R =:= C -> det_go(M, 0, R, 1.0);
                true -> {error, non_square}
            end;
        {error, _} = Err ->
            Err
    end.

det_go(_M, Col, N, Acc) when Col >= N ->
    {ok, Acc};
det_go(M, Col, N, Acc) ->
    case find_pivot(M, Col, N) of
        {PivotAbs, PivotRow} when PivotAbs > ?PIVOT_TOL ->
            {M1, Sign} =
                case PivotRow =:= Col of
                    true -> {M, 1.0};
                    false -> {swap_rows(M, Col, PivotRow), -1.0}
                end,
            Pivot = element_at(M1, Col, Col),
            Eliminated = eliminate_below(M1, Col, N, Pivot),
            det_go(Eliminated, Col + 1, N, Acc * Sign * Pivot);
        {_PivotAbs, _PivotRow} ->
            {ok, 0.0}
    end.

eliminate_below(M, Col, N, Pivot) ->
    PivotRow = nth_row(M, Col),
    Rows = lists:seq(0, N - 1),
    [case I > Col of
         false ->
             nth_row(M, I);
         true ->
             Factor = element_at(M, I, Col) / Pivot,
             case Factor == 0.0 of
                 true -> nth_row(M, I);
                 false ->
                     lists:zipwith(
                       fun(X, Y) -> X - Factor * Y end,
                       nth_row(M, I), PivotRow)
             end
     end || I <- Rows].

%% ---------------------------------------------------------------------------
%% Inverse: Gauss-Jordan with partial pivoting on [M | I].
%% ---------------------------------------------------------------------------

-spec inverse(matrix()) -> op_result().
inverse(Matrix) ->
    case validate(Matrix) of
        {ok, M} ->
            {R, C} = shape(M),
            if
                R =:= C ->
                    Aug = [Row ++ identity_row(I, R)
                           || {Row, I} <- lists:zip(M, lists:seq(0, R - 1))],
                    case inverse_go(Aug, 0, R) of
                        {ok, Done} ->
                            {ok, [lists:sublist(Row, R + 1, R) || Row <- Done]};
                        {error, _} = Err ->
                            Err
                    end;
                true ->
                    {error, non_square}
            end;
        {error, _} = Err ->
            Err
    end.

identity_row(I, N) ->
    [case I =:= J of true -> 1.0; false -> 0.0 end || J <- lists:seq(0, N - 1)].

inverse_go(M, Col, N) when Col >= N ->
    {ok, M};
inverse_go(M, Col, N) ->
    case find_pivot(M, Col, N) of
        {PivotAbs, PivotRow} when PivotAbs > ?PIVOT_TOL ->
            M1 = case PivotRow =:= Col of
                     true -> M;
                     false -> swap_rows(M, Col, PivotRow)
                 end,
            Pivot = element_at(M1, Col, Col),
            PivotRowVals = nth_row(M1, Col),
            Normalised = [V / Pivot || V <- PivotRowVals],
            M2 = replace_row(M1, Col, Normalised),
            M3 = eliminate_other_rows(M2, Col, N, Normalised),
            inverse_go(M3, Col + 1, N);
        _ ->
            {error, singular}
    end.

eliminate_other_rows(M, Col, N, PivotRowVals) ->
    Rows = lists:seq(0, N - 1),
    [case I =:= Col of
         true ->
             nth_row(M, I);
         false ->
             Factor = element_at(M, I, Col),
             case Factor == 0.0 of
                 true -> nth_row(M, I);
                 false ->
                     lists:zipwith(
                       fun(X, Y) -> X - Factor * Y end,
                       nth_row(M, I), PivotRowVals)
             end
     end || I <- Rows].

%% ---------------------------------------------------------------------------
%% Row helpers (0-based indices, list-of-lists).
%% ---------------------------------------------------------------------------

nth_row(M, I) ->
    lists:nth(I + 1, M).

element_at(M, I, J) ->
    lists:nth(J + 1, nth_row(M, I)).

replace_row([], _I, _NewRow) ->
    [];
replace_row([_Row | Rest], 0, NewRow) ->
    [NewRow | Rest];
replace_row([Row | Rest], I, NewRow) when I > 0 ->
    [Row | replace_row(Rest, I - 1, NewRow)].

swap_rows(M, I, J) when I =:= J ->
    M;
swap_rows(M, I, J) ->
    RowI = nth_row(M, I),
    RowJ = nth_row(M, J),
    M1 = replace_row(M, I, RowJ),
    replace_row(M1, J, RowI).

find_pivot(M, Col, N) ->
    Rows = lists:seq(Col, N - 1),
    Candidates = [{abs(element_at(M, R, Col)), R} || R <- Rows],
    {PivotAbs, PivotRow} =
        lists:foldl(
          fun({V, R}, {BestV, _BestR}) when V > BestV -> {V, R};
             (_, Best) -> Best
          end, {0.0, Col}, Candidates),
    {PivotAbs, PivotRow}.

%% ---------------------------------------------------------------------------
%% Literal parsing / formatting: rows by ';', entries by ','.
%% ---------------------------------------------------------------------------

-spec parse_literal(string() | binary()) ->
          {ok, matrix()} | {error, atom()}.
parse_literal(Literal) when is_binary(Literal) ->
    parse_literal(unicode:characters_to_list(Literal));
parse_literal(Literal) when is_list(Literal) ->
    Trimmed = string:trim(Literal),
    case Trimmed of
        [] ->
            {error, empty_literal};
        _ ->
            RowStrs = string:split(Trimmed, ";", all),
            case parse_rows(RowStrs) of
                {ok, Rows} ->
                    case validate(Rows) of
                        {ok, M} -> {ok, M};
                        {error, ragged_matrix} -> {error, ragged_literal};
                        {error, empty_matrix} -> {error, empty_literal};
                        {error, _} = Err -> Err
                    end;
                {error, _} = Err ->
                    Err
            end
    end;
parse_literal(_) ->
    {error, invalid_matrix}.

parse_rows([]) ->
    {ok, []};
parse_rows([RowStr | Rest]) ->
    Trimmed = string:trim(RowStr),
    case Trimmed of
        [] ->
            {error, empty_literal};
        _ ->
            Entries = string:split(Trimmed, ",", all),
            case parse_entries(Entries) of
                {ok, Row} ->
                    case parse_rows(Rest) of
                        {ok, Rows} -> {ok, [Row | Rows]};
                        {error, _} = Err -> Err
                    end;
                {error, _} = Err ->
                    Err
            end
    end.

parse_entries([]) ->
    {ok, []};
parse_entries([Entry | Rest]) ->
    Trimmed = string:trim(Entry),
    case Trimmed of
        [] ->
            {error, parse_float};
        _ ->
            case parse_number(Trimmed) of
                {ok, V} ->
                    case parse_entries(Rest) of
                        {ok, Vs} -> {ok, [V | Vs]};
                        {error, _} = Err -> Err
                    end;
                {error, _} = Err ->
                    Err
            end
    end.

%% Accepts integers, decimals and scientific notation.
parse_number(Token) ->
    case string:to_float(Token) of
        {Value, []} ->
            {ok, Value};
        {error, _} ->
            parse_integer_token(Token);
        {Value, Rest} ->
            case string:trim(Rest) of
                [] -> {ok, Value};
                _ -> {error, parse_float}
            end
    end.

parse_integer_token(Token) ->
    case string:to_integer(Token) of
        {Int, []} -> {ok, float(Int)};
        {error, _} -> {error, parse_float};
        {Int, Rest} ->
            case string:trim(Rest) of
                [] -> {ok, float(Int)};
                _ -> {error, parse_float}
            end
    end.

-spec format(matrix()) -> string() | {error, atom()}.
format(Matrix) ->
    case validate(Matrix) of
        {ok, M} ->
            Rows = [[format_number(V) || V <- Row] || Row <- M],
            join_strings([join_strings(Row, ",") || Row <- Rows], ";");
        {error, _} = Err ->
            Err
    end.

join_strings([], _Sep) -> [];
join_strings([S], _Sep) -> S;
join_strings([S | Rest], Sep) -> S ++ Sep ++ join_strings(Rest, Sep).

-spec format_number(number()) -> string().
format_number(Value) when is_integer(Value) ->
    integer_to_list(Value);
format_number(Value) when is_float(Value) ->
    if
        Value == 0.0 ->
            "0";
        Value == trunc(Value), abs(Value) < 1.0e15 ->
            integer_to_list(trunc(Value));
        true ->
            Text = lists:flatten(io_lib:format("~p", [Value])),
            string:trim(Text)
    end.

%% Human-readable text for an error reason, for CLI messages.
-spec format_error(atom() | string() | term()) -> string().
format_error(dimension_mismatch) -> "dimension_mismatch: dimension mismatch";
format_error(non_square) -> "non_square: matrix is not square";
format_error(singular) -> "singular: matrix is singular";
format_error(ragged_literal) ->
    "ragged_literal: rows have different lengths";
format_error(ragged_matrix) -> "ragged_matrix: rows have different lengths";
format_error(empty_literal) -> "empty_literal: empty matrix literal";
format_error(empty_matrix) -> "empty_matrix: matrix must be non-empty";
format_error(parse_float) -> "parse_float: failed to parse number";
format_error(invalid_matrix) -> "invalid_matrix: invalid matrix operand";
format_error(invalid_scalar) -> "invalid_scalar: invalid scalar operand";
format_error(Other) when is_list(Other) -> Other;
format_error(Other) when is_atom(Other) -> atom_to_list(Other);
format_error(Other) -> lists:flatten(io_lib:format("~p", [Other])).
