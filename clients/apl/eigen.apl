⍝ eigen.apl — minimal dense matrix library for GNU APL 1.9
⍝
⍝ Matrices are ordinary numeric 2-D arrays (rows × cols).
⍝ Literal format (ParseLiteral / Format):
⍝   rows separated by ';', entries by ','     e.g.  '1,2;3,4'
⍝   empty string parses to a 0x0 matrix; Format of 0x0 is ''.
⍝
⍝ Dimension mismatches, non-square det/inverse and singular inverse
⍝ throw DOMAIN ERROR (⌹ itself throws DOMAIN ERROR on singular input;
⍝ shape checks use Throw below, which is a deliberate 1÷0).
⍝
⍝ Load with:  apl -s -f clients/apl/eigen.apl -f <script.apl>
⍝ Note: classic ∇ functions declare locals on the header line.

∇R←Throw
⍝ Always throws DOMAIN ERROR.
 R←1÷0
∇

∇R←V ElemAt i
⍝ Element i of nested vector V. Plain V[i] keeps the element
⍝ enclosed (a nested scalar for a string element) and ⊃ of a
⍝ 1-character string yields a scalar, so extract with ↑ (mix)
⍝ of the enclosed element instead: ↑V[i] is the plain element
⍝ (string or numeric row vector) at any length.
 R←↑V[i]
∇

∇R←sep SplitOn str;pos;n;i;start;acc;piece
⍝ Split character vector str on single character sep.
⍝ Returns a nested vector of character vectors (never empty:
⍝ splitting '' yields one empty piece).
⍝ Accumulators start from ⍬: in GNU APL a bare ⊂x is a nested
⍝ scalar (0-d), which cannot be indexed.
 pos←⍸str=sep
 n←⍴pos
 acc←⍬
 →(0=n)/nopos
 piece←(pos[1]-1)↑str
 acc←acc,⊂piece
 start←pos[1]+1
 i←2
L1: →(i>n)/tail
 piece←(pos[i]-start)↑(start-1)↓str
 acc←acc,⊂piece
 start←pos[i]+1
 i←i+1
 →L1
tail: piece←(start-1)↓str
 acc←acc,⊂piece
 →done
nopos: acc←acc,⊂str
done: R←acc
∇

∇R←sep JoinOn parts;n;i;acc
⍝ Join nested vector of strings with sep (character or string).
 n←⍴parts
 →(0=n)/empty
 acc←parts ElemAt 1
 i←2
L1: →(i>n)/done
 acc←acc,sep,parts ElemAt i
 i←i+1
 →L1
done: R←acc
 →0
empty: R←''
∇

∇R←NumTok tok;p
⍝ Convert a numeric token (ASCII '-' and 'e'/'E' exponents allowed)
⍝ to a number:  '-7' → ¯7,  '1e-9' → 1E¯9,  '2.5' → 2.5.
⍝ tok may arrive enclosed (nested scalar) from ¨ over nested
⍝ vectors; ravel flattens enclosed/plain/scalar forms alike
⍝ to a plain character vector.
 tok←∊tok
 p←⍸tok='e'
 tok[p]←(⍴p)⍴'E'
 p←⍸tok='-'
 tok[p]←(⍴p)⍴'¯'
 R←⍎tok
∇

∇R←ParseLiteral str;parts;acc;nrow;ncol;i;cells;row
⍝ Parse '1,2;3,4' (rows ';', entries ',') into a numeric matrix.
⍝ Empty rows (e.g. a trailing ';') are skipped; '' → 0 0⍴0.
⍝ Ragged rows throw DOMAIN ERROR.
 →(0=⍴str)/empty
 parts←';' SplitOn str
 nrow←⍴parts
 acc←⍬
 i←1
Lrow: →(i>nrow)/done
 →(0=⍴parts ElemAt i)/nextrow
 cells←',' SplitOn parts ElemAt i
 row←NumTok¨cells
 acc←acc,⊂row
nextrow: i←i+1
 →Lrow
done: →(0=⍴acc)/empty
 nrow←⍴acc
 ncol←⍴acc ElemAt 1
 i←1
Lchk: →(i>nrow)/reshape
 →((⍴acc ElemAt i)=ncol)/okrow
 Z←Throw
 →0
okrow: i←i+1
 →Lchk
reshape: R←(nrow,ncol)⍴∊acc
 →0
empty: R←0 0⍴0
∇

∇R←Format m;nr;nc;i;j;acc;row;s;p
⍝ Format matrix m as '1,2;3,4' (rows ';', entries ',').
⍝ Numbers use ⍕ with '¯' written as ASCII '-'.
 nr←1⊃⍴m
 nc←2⊃⍴m
 acc←''
 i←1
Lrow: →(i>nr)/done
 row←''
 j←1
Lcol: →(j>nc)/rowdone
 s←⍕m[i;j]
 p←⍸s='¯'
 s[p]←(⍴p)⍴'-'
 →(j=1)/firstcol
 row←row,',',s
 →nextcol
firstcol: row←s
nextcol: j←j+1
 →Lcol
rowdone: →(i=1)/firstrow
 acc←acc,';',row
 →nextrow
firstrow: acc←row
nextrow: i←i+1
 →Lrow
done: R←acc
∇

∇R←WsTok txt;parts;acc;i;t;p
⍝ Split txt on whitespace (space, tab, CR, LF), drop empty pieces.
⍝ Returns a nested vector of strings.
 p←⍸txt=⊃⎕UCS 9
 txt[p]←(⍴p)⍴' '
 p←⍸txt=⊃⎕UCS 13
 txt[p]←(⍴p)⍴' '
 p←⍸txt=⊃⎕UCS 10
 txt[p]←(⍴p)⍴' '
 parts←' ' SplitOn txt
 acc←⍬
 i←1
L1: →(i>⍴parts)/done
 t←parts ElemAt i
 →(0=⍴t)/next
 acc←acc,⊂t
next: i←i+1
 →L1
done: R←acc
∇

∇R←A Add B
⍝ Matrix addition; shapes must agree.
 →((⍴A)≡⍴B)/ok
 Z←Throw
 →0
ok: R←A+B
∇

∇R←A Sub B
⍝ Matrix subtraction; shapes must agree.
 →((⍴A)≡⍴B)/ok
 Z←Throw
 →0
ok: R←A-B
∇

∇R←A Mul B
⍝ Matrix multiplication; cols(A) must equal rows(B).
 →((2⊃⍴A)=1⊃⍴B)/ok
 Z←Throw
 →0
ok: R←A+.×B
∇

∇R←s Scale m
⍝ Multiply every entry of m by scalar s.
 →(0=⍴⍴s)/ok
 Z←Throw
 →0
ok: R←s×m
∇

∇R←Transpose m
 R←⍉m
∇

∇R←Det m;n;w;k;p;i;best;mx;piv;f;sign;d;rowk;smax;eps
⍝ Determinant as a 1x1 matrix, by Gaussian elimination with
⍝ partial pivoting. m must be square; singular m gives 0.
 →((1⊃⍴m)=(2⊃⍴m))/square
 Z←Throw
 →0
square: n←1⊃⍴m
 →(0=n)/none
 →(1<n)/big
 d←m[1;1]
 sign←1
 →fin
big: smax←⌈/∊|m
 eps←1E¯12×smax
 w←m+0.0
 sign←1
 d←1
 k←1
Lk: →(k>n)/fin
 best←k
 mx←|w[k;k]
 p←k+1
Lpiv: →(p>n)/dopiv
 →(|w[p;k]>mx)/newbest
 →nextp
newbest: mx←|w[p;k]
 best←p
nextp: p←p+1
 →Lpiv
dopiv: →(mx≤eps)/zero
 →(best=k)/noswap
 rowk←w[k;]
 w[k;]←w[best;]
 w[best;]←rowk
 sign←-sign
noswap: piv←w[k;k]
 d←d×piv
 i←k+1
Lelim: →(i>n)/nextk
 f←w[i;k]÷piv
 w[i;]←w[i;]-f×w[k;]
 i←i+1
 →Lelim
nextk: k←k+1
 →Lk
zero: R←1 1⍴0
 →0
none: d←1
 sign←1
fin: R←1 1⍴(sign×d)
∇

∇R←Inverse m
⍝ Matrix inverse via ⌹. m must be square (checked here);
⍝ singular m makes ⌹ itself throw DOMAIN ERROR.
 →((1⊃⍴m)=(2⊃⍴m))/ok
 Z←Throw
 →0
ok: R←⌹m
∇

∇PrintOut str;rest;win;seps;last;piece
 ⍝ Print str without GNU APL's display wrapping splitting a number
 ⍝ across lines: emit <=60-char chunks cut at ','/';' boundaries.
 rest←str
L1: →(60≥⍴rest)/lastline
 win←60↑rest
 seps←⍸win∈',;'
 →(0=⍴seps)/hardcut
 last←seps[⍴seps]
 piece←last↑rest
 ⎕←piece
 rest←last↓rest
 →L1
hardcut: ⎕←60↑rest
 rest←60↓rest
 →L1
lastline: ⎕←rest
∇

∇R←ApplyOp X;op;a;b;s
⍝ Dispatch helper shared by main.apl and tests/vectors_test.apl.
⍝ X is a nested vector:  (op A B scalar)
⍝   op     one of 'add' 'sub' 'mul' 'scale' 'transpose' 'det' 'inverse'
⍝   A      matrix operand
⍝   B      second matrix (add/sub/mul), else ⍬
⍝   scalar numeric scalar (scale), else 0
 op←X ElemAt 1
 a←⊃X[2]
 b←⊃X[3]
 s←⊃X[4]
 →(op≡'add')/ladd
 →(op≡'sub')/lsub
 →(op≡'mul')/lmul
 →(op≡'scale')/lscale
 →(op≡'transpose')/ltranspose
 →(op≡'det')/ldet
 →(op≡'inverse')/linverse
 Z←Throw
 →0
ladd: R←a Add b
 →0
lsub: R←a Sub b
 →0
lmul: R←a Mul b
 →0
lscale: R←s Scale a
 →0
ltranspose: R←Transpose a
 →0
ldet: R←Det a
 →0
linverse: R←Inverse a
∇
