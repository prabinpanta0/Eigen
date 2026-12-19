NB. eigen.ijs -- J matrix library for the Eigen polyglot gathering.
NB.
NB. Matrices are native J arrays (lists of rows). Literal format:
NB. rows separated by ';', entries by ',' ("1,2;3,4"), negatives
NB. written with ASCII '-'.
NB.
NB. Load before main.ijs / tests/vectors_test.ijs:
NB.   cat clients/j/eigen.ijs clients/j/main.ijs > /tmp/eigen-j-main.ijs
NB.   jconsole /tmp/eigen-j-main.ijs det "1,2;3,4"
NB. (jconsole has no shared-scope multi-file load, so concatenation
NB. is the idiom -- same as the BQN client.)
NB.
NB. Errors raise a deliberate index error, catchable with try./catch.
NB. inside explicit verbs. Singularity is scale-aware (the
NB. cross-client contract): a pivot at or below 1e-12 * max|entry|
NB. of the input counts as zero.

Fail=: 3 : '99 { 1'

ChkFinite=: 3 : 0
  if. 0 = */ (y = y) do. Fail '' end.
  if. 0 = */ (|y) < (1.7976931348623157e308 * 2) do. Fail '' end.
  y
)

NB. --- shape helpers ---
NR=: 3 : '0{ $ y'
NC=: 3 : '1{ $ y'
SqChk=: 3 : 0
  if. (NR y) ~: (NC y) do. Fail '' end.
  y
)
SameChk=: 3 : 0
  'a b' =. y
  if. ($a) ~: $b do. Fail '' end.
  y
)

NB. --- basic ops (dyadic) ---
Add=: 4 : 0
  if. ($x) ~: $y do. Fail '' end.
  ChkFinite x
  ChkFinite y
  r =. x + y
  ChkFinite r
  r
)

Sub=: 4 : 0
  if. ($x) ~: $y do. Fail '' end.
  ChkFinite x
  ChkFinite y
  r =. x - y
  ChkFinite r
  r
)

Mul=: 4 : 0
  if. (1{ $x) ~: (0{ $y) do. Fail '' end.
  ChkFinite x
  ChkFinite y
  r =. x (+/ . *) y
  ChkFinite r
  r
)

Scale=: 4 : 0
  if. 0 ~: # $x do. Fail '' end.
  ChkFinite x
  ChkFinite y
  r =. x * y
  ChkFinite r
  r
)

Transpose=: 3 : 0
  ChkFinite y
  |: y
)

PivotEps=: 3 : 0
  1e_12 * >./ | , y
)

NB. Forward elimination on a square matrix; returns <det singularFlag.
DetElim=: 3 : 0
  SqChk y
  w =. y
  n =. NR y
  eps =. PivotEps y
  det =. 1.0
  sing =. 0
  for_k. i. n do.
    colvals =. | (k { |: (k }. w))
    big =. >./ colvals
    if. (big < eps) +. (big = eps) do.
      det =. 0.0
      sing =. 1
      break.
    end.
    pivRow =. k + colvals i. big
    if. pivRow ~: k do.
      rk =. k { w
      w =. (pivRow { w) k } w
      w =. (rk pivRow } w)
      det =. - det
    end.
    piv =. k { k { w
    det =. det * piv
    for_i. i. n do.
      if. i > k do.
        f =. (k { i { w) % piv
        if. f ~: 0 do.
          w =. (((i { w) - f * (k { w)) i } w)
        end.
      end.
    end.
  end.
  det , sing
)

Det=: 3 : 0
  SqChk y
  ChkFinite y
  0 { DetElim y
)

NB. Gauss-Jordan inverse with partial pivoting (scale-aware eps).
Inverse=: 3 : 0
  SqChk y
  ChkFinite y
  m =. y
  n =. NR y
  eps =. PivotEps y
  aug =. m ,. (i. n) =/ i. n
  for_k. i. n do.
    takeRows =. k }. aug
    colvals =. | (k { |: takeRows)
    big =. >./ colvals
    if. (big < eps) +. (big = eps) do. Fail '' end.
    pivRow =. k + colvals i. big
    if. pivRow ~: k do.
      rk =. k { aug
      aug =. (pivRow { aug) k } aug
      aug =. (rk pivRow } aug)
    end.
    piv =. k { k { aug
    aug =. ((k { aug) % piv) k } aug
    nrow =. k { aug
    for_i. i. n do.
      if. i ~: k do.
        f =. k { i { aug
        if. f ~: 0 do.
          aug =. (((i { aug) - f * nrow) i } aug)
        end.
      end.
    end.
  end.
  r =. |: (n }. |: aug)
  ChkFinite r
  r
)

NB. --- literal parsing / formatting ---
NB. Returns a list of boxed pieces; consumers unbox with > where a
NB. plain string is needed (comparisons, ". conversion).
SplitOn=: 4 : 0
  if. 0 = #y do. <'' return. end.
  mask =. y = x
  if. 0 = +/mask do. <y return. end.
  idx =. 0 { I. mask
  (<idx {. y) , (x SplitOn (idx+1) }. y)
)

NB. Convert one comma-separated row string to a numeric vector:
NB. commas become spaces, and '-' at the start or after a space/e/E
NB. becomes '_' (J's negative sign), then ". evaluates the row.
NumRow=: 3 : 0
  s =. y
  s =. (0{' ') (I. s = ',') } s
  out =. ''
  prev =. ' '
  for_i. i. #s do.
    c =. i { s
    if. (c = '-') *. (prev e. ' eE') do. c =. '_' end.
    out =. out , c
    prev =. c
  end.
  ". out
)

ParseLiteral=: 3 : 0
  if. 0 = #y do. Fail '' end.
  rows =. ';' SplitOn y
  cells =. (','&SplitOn) each rows
  lens =. #&> cells
  if. 1 ~: # ~. lens do. Fail '' end.
  nums =. NumRow each rows
  mat =. > nums
  if. 2 > # $mat do. mat =. ((#rows),(0{lens)) $ mat end.
  mat
)

FmtNum=: 3 : 0
  if. y = 0 do. '0' return. end.
  s =. ": y
  out =. ''
  for_c. s do.
    if. c = '_' do. out =. out , '-' else. out =. out , c end.
  end.
  out
)

Format=: 3 : 0
  m =. y
  out =. ''
  for_i. i. 0{ $m do.
    row =. ''
    for_j. i. 1{ $m do.
      cell =. FmtNum j { (i { m)
      if. j > 0 do. row =. row , ',' , cell else. row =. cell end.
    end.
    if. i > 0 do. out =. out , ';' , row else. out =. row end.
  end.
  out
)
