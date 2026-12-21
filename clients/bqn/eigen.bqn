# eigen.bqn — BQN matrix library (CBQN).
#
# Matrices are lists of row lists of numbers, e.g. ⟨⟨1,2⟩,⟨3,4⟩⟩.
# Literal format: rows separated by ';', entries by ',' ("1,2;3,4").
#
# This file is not run directly: concatenate it before a script that
# uses it, e.g.
#   cat clients/bqn/eigen.bqn clients/bqn/main.bqn > /tmp/eigen-main.bqn
#   bqn /tmp/eigen-main.bqn det "1,2;3,4"
# (CBQN has no multi-file load that keeps a shared scope; •Import
# returns a namespace whose functions come back with value role and
# cannot be applied directly, so concatenation is the honest idiom.)
#
# Names follow BQN convention (enforced by CBQN): Capitalized names
# are functions, lowercase names are values.
#
# Errors are deliberate primitive errors (an out-of-bounds pick;
# note 1÷0 is ∞ in BQN, not an error) raised through predicates,
# catchable with ⎊ at statement level. Dimension
# mismatches, non-square det/inverse and singular inverse
# (pivot/determinant magnitude <= 1E¯12, the cross-client contract)
# all throw.

# Check: throw unless 𝕩 is 1. Used as a statement; result discarded.
# Errors signal with ! so the message carries the contract's "error:"
# prefix (GNU-free BQN has no other portable stderr channel).
Check←{𝕩≡1 ? 0 ; ! "error: invalid shape or dimensions"}

Len←{⊑≢𝕩}
NRows←{⊑≢𝕩}
NCols←{⊑≢⊑𝕩}

Add←{
  a←𝕨
  b←𝕩
  Check (≢a)≡(≢b)
  Check (≢⊑a)≡(≢⊑b)
  a+b
}

Sub←{
  a←𝕨
  b←𝕩
  Check (≢a)≡(≢b)
  Check (≢⊑a)≡(≢⊑b)
  a-b
}

Transpose←{
  m←𝕩
  nr←⊑≢m
  nc←⊑≢⊑m
  {
    j←𝕩
    { j⊑(𝕩⊑m) }¨ ↕nr
  }¨ ↕nc
}

Mul←{
  a←𝕨
  b←𝕩
  Check (⊑≢⊑a)≡(⊑≢b)
  t←Transpose b
  {
    r←𝕩
    { +´ r×𝕩 }¨ t
  }¨ a
}

Scale←{
  Check (•Type 𝕨)≡1
  𝕨×𝕩
}

# --- Pivoted elimination core (shared by Det and Inverse) ---
# Globals mutated by GJStep: gAug (working rows), gN (size),
# gEps (scale-aware pivot tolerance), gSing (1 if singular),
# gDet (running determinant product, det mode), gMode (0=forward
# elimination for det, 1=Gauss-Jordan for inverse), gK (step).

gAug←⟨⟩
gN←0
gEps←0.0
gSing←0
gDet←1.0
gMode←0
gK←0

Abs1←{|𝕩}

PivotEps←{1E¯12 × (⌈´ ∾´ {Abs1¨𝕩}¨ 𝕩)}

ReplaceAt←{𝕤
  idx←0⊑𝕩
  val←1⊑𝕩
  xs←2⊑𝕩
  (idx↑xs)∾⟨val⟩∾((idx+1)↓xs)
}

SwapRowsList←{𝕤
  i←0⊑𝕩
  j←1⊑𝕩
  xs←2⊑𝕩
  ri←i⊑xs
  rj←j⊑xs
  tmp←ReplaceAt ⟨i,rj,xs⟩
  ReplaceAt ⟨j,ri,tmp⟩
}

GJStep←{𝕤
  kk←gK
  ((kk≥gN) ∨ (gSing≡1)) ◶ ⟨{𝕤
    colvals←{ Abs1 (kk⊑𝕩) }¨ (kk↓gAug)
    pivOff←⊑⌽⍋colvals
    pivRow←kk+pivOff
    best←pivOff⊑colvals
    (best≤gEps) ◶ ⟨{𝕤
      prow0←pivRow⊑gAug
      piv←kk⊑prow0
      gDet↩gDet×piv
      (pivRow≠kk) ◶ ⟨{𝕤
        0
      }, {𝕤
        gAug↩SwapRowsList ⟨kk,pivRow,gAug⟩
        gDet↩¯1×gDet
      }⟩ @
      prow←kk⊑gAug
      nrow←{𝕩÷piv}¨prow
      gAug↩ReplaceAt ⟨kk,nrow,gAug⟩
      gAug↩ {
        i←𝕩
        row←i⊑gAug
        doElim←(i≠kk) ∧ ((gMode≡1) ∨ (i>kk))
        doElim ◶ ⟨{𝕤
          row
        }, {𝕤
          row - ((kk⊑row) × nrow)
        }⟩ @
      }¨ ↕gN
      gK↩kk+1
      GJStep ⟨⟩
    }, {𝕤
      gSing↩1
      0
    }⟩ @
  }, {𝕤
    0
  }⟩ @
}

Det←{
  m←𝕩
  Check (⊑≢m)≡(⊑≢⊑m)
  gAug↩m
  gN↩⊑≢m
  gEps↩PivotEps m
  gMode↩0
  gSing↩0
  gDet↩1.0
  gK↩0
  GJStep ⟨⟩
  (gSing≡1) ◶ ⟨{𝕤
    gDet
  }, {𝕤
    0.0
  }⟩ @
}

Inverse←{
  m←𝕩
  Check (⊑≢m)≡(⊑≢⊑m)
  n←⊑≢m
  gAug↩ {
    i←𝕩
    (i⊑m)∾(i=↕n)
  }¨ ↕n
  gN↩n
  gEps↩PivotEps m
  gMode↩1
  gSing↩0
  gDet↩1.0
  gK↩0
  GJStep ⟨⟩
  (gSing≡1) ◶ ⟨{𝕤
    {(n↓𝕩)}¨gAug
  }, {𝕤
    ! "error: singular matrix"
  }⟩ @
}

# Index of first occurrence of 𝕨 in 𝕩, or ¯1.
FindFirst←{
  sep←𝕨
  s←𝕩
  ((⊑≢s)≡0) ◶ ⟨{𝕤
    ((⊑s)≡⊑sep) ◶ ⟨{𝕤
      r←sep FindFirst (1↓s)
      (r≡¯1) ◶ ⟨{𝕤
        1+r
      }, {𝕤
        ¯1
      }⟩ @
    }, {𝕤
      0
    }⟩ @
  }, {𝕤
    ¯1
  }⟩ @
}

SplitOn←{
  sep←𝕨
  s←𝕩
  i←sep FindFirst s
  (i≡¯1) ◶ ⟨{𝕤
    ⟨i↑s⟩ ∾ (sep SplitOn ((i+1)↓s))
  }, {𝕤
    ⟨s⟩
  }⟩ @
}

Chunk←{
  nc←𝕨
  vals←𝕩
  ((Len vals)≡0) ◶ ⟨{𝕤
    ⟨nc↑vals⟩ ∾ (nc Chunk (nc↓vals))
  }, {𝕤
    ⟨⟩
  }⟩ @
}

ParseLiteral←{
  s←𝕩
  Check (⊑≢s)>0
  rowStrs←';' SplitOn s
  rows←{ ',' SplitOn 𝕩 }¨ rowStrs
  numRows←{ •ParseFloat¨ 𝕩 }¨ rows
  nc←⊑≢⊑numRows
  Check ∧´ (Len¨ numRows) = nc
  numRows
}

NumStr←{
  x←𝕩
  (x≡0) ◶ ⟨{𝕤
    "" ∾ (∾´ { (𝕩≡'¯') ? "-" ; 𝕩 }¨ •Fmt x)
  }, {𝕤
    "0"
  }⟩ @
}

JoinSep←{
  sep←𝕨
  ps←𝕩
  ((⊑≢ps)≡0) ◶ ⟨{𝕤
    ((⊑≢ps)≡1) ◶ ⟨{𝕤
      (0⊑ps) ∾ sep ∾ (sep JoinSep (1↓ps))
    }, {𝕤
      0⊑ps
    }⟩ @
  }, {𝕤
    ""
  }⟩ @
}

Format←{
  m←𝕩
  rows←{ ',' JoinSep (NumStr¨ 𝕩) }¨ m
  ';' JoinSep rows
}

# Split text on whitespace (space/tab/CR/LF), dropping empty pieces.
WsTok←{
  clean←{ ((𝕩≡' ') ∨ (𝕩≡@+9) ∨ (𝕩≡@+10) ∨ (𝕩≡@+13)) ? ' ' ; 𝕩 }¨ 𝕩
  parts←' ' SplitOn clean
  ∾´ { (⊑≢𝕩)>0 ? ⟨𝕩⟩ ; ⟨⟩ }¨ parts
}
