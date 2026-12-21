# CLI: eigen <op> <a> [b]  -- invoked as: gawk -f eigen.awk -f main.awk -- <op> ...
# ops: add sub mul scale transpose det inverse; scale takes a scalar first.
# Matrices use the literal format "1,2;3,4" (rows ';', entries ',').

function eig_usage() {
    print "usage: eigen <op> <a> [b]" > "/dev/stderr"
    print "       eigen scale <scalar> <a>" > "/dev/stderr"
    print "ops: add sub mul scale transpose det inverse" > "/dev/stderr"
    exit 2
}

function eig_die() {
    print "error: " EIG_ERR > "/dev/stderr"
    exit 1
}

BEGIN {
    # ARGV[0] is the program name slot; user args start at 1. A literal "--"
    # inserted by the wrapper is still present as an arg in some gawk modes;
    # drop leading "--" tokens defensively.
    na = 0
    for (i = 1; i < ARGC; i++) {
        if (ARGV[i] == "--" && na == 0) continue
        args[++na] = ARGV[i]
    }
    if (na < 1) eig_usage()
    op = args[1]
    arity3 = (op == "add" || op == "sub" || op == "mul" || op == "scale")
    arity2 = (op == "transpose" || op == "det" || op == "inverse")
    if (arity3) { if (na != 3) eig_usage() }
    else if (arity2) { if (na != 2) eig_usage() }
    else eig_usage()

    EIG_ERR = ""
    if (op == "scale") {
        if (!eig_parse_number(args[2])) eig_die()
        if (!eig_parse(args[3], A)) eig_die()
        if (!eig_scale(A, EIG_PR, EIG_PC, EIG_NUM, OUT)) eig_die()
        if (!eig_format(OUT, EIG_OR, EIG_OC)) eig_die()
        print EIG_FMT
    } else if (op == "det") {
        if (!eig_parse(args[2], A)) eig_die()
        if (EIG_PR != EIG_PC) { EIG_ERR = "det requires a square matrix"; eig_die() }
        if (!eig_det(A, EIG_PR)) eig_die()
        if (!eig_finite(EIG_DET)) { EIG_ERR = "det result must be a finite number"; eig_die() }
        print eig_format_number(EIG_DET)
    } else if (op == "transpose") {
        if (!eig_parse(args[2], A)) eig_die()
        if (!eig_transpose(A, EIG_PR, EIG_PC, OUT)) eig_die()
        if (!eig_format(OUT, EIG_OR, EIG_OC)) eig_die()
        print EIG_FMT
    } else if (op == "inverse") {
        if (!eig_parse(args[2], A)) eig_die()
        if (EIG_PR != EIG_PC) { EIG_ERR = "inverse requires a square matrix"; eig_die() }
        if (!eig_inverse(A, EIG_PR, OUT)) eig_die()
        if (!eig_format(OUT, EIG_OR, EIG_OC)) eig_die()
        print EIG_FMT
    } else {
        if (!eig_parse(args[2], A)) eig_die()
        ar = EIG_PR; ac = EIG_PC
        if (!eig_parse(args[3], B)) eig_die()
        if (op == "add") ok = eig_add(A, ar, ac, B, EIG_PR, EIG_PC, OUT)
        else if (op == "sub") ok = eig_sub(A, ar, ac, B, EIG_PR, EIG_PC, OUT)
        else ok = eig_mul(A, ar, ac, B, EIG_PR, EIG_PC, OUT)
        if (!ok) eig_die()
        if (!eig_format(OUT, EIG_OR, EIG_OC)) eig_die()
        print EIG_FMT
    }
    exit 0
}
