⍝ main.apl — command-line entry point (needs eigen.apl loaded first).
⍝
⍝ Invocation (from the Eigen repo root):
⍝   apl -s -f clients/apl/eigen.apl -f clients/apl/main.apl -- <op> <args...>
⍝ with GNU APL on PATH, e.g. via:
⍝   nix shell nixpkgs#gnuapl -c apl -s -f clients/apl/eigen.apl \
⍝       -f clients/apl/main.apl -- add '1,2;3,4' '5,6;7,8'
⍝
⍝ Modes:
⍝   argv mode (args after '--'):
⍝     add|sub|mul   <a> <b>
⍝     scale         <scalar> <a>
⍝     transpose|det|inverse  <a>
⍝     <a>/<b> are literals: rows ';', entries ',' (e.g. '1,2;3,4')
⍝     prints Format(result) on stdout, exits 0 (via ⍎')OFF').
⍝   stdin mode (no args after '--'):
⍝     one operation per line:  op a [b]      (scale: op scalar a)
⍝     prints one Format(result) line per input line; blank lines skipped.
⍝ Errors (dimension mismatch, non-square, singular inverse) are
⍝ pre-validated in main.apl and reported as 'error: ...' on stderr
⍝ with exit 1 (GNU APL has no usable error trap, so Fail does the
⍝ work an uncaught DOMAIN ERROR used to do, but to contract).
⍝ Malformed literals still throw DOMAIN ERROR (exit 2).
⍝ In stdin mode the first erroring line aborts the run.

∇Fail msg
⍝ Write msg to stderr and exit 1.
 n←msg ⎕FIO[42] 2
 ⍎')OFF 1'
∇

∇Validate X;op;a;b;s;d
⍝ Contract pre-checks before ApplyOp. Expected errors (dimension
⍝ mismatch, non-square det/inverse, singular inverse, unknown op)
⍝ are detected here and reported via Fail; ApplyOp itself still
⍝ Throws for the test harness, which needs DOMAIN ERROR.
 op←X ElemAt 1
 a←⊃X[2]
 b←⊃X[3]
 s←⊃X[4]
 →(op≡'add')/vshape
 →(op≡'sub')/vshape
 →(op≡'mul')/vmul
 →(op≡'scale')/vok
 →(op≡'transpose')/vok
 →(op≡'det')/vsq
 →(op≡'inverse')/vinv
 Fail 'error: unknown operation'
 →0
vshape: →((⍴a)≡⍴b)/vok
 Fail 'error: dimension mismatch'
 →0
vmul: →((2⊃⍴a)=1⊃⍴b)/vok
 Fail 'error: dimension mismatch'
 →0
vsq: →((1⊃⍴a)=(2⊃⍴a))/vok
 Fail 'error: matrix must be square'
 →0
vinv: →((1⊃⍴a)=(2⊃⍴a))/vsing
 Fail 'error: matrix must be square'
 →0
vsing: d←1⊃,Det a
 →(d≠0)/vok
 Fail 'error: singular matrix'
 →0
vok:
∇

∇Main0;args;pos;argv;op;a;b;s;res;data;chunk;txt;lines;li;toks;t

 args←⎕ARG
 pos←args⍳⊂'--'
 argv←pos↓args
 →(0<⍴argv)/argvMode
⍝ ---- stdin mode: read all of fd 0 ----
 data←''
Lrd: chunk←9000 ⎕FIO[41] 0
 →(0=⍴chunk)/haveData
 data←data,chunk
 →Lrd
haveData: txt←⎕ucs data
 lines←(⊃⎕UCS 10) SplitOn txt
 li←1
Lline: →(li>⍴lines)/done
 toks←WsTok lines ElemAt li
 li←li+1
 →(0=⍴toks)/Lline
 t←toks ElemAt 1
 →(t≡'scale')/sc1
 a←ParseLiteral toks ElemAt 2
 b←⍬
 →(3≤⍴toks)/hb1
 →go1
hb1: b←ParseLiteral toks ElemAt 3
go1: Validate ((⊂t),(⊂a),(⊂b),⊂0)
 res←ApplyOp ((⊂t),(⊂a),(⊂b),⊂0)
 PrintOut Format res
 →Lline
sc1: s←NumTok toks ElemAt 2
 a←ParseLiteral toks ElemAt 3
 Validate ((⊂t),(⊂a),(⊂⍬),⊂s)
 res←ApplyOp ((⊂t),(⊂a),(⊂⍬),⊂s)
 PrintOut Format res
 →Lline
⍝ ---- argv mode ----
argvMode: op←argv ElemAt 1
 →(op≡'scale')/sc2
 a←ParseLiteral argv ElemAt 2
 b←⍬
 →(3≤⍴argv)/hb2
 →go2
hb2: b←ParseLiteral argv ElemAt 3
go2: Validate ((⊂op),(⊂a),(⊂b),⊂0)
 res←ApplyOp ((⊂op),(⊂a),(⊂b),⊂0)
 PrintOut Format res
 →done
sc2: s←NumTok argv ElemAt 2
 a←ParseLiteral argv ElemAt 3
 Validate ((⊂op),(⊂a),(⊂⍬),⊂s)
 res←ApplyOp ((⊂op),(⊂a),(⊂⍬),⊂s)
 PrintOut Format res
done: ⍎')OFF'
∇

Main0
