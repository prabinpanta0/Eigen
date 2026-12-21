NB. main.ijs -- J CLI entry point. Concatenate after eigen.ijs:
NB.   cat clients/j/eigen.ijs clients/j/main.ijs > /tmp/eigen-j-main.ijs
NB.   jconsole /tmp/eigen-j-main.ijs det "1,2;3,4"
NB.   jconsole /tmp/eigen-j-main.ijs scale 2.5 "1,-2;0,4"
NB. Errors print "error: ..." to stderr and exit 1 (via 2!:55,
NB. after the message is written unbuffered with 1!:2).
NB. Usage errors exit 2.

Usage=: 3 : 0
  smoutput 'usage: eigen <add|sub|mul|transpose|det|inverse> <a> [b]'
  smoutput '       eigen scale <scalar> <a>'
  smoutput 'matrices look like 1,2;3,4'
  2!:55]2
)

RunCli=: 3 : 0
  args =. 2}.ARGV
  if. 2 > #args do. Usage '' end.
  op =. >0{args
  if. op -: 'scale' do.
    if. 3 ~: #args do. Usage '' end.
    s =. ". (>1{args)
    ChkFinite s
    a =. ParseLiteral (>2{args)
    smoutput Format (s Scale a)
    return.
  end.
  if. op -: 'det' do.
    if. 2 ~: #args do. Usage '' end.
    smoutput FmtNum Det ParseLiteral (>1{args)
    return.
  end.
  if. op -: 'transpose' do.
    if. 2 ~: #args do. Usage '' end.
    smoutput Format Transpose ParseLiteral (>1{args)
    return.
  end.
  if. op -: 'inverse' do.
    if. 2 ~: #args do. Usage '' end.
    smoutput Format Inverse ParseLiteral (>1{args)
    return.
  end.
  if. op -: 'add' do.
    if. 3 ~: #args do. Usage '' end.
    smoutput Format ((ParseLiteral (>1{args)) Add (ParseLiteral (>2{args)))
    return.
  end.
  if. op -: 'sub' do.
    if. 3 ~: #args do. Usage '' end.
    smoutput Format ((ParseLiteral (>1{args)) Sub (ParseLiteral (>2{args)))
    return.
  end.
  if. op -: 'mul' do.
    if. 3 ~: #args do. Usage '' end.
    smoutput Format ((ParseLiteral (>1{args)) Mul (ParseLiteral (>2{args)))
    return.
  end.
  smoutput 'error: unknown op ''', op, ''''
  Usage ''
)

MainEntry=: 3 : 0
  try.
    RunCli ''
  catch.
    ('error: operation failed' , LF) 1!:2 <'/dev/stderr'
    2!:55]1
  end.
)
MainEntry ''
