# vectors_test.bqn — runs the shared vectors in tests/vectors.txt.
# Concatenate after eigen.bqn, like main.bqn:
#   cat clients/bqn/eigen.bqn clients/bqn/main.bqn > /tmp/eigen-main.bqn
#   cat clients/bqn/eigen.bqn clients/bqn/tests/vectors_test.bqn > /tmp/eigen-bqn-test.bqn
#   bqn /tmp/eigen-bqn-test.bqn /tmp/eigen-main.bqn tests/vectors.txt
# Arguments: <mainCombinedPath> <vectorsPath> (absolute paths:
# •FLines resolves relative paths against the concatenated script's
# own directory, which is wherever the temp file was written)
#
# Each case runs in a child bqn process via •SH (like the APL
# runner): expected errors are distinguished by exit code, and
# printed results are compared by parsing the child's stdout and
# comparing formatted forms. Prints ok/FAIL per case + SUMMARY;
# exits 1 if any case fails, 2 on usage errors.

ptok←⟨⟩
ppos←0
cases←⟨⟩
mainpath←""
vpath←""

PeekTok←{𝕤
  ppos⊑ptok
}

NextTok←{𝕤
  t←ppos⊑ptok
  ppos↩ppos+1
  t
}

ReadMat←{𝕤
  rr←•ParseFloat (ppos⊑ptok)
  nc←•ParseFloat ((ppos+1)⊑ptok)
  cnt←rr×nc
  vals←•ParseFloat¨ (cnt↑((ppos+2)↓ptok))
  ppos↩ppos+2+cnt
  nc Chunk vals
}

Tokenize←{𝕤
  lines←•FLines vpath
  kept←∾´ {
    ln←𝕩
    ((Len ln)≡0) ◶ ⟨{𝕤
      ((0⊑ln)≢'#') ◶ ⟨{𝕤
        ⟨⟩
      }, {𝕤
        ⟨ln⟩
      }⟩ @
    }, {𝕤
      ⟨⟩
    }⟩ @
  }¨ lines
  ptok↩WsTok (" " JoinSep kept)
  ppos↩0
}

tol←1E¯9
scalar←0

ParseOpts←{𝕤
  tok←PeekTok ⟨⟩
  ((4↑tok)≡"tol=") ◶ ⟨{𝕤
    ((7↑tok)≡"scalar=") ◶ ⟨{𝕤
      0
    }, {𝕤
      scalar↩•ParseFloat (7↓ NextTok ⟨⟩)
      ParseOpts ⟨⟩
    }⟩ @
  }, {𝕤
    tol↩•ParseFloat (4↓ NextTok ⟨⟩)
    ParseOpts ⟨⟩
  }⟩ @
}

ParseOne←{𝕤
  kw←NextTok ⟨⟩
  name←NextTok ⟨⟩
  op←NextTok ⟨⟩
  status←NextTok ⟨⟩
  tol↩1E¯9
  scalar↩0
  ParseOpts ⟨⟩
  u1←NextTok ⟨⟩
  a←ReadMat ⟨⟩
  hasB←(((op≡"add") ∨ (op≡"sub") ∨ (op≡"mul")) ∧ ((PeekTok ⟨⟩)≡"b"))
  b←hasB ◶ ⟨{𝕤
    ⟨⟩
  }, {𝕤
    u2←NextTok ⟨⟩
    ReadMat ⟨⟩
  }⟩ @
  exp←((status≡"ok") ∧ ((PeekTok ⟨⟩)≡"expect")) ◶ ⟨{𝕤
    ⟨⟩
  }, {𝕤
    u3←NextTok ⟨⟩
    ReadMat ⟨⟩
  }⟩ @
  u4←NextTok ⟨⟩
  cases↩cases∾⟨⟨name,op,status,tol,scalar,a,b,exp⟩⟩
}

ParseLoop←{𝕤
  ((ppos)≥(Len ptok)) ◶ ⟨{𝕤
    ParseOne ⟨⟩
    ParseLoop ⟨⟩
  }, {𝕤
    0
  }⟩ @
}

CompareOut←{
  out←0⊑𝕩
  exp←1⊑𝕩
  tol←2⊑𝕩
  lines←(@+10) SplitOn out
  got←ParseLiteral (0⊑lines)
  shapesOk←(((Len got)≡(Len exp)) ∧ ((Len (0⊑got))≡(Len (0⊑exp))))
  shapesOk ◶ ⟨{𝕤
    0
  }, {𝕤
    diffs←∾´ {
      i←𝕩
      |((i⊑got)-(i⊑exp))
    }¨ ↕(Len got)
    (⌈´diffs) ≤ tol
  }⟩ @
}

RunOne←{
  cs←𝕩⊑cases
  name←0⊑cs
  op←1⊑cs
  status←2⊑cs
  tol←3⊑cs
  scalar←4⊑cs
  a←5⊑cs
  b←6⊑cs
  exp←7⊑cs
  isBinary←(op≡"add") ∨ (op≡"sub") ∨ (op≡"mul")
  isScale←op≡"scale"
  childArgs←isScale ◶ ⟨{𝕤
    isBinary ◶ ⟨{𝕤
      ⟨"bqn", mainpath, op, Format a⟩
    }, {𝕤
      ⟨"bqn", mainpath, op, Format a, Format b⟩
    }⟩ @
  }, {𝕤
    ⟨"bqn", mainpath, "scale", NumStr scalar, Format a⟩
  }⟩ @
  res←•SH childArgs
  code←0⊑res
  out←1⊑res
  okFlag←(status≡"error") ◶ ⟨{𝕤
    ((code≡0) ◶ ⟨{𝕤
      0
    }, {𝕤
      CompareOut ⟨out,exp,tol⟩
    }⟩ @)
  }, {𝕤
    code≢0
  }⟩ @
  okFlag ◶ ⟨{𝕤
    "FAIL "∾name
  }, {𝕤
    "ok "∾name
  }⟩ @
}

((Len •args)<2) ◶ ⟨{𝕤
  0
}, {𝕤
  •Exit 2
}⟩ @
mainpath↩0⊑•args
vpath↩1⊑•args
Tokenize ⟨⟩
ParseLoop ⟨⟩
lines2←RunOne¨ ↕(Len cases)
{•Out 𝕩}¨ lines2
fails←(Len cases) - (+´ { (2↑𝕩)≡"ok" }¨ lines2)
•Out "SUMMARY total="∾(•Fmt (Len cases))∾" pass="∾(•Fmt ((Len cases)-fails))∾" fail="∾(•Fmt fails)
(fails≡0) ◶ ⟨{𝕤
  •Exit 1
}, {𝕤
  •Exit 0
}⟩ @
