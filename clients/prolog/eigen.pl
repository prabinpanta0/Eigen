% eigen.pl -- Prolog matrix library for the Eigen polyglot gathering.
%
% Matrices are lists of row lists of numbers, e.g. [[1,2],[3,4]].
% Operations succeed with a result or throw eigen_error(Kind) with
% Kind in {dimension_mismatch, non_square, singular, bad_arg} --
% the logical idiom: a singular inverse is a failed query, made
% explicit as an exception so callers can tell expected rejections
% from bugs.
%
% Singularity is scale-aware (the cross-client contract): a pivot
% at or below 1e-12 * max|entry| of the input counts as zero.
%
% Literal format: "1,2;3,4" (rows ';', entries ',').
:- module(eigen, [
    mat_add/3, mat_sub/3, mat_mul/3, mat_scale/3, mat_transpose/2,
    mat_det/2, mat_inverse/2,
    parse_literal/2, format_matrix/2, format_number/2
]).

:- use_module(library(lists)).

% ---------- validation ----------

finite_number(X) :-
    number(X),
    X == X,
    abs(X) =< 1.7976931348623157e308.

check_matrix(M) :-
    M \= [],
    M = [Row|_],
    is_list(Row),
    length(Row, Cols),
    Cols > 0,
    maplist(is_list, M),
    maplist(has_length(Cols), M),
    maplist(check_row_finite, M).

has_length(N, L) :- length(L, N).
check_row_finite(Row) :- maplist(finite_number, Row).

validate(M) :-
    (   check_matrix(M)
    ->  true
    ;   throw(error(eigen_error(bad_arg), _))
    ).

shape(M, R, C) :-
    length(M, R),
    M = [Row|_],
    length(Row, C).

throw_dim :- throw(error(eigen_error(dimension_mismatch), _)).
throw_square :- throw(error(eigen_error(non_square), _)).
throw_singular :- throw(error(eigen_error(singular), _)).
throw_badarg :- throw(error(eigen_error(bad_arg), _)).

% ---------- basic ops ----------

mat_add(A, B, R) :-
    validate(A), validate(B),
    shape(A, Ra, Ca), shape(B, Rb, Cb),
    (   (Ra =:= Rb, Ca =:= Cb)
    ->  maplist(add_rows, A, B, R),
        maplist(check_row_finite, R)
    ;   throw_dim
    ).

add_rows(R1, R2, R) :- maplist(add_vals, R1, R2, R).
add_vals(X, Y, Z) :- Z is X + Y.

mat_sub(A, B, R) :-
    validate(A), validate(B),
    shape(A, Ra, Ca), shape(B, Rb, Cb),
    (   (Ra =:= Rb, Ca =:= Cb)
    ->  maplist(sub_rows, A, B, R),
        maplist(check_row_finite, R)
    ;   throw_dim
    ).

sub_rows(R1, R2, R) :- maplist(sub_vals, R1, R2, R).
sub_vals(X, Y, Z) :- Z is X - Y.

mat_mul(A, B, R) :-
    validate(A), validate(B),
    shape(A, _, Ca), shape(B, Rb, _),
    (   Ca =:= Rb
    ->  transpose_mat(B, Bt),
        maplist(dot_rows(Bt), A, R),
        maplist(check_row_finite, R)
    ;   throw_dim
    ).

dot_rows(Bt, Row, Out) :- maplist(dot_row(Row), Bt, Out).
dot_row(Row, Col, V) :-
    zip_pairs(Row, Col, Pairs),
    foldl(add_product, Pairs, 0, V).
zip_pairs([], [], []).
zip_pairs([X|Xs], [Y|Ys], [X-Y|Rest]) :- zip_pairs(Xs, Ys, Rest).
add_product(X-Y, Acc, V) :- V is Acc + X*Y.

mat_scale(A, S, R) :-
    (   finite_number(S)
    ->  true
    ;   throw_badarg
    ),
    validate(A),
    maplist(scale_row(S), A, R),
    maplist(check_row_finite, R).
scale_row(S, Row, Out) :- maplist(scale_val(S), Row, Out).
scale_val(S, X, Y) :- Y is S * X.

mat_transpose(A, T) :-
    validate(A),
    transpose_mat(A, T).

transpose_mat([], []).
transpose_mat([[]|_], []).
transpose_mat(M, [Col|Cols]) :-
    maplist(head_of, M, Col),
    maplist(tail_of, M, Rest),
    transpose_mat(Rest, Cols).
head_of([H|_], H).
tail_of([_|T], T).

% ---------- determinant / inverse (pivoted elimination) ----------

pivot_eps(M, Eps) :-
    maplist(abs_row, M, AbsRows),
    append(AbsRows, Flat),
    max_list(Flat, Mx),
    Eps is 1.0e-12 * Mx.
abs_row(Row, AbsRow) :- maplist(abs_val, Row, AbsRow).
abs_val(X, Y) :- Y is abs(X).

replace_at(Idx, Val, List, Out) :-
    length(Before, Idx),
    append(Before, [_|After], List),
    append(Before, [Val|After], Out).

swap_rows(I, J, Rows, Out) :-
    nth0(I, Rows, Ri),
    nth0(J, Rows, Rj),
    replace_at(I, Rj, Rows, Tmp),
    replace_at(J, Ri, Tmp, Out).

drop_rows(N, List, Rest) :-
    length(Before, N),
    append(Before, Rest, List).

% Column K absolute values over rows[K..], plus argmax row index.
find_pivot(K, Rows, PivRow, PivAbs) :-
    drop_rows(K, Rows, Sub),
    col_abs_values(K, Sub, Cols),
    Cols = [First|_],
    argmax_from(Cols, 0, 0, First, Off, PivAbs),
    PivRow is K + Off.

col_abs_values(_, [], []).
col_abs_values(K, [Row|Rows], [V|Vs]) :-
    nth0(K, Row, Raw),
    V is abs(Raw),
    col_abs_values(K, Rows, Vs).

argmax_from([], _, BestIdx, BestVal, BestIdx, BestVal).
argmax_from([V|Vs], Idx, BestIdx, BestVal, OutIdx, OutVal) :-
    Idx1 is Idx + 1,
    (   V > BestVal
    ->  argmax_from(Vs, Idx1, Idx, V, OutIdx, OutVal)
    ;   argmax_from(Vs, Idx1, BestIdx, BestVal, OutIdx, OutVal)
    ).

% Forward elimination for det: det_elim(Rows, K, N, Eps, Acc, Det)
det_elim(_, K, N, _, Acc, Acc) :- K >= N, !.
det_elim(Rows, K, N, Eps, Acc, Det) :-
    find_pivot(K, Rows, PivRow, PivAbs),
    (   PivAbs =< Eps
    ->  Det = 0.0
    ;   (   PivRow =:= K
        ->  Rows1 = Rows, Acc1 = Acc
        ;   swap_rows(K, PivRow, Rows, Rows1),
            Acc1 is -Acc
        ),
        nth0(K, Rows1, PivRowVals),
        nth0(K, PivRowVals, Piv),
        Acc2 is Acc1 * Piv,
        elim_below(K, N, PivRowVals, Piv, Rows1, Rows2),
        K1 is K + 1,
        det_elim(Rows2, K1, N, Eps, Acc2, Det)
    ).

elim_below(_, _, _, _, [], []).
elim_below(K, N, PivRow, Piv, [Row|Rows], [Out|Outs]) :-
    elim_below_from(K, N, PivRow, Piv, 0, [Row|Rows], [Out|Outs]).

elim_below_from(_, _, _, _, _, [], []).
elim_below_from(K, N, PivRow, Piv, I, [Row|Rows], [Out|Outs]) :-
    I1 is I + 1,
    (   I > K
    ->  nth0(K, Row, Ak),
        F is Ak / Piv,
        (   F =:= 0.0
        ->  Out = Row
        ;   maplist(sub_scaled(F), Row, PivRow, Out)
        )
    ;   Out = Row
    ),
    elim_below_from(K, N, PivRow, Piv, I1, Rows, Outs).

sub_scaled(F, X, Y, Z) :- Z is X - F*Y.

mat_det(M, Det) :-
    validate(M),
    shape(M, R, C),
    (   R =:= C
    ->  pivot_eps(M, Eps),
        det_elim(M, 0, R, Eps, 1.0, Det)
    ;   throw_square
    ).

% Gauss-Jordan elimination on augmented rows.
gj_elim(Rows, K, N, Eps, Out) :-
    (   K >= N
    ->  Out = Rows
    ;   find_pivot(K, Rows, PivRow, PivAbs),
        (   PivAbs =< Eps
        ->  throw_singular
        ;   (   PivRow =:= K
            ->  Rows1 = Rows
            ;   swap_rows(K, PivRow, Rows, Rows1)
            ),
            nth0(K, Rows1, PivRow0),
            nth0(K, PivRow0, Piv),
            maplist(divide_by(Piv), PivRow0, Nrow),
            replace_at(K, Nrow, Rows1, Rows2),
            elim_others(K, Nrow, 0, Rows2, Rows3),
            K1 is K + 1,
            gj_elim(Rows3, K1, N, Eps, Out)
        )
    ).

divide_by(P, X, Y) :- Y is X / P.

elim_others(_, _, _, [], []).
elim_others(K, Nrow, I, [Row|Rows], [Out|Outs]) :-
    I1 is I + 1,
    (   I =:= K
    ->  Out = Row
    ;   nth0(K, Row, F),
        (   F =:= 0.0
        ->  Out = Row
        ;   maplist(sub_scaled(F), Row, Nrow, Out)
        )
    ),
    elim_others(K, Nrow, I1, Rows, Outs).

mat_inverse(M, Inv) :-
    validate(M),
    shape(M, R, C),
    (   R =:= C
    ->  pivot_eps(M, Eps),
        R1 is R - 1,
        findall(I, between(0, R1, I), Idxs),
        maplist(build_aug_row(M), Idxs, Aug),
        gj_elim(Aug, 0, R, Eps, Done),
        maplist(drop_first_n(R), Done, Inv),
        maplist(check_row_finite, Inv)
    ;   throw_square
    ).

build_aug_row(M, I, AugRow) :-
    nth0(I, M, Orig),
    length(M, N),
    ident_row_from(0, N, I, Ident),
    append(Orig, Ident, AugRow).

ident_row_from(I, N, _, []) :- I =:= N, !.
ident_row_from(I, N, K, [V|Vs]) :-
    (   I =:= K -> V = 1.0 ; V = 0.0 ),
    I1 is I + 1,
    ident_row_from(I1, N, K, Vs).

drop_first_n(N, Row, Rest) :-
    length(Pre, N),
    append(Pre, Rest, Row).

% ---------- literal parsing / formatting ----------

parse_literal(Str, Mat) :-
    (   catch(
            split_string(Str, ";", "", RowStrs),
            _,
            fail
        )
    ->  maplist(parse_row, RowStrs, Mat),
        validate(Mat)
    ;   throw_badarg
    ).

parse_row(RowStr, Row) :-
    split_string(RowStr, ",", "", CellStrs),
    maplist(parse_cell, CellStrs, Row).

parse_cell(CellStr, V) :-
    (   catch(number_string(V, CellStr), _, fail),
        finite_number(V)
    ->  true
    ;   throw_badarg
    ).

format_number(X, S) :-
    (   X =:= 0
    ->  S = "0"
    ;   X =:= round(X), abs(X) < 1.0e15
    ->  I is round(X),
        number_string(I, S)
    ;   format(atom(S), '~p', [X])
    ).

format_matrix(M, S) :-
    maplist(format_row, M, RowStrs),
    atomic_list_concat(RowStrs, ';', S).

format_row(Row, S) :-
    maplist(format_number, Row, CellStrs),
    atomic_list_concat(CellStrs, ',', S).
