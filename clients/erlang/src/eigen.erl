%% Eigen matrix calculator: pure-stdlib dense matrix library.
%%
%% Matrices are plain list-of-lists of floats, e.g. [[1.0, 2.0], [3.0, 4.0]].
%% Integer entries are accepted and normalised to floats.
%%
%% Every operation returns {ok, Result} | {error, Reason} where Reason is
%% one of: dimension_mismatch | non_square | singular | ragged_literal |
%% ragged_matrix | empty_literal | empty_matrix | parse_float |
%% invalid_matrix | invalid_scalar | out_of_range | overflow.
%% det/1 returns {ok, Float} | {error, non_square}, with 0.0 for singular.

-module(eigen).
-export([add/2, sub/2, mul/2, scale/2, transpose/1, det/1, inverse/1,
         parse_literal/1, format/1, format_number/1, format_error/1,
         validate/1]).

%% Pivot tolerance is scale-aware: eps = 1.0e-12 * max|entry| of the
%% input matrix (0 when all entries are zero), see pivot_eps/1 below.

-type matrix() :: [[float()]].
-type matrix_in() :: [[number()]].
-type op_result() :: {ok, matrix()} | {error, atom()}.
-export_type([matrix/0, matrix_in/0]).

%% ---------------------------------------------------------------------------
%% Validation
%% ---------------------------------------------------------------------------

-spec validate(matrix_in()) -> {ok, matrix()} | {error, atom()}.
validate([]) ->
    {error, empty_matrix};
validate(Matrix) when is_list(Matrix) ->
    case is_proper_list(Matrix) of
        true -> validate_rows(Matrix, undefined);
        false -> {error, invalid_matrix}
    end;
validate(_) ->
    {error, invalid_matrix}.

%% True only for a list terminated by []; an improper tail is false.
is_proper_list([]) ->
    true;
is_proper_list([_ | Rest]) ->
    is_proper_list(Rest);
is_proper_list(_) ->
    false.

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
    {error, invalid_matrix};
validate_rows(_ImproperTail, _Cols) ->
    {error, invalid_matrix}.

to_floats(Row) ->
    to_floats(Row, []).

to_floats([], Acc) ->
    {ok, lists:reverse(Acc)};
to_floats([V | Rest], Acc) when is_integer(V) ->
    try float(V) of
        F -> to_floats(Rest, [F | Acc])
    catch
        error:badarg -> {error, out_of_range}
    end;
to_floats([V | Rest], Acc) when is_float(V) ->
    to_floats(Rest, [V | Acc]);
to_floats([_ | _], _Acc) ->
    {error, invalid_matrix};
to_floats(_ImproperTail, _Acc) ->
    {error, invalid_matrix}.

%% float/1 raises badarg for integers outside the float range.
safe_float(Value) when is_integer(Value) ->
    try {ok, float(Value)}
    catch
        error:badarg -> {error, out_of_range}
    end;
safe_float(Value) when is_float(Value) ->
    {ok, Value}.

shape(Matrix) ->
    {length(Matrix), length(hd(Matrix))}.

%% ---------------------------------------------------------------------------
%% Operations
%% ---------------------------------------------------------------------------

-spec add(matrix_in(), matrix_in()) -> op_result().
add(A, B) ->
    try binary_op(A, B, fun(X, Y) -> X + Y end)
    catch
        error:badarith -> {error, overflow}
    end.

-spec sub(matrix_in(), matrix_in()) -> op_result().
sub(A, B) ->
    try binary_op(A, B, fun(X, Y) -> X - Y end)
    catch
        error:badarith -> {error, overflow}
    end.

-spec binary_op(matrix_in(), matrix_in(),
                fun((float(), float()) -> float())) -> op_result().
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

-spec mul(matrix_in(), matrix_in()) -> op_result().
mul(A, B) ->
    try mul_go(A, B)
    catch
        error:badarith -> {error, overflow}
    end.

mul_go(A, B) ->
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
-spec scale(matrix_in(), number()) -> op_result();
           (number(), matrix_in()) -> op_result().
scale(Matrix, Scalar) when is_number(Scalar) ->
    scale_with(Matrix, Scalar);
scale(Scalar, Matrix) when is_number(Scalar), is_list(Matrix) ->
    scale_with(Matrix, Scalar);
scale(_, _) ->
    {error, invalid_scalar}.

scale_with(Matrix, Scalar) ->
    case safe_float(Scalar) of
        {ok, Factor} ->
            try do_scale(Matrix, Factor)
            catch
                error:badarith -> {error, overflow}
            end;
        {error, _} = Err ->
            Err
    end.

-spec do_scale(matrix_in(), float()) -> op_result().
do_scale(Matrix, Factor) ->
    case validate(Matrix) of
        {ok, M} ->
            {ok, [[V * Factor || V <- Row] || Row <- M]};
        {error, _} = Err ->
            Err
    end.

-spec transpose(matrix_in()) -> op_result().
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
%% Pivot tolerance is scale-aware: eps = 1.0e-12 * max|entry| of the
%% input (0 if all-zero); a pivot with magnitude <= eps is treated
%% as zero (det = 0.0).
%% ---------------------------------------------------------------------------

-spec det(matrix_in()) -> {ok, float()} | {error, atom()}.
det(Matrix) ->
    try det_go_entry(Matrix)
    catch
        error:badarith -> {error, overflow}
    end.

det_go_entry(Matrix) ->
    case validate(Matrix) of
        {ok, M} ->
            {R, C} = shape(M),
            if
                R =:= C -> det_go(M, 0, R, 1.0, pivot_eps(M));
                true -> {error, non_square}
            end;
        {error, _} = Err ->
            Err
    end.

%% eps = 1.0e-12 * max|entry| of M (0.0 if all entries are zero).
pivot_eps(M) ->
    MaxAbs = lists:foldl(
               fun(Row, Acc) ->
                       lists:foldl(fun(V, A) -> max(A, abs(V)) end,
                                   Acc, Row)
               end, 0.0, M),
    1.0e-12 * MaxAbs.

det_go(_M, Col, N, Acc, _Eps) when Col >= N ->
    {ok, Acc};
det_go(M, Col, N, Acc, Eps) ->
    case find_pivot(M, Col, N) of
        {PivotAbs, PivotRow} when PivotAbs > Eps ->
            {M1, Sign} =
                case PivotRow =:= Col of
                    true -> {M, 1.0};
                    false -> {swap_rows(M, Col, PivotRow), -1.0}
                end,
            Pivot = element_at(M1, Col, Col),
            Eliminated = eliminate_below(M1, Col, N, Pivot),
            det_go(Eliminated, Col + 1, N, Acc * Sign * Pivot, Eps);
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
%% Pivot tolerance is scale-aware: eps = 1.0e-12 * max|entry| of the
%% input (0 if all-zero); a pivot with magnitude <= eps is singular.
%% ---------------------------------------------------------------------------

-spec inverse(matrix_in()) -> op_result().
inverse(Matrix) ->
    try inverse_go_entry(Matrix)
    catch
        error:badarith -> {error, overflow}
    end.

inverse_go_entry(Matrix) ->
    case validate(Matrix) of
        {ok, M} ->
            {R, C} = shape(M),
            if
                R =:= C ->
                    Aug = [Row ++ identity_row(I, R)
                           || {Row, I} <- lists:zip(M, lists:seq(0, R - 1))],
                    case inverse_go(Aug, 0, R, pivot_eps(M)) of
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

inverse_go(M, Col, N, _Eps) when Col >= N ->
    {ok, M};
inverse_go(M, Col, N, Eps) ->
    case find_pivot(M, Col, N) of
        {PivotAbs, PivotRow} when PivotAbs > Eps ->
            M1 = case PivotRow =:= Col of
                     true -> M;
                     false -> swap_rows(M, Col, PivotRow)
                 end,
            Pivot = element_at(M1, Col, Col),
            PivotRowVals = nth_row(M1, Col),
            Normalised = [V / Pivot || V <- PivotRowVals],
            M2 = replace_row(M1, Col, Normalised),
            M3 = eliminate_other_rows(M2, Col, N, Normalised),
            inverse_go(M3, Col + 1, N, Eps);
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
%% string:to_float/1 requires a decimal point, so exponent forms
%% without one ("1e3", "-2E-2") are normalized before parsing.
parse_number(Token) ->
    case string:to_float(Token) of
        {Value, []} ->
            {ok, Value};
        {error, _} ->
            case normalize_exponent(Token) of
                Token ->
                    parse_integer_token(Token);
                Normalized ->
                    case string:to_float(Normalized) of
                        {Value2, []} -> {ok, Value2};
                        _ -> parse_integer_token(Token)
                    end
            end;
        {Value, Rest} ->
            case string:trim(Rest) of
                [] -> {ok, Value};
                _ -> {error, parse_float}
            end
    end.

%% Insert ".0" before e/E when the token has an exponent but no
%% decimal point; otherwise return the token unchanged.
normalize_exponent(Token) ->
    case {string:find(Token, "."), string:find(Token, "e"), string:find(Token, "E")} of
        {nomatch, ExpStr, _} when ExpStr =/= nomatch ->
            insert_decimal_before_exp(Token, ExpStr);
        {nomatch, nomatch, ExpStr} when ExpStr =/= nomatch ->
            insert_decimal_before_exp(Token, ExpStr);
        _ ->
            Token
    end.

insert_decimal_before_exp(Token, Suffix) ->
    PrefixLen = length(Token) - length(Suffix),
    {Prefix, _} = lists:split(PrefixLen, Token),
    Prefix ++ ".0" ++ Suffix.

parse_integer_token(Token) ->
    case string:to_integer(Token) of
        {Int, []} -> safe_float(Int);
        {error, _} -> {error, parse_float};
        {Int, Rest} ->
            case string:trim(Rest) of
                [] -> safe_float(Int);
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
format_error(singular) -> "let it crash: singular matrix";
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
