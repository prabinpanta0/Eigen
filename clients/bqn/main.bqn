# main.bqn — CLI entry point. Concatenate after eigen.bqn:
#   cat clients/bqn/eigen.bqn clients/bqn/main.bqn > /tmp/eigen-main.bqn
#   bqn /tmp/eigen-main.bqn mul "1,2;3,4" "5,6;7,8"
#   bqn /tmp/eigen-main.bqn scale 2.5 "1,-2;0,4"
#   bqn /tmp/eigen-main.bqn det "1,2;3,4"
# Errors (dimension mismatch, non-square, singular) are caught at
# statement level, printed, and exit 1. Usage errors exit 2.

ScaleCli←{
  args←𝕩
  s←•ParseFloat (1⊑args)
  a←ParseLiteral (2⊑args)
  •Out Format (s Scale a)
}

BinaryCli←{
  args←𝕩
  op←0⊑args
  a←ParseLiteral (1⊑args)
  b←ParseLiteral (2⊑args)
  (op≡"add") ◶ ⟨{𝕤
    (op≡"sub") ◶ ⟨{𝕤
      (op≡"mul") ◶ ⟨{𝕤
        •Exit 2
      }, {𝕤
        •Out Format (a Mul b)
      }⟩ @
    }, {𝕤
      •Out Format (a Sub b)
    }⟩ @
  }, {𝕤
    •Out Format (a Add b)
  }⟩ @
}

UnaryCli←{
  args←𝕩
  op←0⊑args
  a←ParseLiteral (1⊑args)
  (op≡"transpose") ◶ ⟨{𝕤
    (op≡"det") ◶ ⟨{𝕤
      (op≡"inverse") ◶ ⟨{𝕤
        •Exit 2
      }, {𝕤
        •Out Format (Inverse a)
      }⟩ @
    }, {𝕤
      •Out NumStr (Det a)
    }⟩ @
  }, {𝕤
    •Out Format (Transpose a)
  }⟩ @
}

RunCli←{
  args←𝕩
  op←0⊑args
  ((Len args)≡2) ◶ ⟨{𝕤
    ((Len args)≡3) ◶ ⟨{𝕤
      •Exit 2
    }, {𝕤
      ((op≡"scale") ◶ ⟨{𝕤
        BinaryCli args
      }, {𝕤
        ScaleCli args
      }⟩ @)
    }⟩ @
  }, {𝕤
    UnaryCli args
  }⟩ @
}

(RunCli •args) ⎊ {
  •Show 𝕩
  ! "error: operation failed"
}
