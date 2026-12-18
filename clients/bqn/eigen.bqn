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
Check←{𝕩≡1 ? 0 ; 99⊑⟨1⟩}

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

# Remove row 𝕨 and column 𝕩... (DelRow: remove row 𝕨 from matrix 𝕩)
DelRow←{
  i←𝕨
  m←𝕩
  (i↑m)∾((i+1)↓m)
}

DelCol←{
  j←𝕨
  m←𝕩
  { (j↑𝕩)∾((j+1)↓𝕩) }¨ m
}

# 𝕩 is ⟨matrix, row, col⟩; result is the minor deleting row/col.
Minor←{
  m←0⊑𝕩
  i←1⊑𝕩
  j←2⊑𝕩
  j DelCol (i DelRow m)
}

Det←{
  m←𝕩
  Check (⊑≢m)≡(⊑≢⊑m)
  n←⊑≢m
  r0←0⊑m
  (n≡1) ◶ ⟨{𝕤
    +´ {
      j←𝕩
      (¯1⋆j) × (j⊑r0) × Det (Minor ⟨m,0,j⟩)
    }¨ ↕n
  }, {𝕤
    0⊑r0
  }⟩ @
}

Cofactor←{
  m←𝕩
  nr←⊑≢m
  nc←⊑≢⊑m
  {
    i←𝕩
    {
      j←𝕩
      (¯1⋆(i+j)) × Det (Minor ⟨m,i,j⟩)
    }¨ ↕nc
  }¨ ↕nr
}

Inverse←{
  m←𝕩
  Check (⊑≢m)≡(⊑≢⊑m)
  d←Det m
  mx←⌈´ ∾´ {|𝕩}¨ m
  n←⊑≢m
  ad←|d
  Check ad > (1E¯12 × (mx ⋆ n))
  (1÷d) × Transpose (Cofactor m)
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
