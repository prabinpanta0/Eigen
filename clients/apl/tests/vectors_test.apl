⍝ vectors_test.apl — runs the shared vectors in tests/vectors.txt.
⍝ Needs eigen.apl loaded first. Invocation (from the Eigen repo root):
⍝   nix shell nixpkgs#gnuapl -c apl -s -f clients/apl/eigen.apl \
⍝       -f clients/apl/tests/vectors_test.apl -- tests/vectors.txt
⍝ Optional 2nd arg after '--': path to eigen.apl for the child
⍝ processes (default 'clients/apl/eigen.apl', relative to cwd).
⍝
⍝ Method: the file is tokenised (comment lines starting with '#'
⍝ skipped, whitespace token stream) and parsed into cases, then
⍝ each case is executed in a fresh child `apl` process:
⍝   (cat <eigen>; echo "⎕←Format ApplyOp (...)"; echo ')OFF') | apl -s 2>&1
⍝ A child is used per case because GNU APL 1.9 has no usable error
⍝ trap (no ⎕TRAP; the experimental :Trap keywords are not
⍝ implemented), so an expected DOMAIN ERROR cannot be caught
⍝ in-process without aborting the runner. The child output is
⍝ checked for 'ERROR' (error cases) or parsed with ParseLiteral
⍝ and compared numerically within tol (ok cases).
⍝ Prints one 'ok <name>' / 'FAIL <name>' line per case plus a
⍝ SUMMARY line. Exits 0 iff every case passed; otherwise the
⍝ script ends on an uncaught 1÷0 and GNU APL exits 2 at EOF.

∇SetupArgs;pos;argv
 pos←⎕ARG⍳⊂'--'
 argv←pos↓⎕ARG
 →(0<⍴argv)/h1
 →0
h1: VPATH←argv ElemAt 1
 →(2≤⍴argv)/h2
 →0
h2: EPATH←argv ElemAt 2
∇

∇R←HasTok
 R←PPOS≤⍴PTOK
∇

∇R←PeekTok
 ⍝ ∊ ravels single-char tokens (which ↑ returns as scalars) back
 ⍝ to 1-element character vectors so ≡'a' comparisons work.
 R←∊PTOK ElemAt PPOS
∇

∇R←NextTok;t
 t←∊PTOK ElemAt PPOS
 PPOS←PPOS+1
 R←t
∇

∇R←ReadMat;rr;cc;vals;i
 rr←NumTok NextTok
 cc←NumTok NextTok
 vals←⍬
 i←1
L1: →(i>rr×cc)/done
 vals←vals,NumTok NextTok
 i←i+1
 →L1
done: R←(rr,cc)⍴vals
∇

∇Tokenize;lines;acc;li;ln;p;keep;txt
 lines←⎕FIO[49] VPATH
 acc←⍬
 li←1
L1: →(li>⍴lines)/join
 ln←lines ElemAt li
 li←li+1
 keep←1
 p←⍸ln≠' '
 →(0=⍴p)/chk
 →(ln[p[1]]≠'#')/chk
 keep←0
chk: →(0=keep)/L1
 acc←acc,⊂ln
 acc←acc,⊂' '
 →L1
join: txt←∊acc
 PTOK←WsTok txt
 PPOS←1
∇

∇ParseCases;cases;name;op;status;tol;scalar;A;B;EXP;t;pk;u
 cases←⍬
Ltop: →(~HasTok)/fin
 t←NextTok
 →(t≡'case')/case1
 Z←Throw
 →0
case1: name←NextTok
 op←NextTok
 status←NextTok
 tol←1E¯9
 scalar←0
Lopt: pk←PeekTok
 ⍝ ∧/(∊pk)=∊'a' because ≡ fails on 1-char tokens in GNU APL
 ⍝ (ElemAt/↑ yields them as scalars, never ≡ a 1-vector).
 →(∧/(∊pk)=∊'a')/hava
 →((4↑pk)≡'tol=')/hastol
 →((7↑pk)≡'scalar=')/hasscalar
 Z←Throw
 →0
hastol: tol←NumTok 4↓NextTok
 →Lopt
hasscalar: scalar←NumTok 7↓NextTok
 →Lopt
hava: u←NextTok
 A←ReadMat
 B←⍬
 EXP←⍬
 →(~HasTok)/store
 →(∧/(∊PeekTok)=∊'b')/haveb
 →chkexp
haveb: u←NextTok
 B←ReadMat
chkexp: →(~HasTok)/store
 →(PeekTok≢'expect')/store
 u←NextTok
 EXP←ReadMat
store: u←NextTok
 cases←cases,⊂((⊂name),(⊂op),(⊂status),(⊂tol),(⊂scalar),(⊂A),(⊂B),(⊂EXP))
 →Ltop
fin: CASES←cases
∇

∇R←needle Contains hay;hl;nl2;i;hit
 hl←⍴hay
 nl2←⍴needle
 hit←0
 i←1
L1: →(i>(hl-nl2+1))/fin
 hit←hit∨(needle≡nl2↑(i-1)↓hay)
 i←i+1
 →L1
fin: R←hit
∇

∇R←RunChild cmd;h;data;chunk
⍝ Run cmd via popen, return its stdout (+stderr merged by caller)
⍝ as a character vector. The popen handle is deliberately not
⍝ closed: both ⎕FIO[25] (pclose) and ⎕FIO[4] (fclose) raise
⍝ DOMAIN ERROR on popen handles in GNU APL 1.9, and the leak is
⍝ reclaimed when this short-lived process exits.
 h←'r' ⎕FIO[24] cmd
 data←''
 ⍝ ⎕FIO[41] reads from the popen handle ([6] blocks indefinitely).
L1: chunk←5000 ⎕FIO[41] h
 →(0=⍴chunk)/fin
 data←data,chunk
 →L1
fin: R←⎕ucs data
∇

∇R←MatLit m;vals;parts;i;s;p;sr;sc
 vals←∊m
 parts←⍬
 i←1
L1: →(i>⍴vals)/done
 s←⍕vals[i]
 parts←parts,⊂s
 i←i+1
 →L1
done: sr←⍕1⊃⍴m
 sc←⍕2⊃⍴m
 R←'(',sr,' ',sc,'⍴',(' ' JoinOn parts),')'
∇

∇RunCases;idx;cs;name;op;status;tol;scalar;A;B;EXP;out;lines;threw;first;got;shapeok;df;mx;expr;cmd;alit;blit;sc;q;li;t;amp
 TOTAL←⍴CASES
 idx←1
L1: →(idx>TOTAL)/fin
 RUNS←RUNS+1
 cs←⊃CASES[idx]
 name←cs ElemAt 1
 op←cs ElemAt 2
 status←cs ElemAt 3
 tol←⊃cs[4]
 scalar←⊃cs[5]
 A←⊃cs[6]
 B←⊃cs[7]
 EXP←⊃cs[8]
 alit←MatLit A
 →(1=⍴⍴B)/nob
 blit←MatLit B
 →gocmd
nob: blit←'⍬'
gocmd: q←'''' 
 sc←⍕scalar
 expr←'PrintOut Format ApplyOp ((⊂',q,op,q,'),(⊂',alit,'),(⊂',blit,'),⊂',sc,')'
 amp←⊃⎕UCS 38
 cmd←'(cat ',EPATH,'; echo "',expr,'"; echo ',q,')OFF',q,') | apl -s 2>',amp,'1'
 out←RunChild cmd
 threw←'ERROR' Contains out
 lines←(⊃⎕UCS 10) SplitOn out
 →(status≡'error')/errcase
 →(threw)/fail
 ⍝ Child output may be chunk-printed over several lines; rejoin.
 first←''
 li←1
Lf: →(li>⍴lines)/havefirst
 first←first,lines ElemAt li
 li←li+1
 →Lf
havefirst: got←ParseLiteral first
 shapeok←(⍴got)≡⍴EXP
 →(~shapeok)/fail
 df←,|got-EXP
 mx←⌈/df
 →(mx≤tol)/pass
 →fail
errcase: →(threw)/pass
fail: FAILS←FAILS+1
 ⎕←'FAIL ',name
 →next
pass: ⎕←'ok ',name
next: idx←idx+1
 →L1
fin: ⎕←'SUMMARY total=',(⍕TOTAL),' pass=',(⍕TOTAL-FAILS),' fail=',(⍕FAILS)
∇

FAILS←0
RUNS←0
TOTAL←¯1
VPATH←'tests/vectors.txt'
EPATH←'clients/apl/eigen.apl'
SetupArgs
Tokenize
ParseCases
RunCases
(0=FAILS)∧(RUNS=TOTAL)/⍎')OFF'
1÷0
