# Runs the shared Eigen test vectors with plain gawk.
# Usage: gawk -f eigen.awk -f tests/vectors_test.awk -- tests/vectors.txt
# (run from clients/awk, or pass explicit paths)

function vt_next(    t) {
    if (VT_POS > VT_N) return ""
    return VT_TOKENS[VT_POS++]
}
function vt_peek() {
    if (VT_POS > VT_N) return ""
    return VT_TOKENS[VT_POS]
}
function vt_number(    t) {
    t = vt_next()
    if (t !~ /^[+-]?([0-9]+(\.[0-9]*)?|\.[0-9]+)([eE][+-]?[0-9]+)?$/) {
        print "error: bad number token in vectors file: " t > "/dev/stderr"; exit 1
    }
    return t + 0
}
function vt_read_matrix(m,    r, c, i, j) {
    r = vt_number(); c = vt_number()
    VT_R = r; VT_C = c
    for (i = 1; i <= r; i++)
        for (j = 1; j <= c; j++) m[i, j] = vt_number()
    return 1
}
function vt_close(got, gr, gc, expm, er, ec, tol,    i, j, v) {
    if (gr != er || gc != ec) return 0
    for (i = 1; i <= er; i++)
        for (j = 1; j <= ec; j++) {
            v = got[i, j]
            if (!eig_finite(v + 0)) return 0
            if (v - expm[i, j] > tol || expm[i, j] - v > tol) return 0
        }
    return 1
}
function vt_clear(m,    k) { for (k in m) delete m[k] }

BEGIN {
    # Args: drop program slot and leading "--"; first remaining is the path.
    path = ""
    for (i = 1; i < ARGC; i++) {
        if (ARGV[i] == "--") continue
        if (path == "") path = ARGV[i]
    }
    if (path == "") path = "../../tests/vectors.txt"
    VT_POS = 1; VT_N = 0
    while ((getline line < path) > 0) {
        t = line
        sub(/\r$/, "", t)
        if (t ~ /^[ \t]*#/) continue
        n = split(t, parts, /[ \t]+/)
        for (k = 1; k <= n; k++)
            if (parts[k] != "") VT_TOKENS[++VT_N] = parts[k]
    }
    close(path)

    passed = 0; failed = 0
    while (VT_POS <= VT_N) {
        kw = vt_next()
        if (kw != "case") { print "error: expected 'case', got '" kw "'" > "/dev/stderr"; exit 1 }
        name = vt_next(); op = vt_next(); status = vt_next()
        tol = 1e-9; scalar = 0; haveScalar = 0
        while ((p = vt_peek()) ~ /^[A-Za-z0-9_]+=/) {
            vt_next()
            eq = index(p, "=")
            kk = substr(p, 1, eq - 1); vv = substr(p, eq + 1) + 0
            if (kk == "tol") tol = vv
            else if (kk == "scalar") { scalar = vv; haveScalar = 1 }
        }
        if (vt_next() != "a") { print "error: expected 'a' in case " name > "/dev/stderr"; exit 1 }
        vt_clear(A); vt_read_matrix(A); ar = VT_R; ac = VT_C
        vt_clear(B); br = 0; bc = 0
        if (vt_peek() == "b") { vt_next(); vt_read_matrix(B); br = VT_R; bc = VT_C }
        vt_clear(EXP); er = 0; ec = 0
        if (vt_peek() == "expect") { vt_next(); vt_read_matrix(EXP); er = VT_R; ec = VT_C }
        if (vt_peek() == "end") vt_next()

        vt_clear(RES); rr = 0; rc = 0; okCall = 1; EIG_ERR = ""
        if (op == "add") { okCall = eig_add(A, ar, ac, B, br, bc, RES); rr = EIG_OR; rc = EIG_OC }
        else if (op == "sub") { okCall = eig_sub(A, ar, ac, B, br, bc, RES); rr = EIG_OR; rc = EIG_OC }
        else if (op == "mul") { okCall = eig_mul(A, ar, ac, B, br, bc, RES); rr = EIG_OR; rc = EIG_OC }
        else if (op == "scale") { okCall = eig_scale(A, ar, ac, scalar, RES); rr = EIG_OR; rc = EIG_OC }
        else if (op == "transpose") { okCall = eig_transpose(A, ar, ac, RES); rr = EIG_OR; rc = EIG_OC }
        else if (op == "det") {
            if (ar != ac) { okCall = 0 }
            else { okCall = eig_det(A, ar); if (okCall) { RES[1, 1] = EIG_DET; rr = 1; rc = 1 } }
        }
        else if (op == "inverse") {
            if (ar != ac) { okCall = 0 }
            else { okCall = eig_inverse(A, ar, RES); rr = EIG_OR; rc = EIG_OC }
        }
        else okCall = 0

        if (status == "error") caseOk = !okCall
        else if (status == "ok") caseOk = okCall && vt_close(RES, rr, rc, EXP, er, ec, tol)
        else caseOk = 0

        if (caseOk) { print "ok " name; passed++ }
        else { print "FAIL " name; failed++ }
    }
    print passed " passed, " failed " failed, " (passed + failed) " total"
    exit (failed > 0 ? 1 : 0)
}
