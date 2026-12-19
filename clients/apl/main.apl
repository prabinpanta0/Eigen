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
⍝ Errors (dimension mismatch, non-square, singular inverse, bad
⍝ literals) throw DOMAIN ERROR, print the APL error to stderr and
⍝ exit nonzero (2, from end-of-input after the uncaught error).
⍝ In stdin mode the first erroring line aborts the run.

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
go1: res←ApplyOp ((⊂t),(⊂a),(⊂b),⊂0)
 PrintOut Format res
 →Lline
sc1: s←NumTok toks ElemAt 2
 a←ParseLiteral toks ElemAt 3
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
go2: res←ApplyOp ((⊂op),(⊂a),(⊂b),⊂0)
 PrintOut Format res
 →done
sc2: s←NumTok argv ElemAt 2
 a←ParseLiteral argv ElemAt 3
 res←ApplyOp ((⊂op),(⊂a),(⊂⍬),⊂s)
 PrintOut Format res
done: ⍎')OFF'
∇

Main0
