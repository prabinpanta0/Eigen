NB. vectors_test.ijs -- runs the shared vectors in tests/vectors.txt.
NB. Concatenate after eigen.ijs, like main.ijs:
NB.   cat clients/j/eigen.ijs clients/j/main.ijs > /tmp/eigen-j-main.ijs
NB.   cat clients/j/eigen.ijs clients/j/tests/vectors_test.ijs > /tmp/eigen-j-test.ijs
NB.   jconsole /tmp/eigen-j-test.ijs /tmp/eigen-j-main.ijs tests/vectors.txt
NB. Arguments: <mainCombinedPath> <vectorsPath>
NB.
NB. Cases are streamed: parse one, run it in a child jconsole
NB. process via 2!:1 (shell), compare, count. The child's exit
NB. code (captured via an EXIT: marker line) distinguishes error
NB. cases. Prints ok/FAIL per case + SUMMARY; exits 1 on failure.

ptok =: ''
ppos =: 0
mainpath =: ''
vpath =: ''
gfails =: 0
gtotal =: 0

PeekTok=: 3 : '> ppos { ptok'

NextTok=: 3 : 0
  t =. > ppos { ptok
  ppos =: ppos + 1
  t
)

JoinWith=: 4 : 0
  out =. ''
  for_i. i. #y do.
    if. i > 0 do. out =. out , x , (> i { y) else. out =. > i { y end.
  end.
  out
)

Tokenize=: 3 : 0
  lines =. (10{a.) SplitOn (fread vpath)
  kept =. ''
  for_ln. lines do.
    s =. > ln
    if. 0 < #s do.
      if. (0 { s) ~: '#' do. kept =. kept , <s end.
    end.
  end.
  joined =. ' ' JoinWith kept
  tidx =. I. joined = (9{a.)
  if. 0 < #tidx do. joined =. (0{' ') tidx } joined end.
  cidx =. I. joined = (13{a.)
  if. 0 < #cidx do. joined =. (0{' ') cidx } joined end.
  parts =. ' ' SplitOn joined
  ptok =: ((#&> parts) > 0) # parts
  ppos =: 0
)

NumTok=: 3 : 0
  t =. y
  out =. ''
  prev =. ' '
  for_c. t do.
    cc =. c
    if. (cc = '-') *. (prev e. 'eE') do. cc =. '_' end.
    out =. out , cc
    prev =. cc
  end.
  ". out
)

ReadMat=: 3 : 0
  r =. ". NextTok ''
  c =. ". NextTok ''
  vals =. 0$0
  for_i. i. r*c do.
    vals =. vals , NumTok (NextTok '')
  end.
  (r,c) $ vals
)

ParseRun=: 3 : 0
  kw =. NextTok ''
  name =. NextTok ''
  op =. NextTok ''
  status =. NextTok ''
  tol =. 1e_9
  scalar =. 0
  while. (ppos < #ptok) *. (1 e. ((> ppos { ptok) = '=')) do.
    tok =. NextTok ''
    eqpos =. 0 { I. tok = '='
    prefix =. eqpos {. tok
    value =. (eqpos+1) }. tok
    if. prefix -: 'tol' do. tol =. NumTok value end.
    if. prefix -: 'scalar' do. scalar =. NumTok value end.
  end.
  u1 =. NextTok ''
  a =. ReadMat ''
  b =. ''
  exp =. ''
  if. (op -: 'add') +. (op -: 'sub') +. (op -: 'mul') do.
    u2 =. NextTok ''
    b =. ReadMat ''
  end.
  if. status -: 'ok' do.
    u3 =. NextTok ''
    exp =. ReadMat ''
  end.
  u4 =. NextTok ''
  gtotal =: gtotal + 1
  ok =. 0
  try.
    astr =. Format a
    if. op -: 'scale' do.
      opline =. 'scale ' , (FmtNum scalar) , ' ' , astr
    elseif. (op -: 'add') +. (op -: 'sub') +. (op -: 'mul') do.
      opline =. op , ' ' , astr , ' ' , Format b
    else.
      opline =. op , ' ' , astr
    end.
    cmd =. 'printf ''%s'' ''' , opline , ''' > /tmp/eigen-j-case.txt; jconsole ' , mainpath , ' $(cat /tmp/eigen-j-case.txt) > /tmp/eigen-j-out.txt 2>/dev/null; echo EXIT:$? >> /tmp/eigen-j-out.txt'
    sink =. 2!:1 cmd
    out =. fread '/tmp/eigen-j-out.txt'
    olines =. (10{a.) SplitOn out
    last =. > _1 { olines
    code =. ". 5 }. last
    if. status -: 'error' do.
      ok =. code ~: 0
    else.
      if. code = 0 do.
        gotline =. > 0 { olines
        got =. ParseLiteral gotline
        if. ($got) -: $exp do.
          md =. >./ | , (got - exp)
          ok =. (md < tol) +. (md = tol)
        end.
      end.
    end.
  catch.
    ok =. 0
  end.
  if. ok do.
    smoutput 'ok ', name
  else.
    smoutput 'FAIL ', name
    gfails =: gfails + 1
  end.
)

MainTest=: 3 : 0
  if. 4 > #ARGV do. 2!:55]2 end.
  mainpath =: > 2{ARGV
  vpath =: > 3{ARGV
  Tokenize ''
  while. ppos < #ptok do.
    ParseRun ''
  end.
  smoutput 'SUMMARY total=' , (": gtotal) , ' pass=' , (": gtotal - gfails) , ' fail=' , (": gfails)
  2!:55] (gfails > 0)
)
MainTest ''
