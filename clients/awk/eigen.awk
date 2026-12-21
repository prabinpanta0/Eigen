# Pure AWK (gawk) dense matrix library.
# Matrices are true multidimensional arrays m[i,j] (1-based); dimensions are
# passed alongside. Results go to caller-provided output arrays; det goes to
# global EIG_DET. Errors set EIG_ERR (string) and functions return 0.
# Literal format: rows ';', entries ',' e.g. "1,2;3,4".

BEGIN { EIG_PIVOT_REL_TOL = 1e-12 }

function eig_fail(msg) { EIG_ERR = msg; return 0 }

function eig_finite(v) {
    return (v == v) && ((v - v) == 0)
}

function eig_validate(m, r, c,    i, j) {
    if (r < 1 || c < 1) return eig_fail("matrix must be non-empty")
    for (i = 1; i <= r; i++)
        for (j = 1; j <= c; j++) {
            if (!((i SUBSEP j) in m)) return eig_fail("ragged matrix: missing entry")
            if (!eig_finite(m[i, j] + 0)) return eig_fail("matrix entry must be a finite number")
            m[i, j] = m[i, j] + 0.0
        }
    return 1
}

function eig_add(a, ar, ac, b, br, bc, out,    i, j) {
    if (!eig_validate(a, ar, ac)) return 0
    if (!eig_validate(b, br, bc)) return 0
    if (ar != br || ac != bc) return eig_fail("dimension mismatch in add: " ar "x" ac " vs " br "x" bc)
    for (i = 1; i <= ar; i++)
        for (j = 1; j <= ac; j++) out[i, j] = a[i, j] + b[i, j]
    EIG_OR = ar; EIG_OC = ac
    return 1
}

function eig_sub(a, ar, ac, b, br, bc, out,    i, j) {
    if (!eig_validate(a, ar, ac)) return 0
    if (!eig_validate(b, br, bc)) return 0
    if (ar != br || ac != bc) return eig_fail("dimension mismatch in sub: " ar "x" ac " vs " br "x" bc)
    for (i = 1; i <= ar; i++)
        for (j = 1; j <= ac; j++) out[i, j] = a[i, j] - b[i, j]
    EIG_OR = ar; EIG_OC = ac
    return 1
}

function eig_mul(a, ar, ac, b, br, bc, out,    i, j, k, s) {
    if (!eig_validate(a, ar, ac)) return 0
    if (!eig_validate(b, br, bc)) return 0
    if (ac != br) return eig_fail("dimension mismatch in mul: " ar "x" ac " vs " br "x" bc)
    for (i = 1; i <= ar; i++)
        for (j = 1; j <= bc; j++) {
            s = 0
            for (k = 1; k <= ac; k++) s += a[i, k] * b[k, j]
            out[i, j] = s
        }
    EIG_OR = ar; EIG_OC = bc
    return 1
}

function eig_scale(a, ar, ac, s, out,    i, j) {
    if (!eig_validate(a, ar, ac)) return 0
    if (!eig_finite(s + 0)) return eig_fail("scalar must be a finite number")
    for (i = 1; i <= ar; i++)
        for (j = 1; j <= ac; j++) out[i, j] = a[i, j] * s
    EIG_OR = ar; EIG_OC = ac
    return 1
}

function eig_transpose(a, ar, ac, out,    i, j) {
    if (!eig_validate(a, ar, ac)) return 0
    for (i = 1; i <= ar; i++)
        for (j = 1; j <= ac; j++) out[j, i] = a[i, j]
    EIG_OR = ac; EIG_OC = ar
    return 1
}

function eig_pivot_eps(m, r, c,    i, j, scale, v) {
    scale = 0
    for (i = 1; i <= r; i++)
        for (j = 1; j <= c; j++) {
            v = m[i, j]; if (v < 0) v = -v
            if (v > scale) scale = v
        }
    return EIG_PIVOT_REL_TOL * scale
}

# Determinant via Gaussian elimination with partial pivoting (on a copy w[]).
function eig_det(m, n,    eps, i, j, k, col, pivrow, best, v, tmp, piv, factor, result) {
    if (!eig_validate(m, n, n)) {
        # validate with square assumption fails for non-square via caller check below
        return 0
    }
    eps = eig_pivot_eps(m, n, n)
    for (i = 1; i <= n; i++)
        for (j = 1; j <= n; j++) w[i, j] = m[i, j]
    result = 1
    for (col = 1; col <= n; col++) {
        pivrow = col; best = w[col, col]; if (best < 0) best = -best
        for (i = col + 1; i <= n; i++) {
            v = w[i, col]; if (v < 0) v = -v
            if (v > best) { best = v; pivrow = i }
        }
        if (best <= eps) { EIG_DET = 0; return 1 }
        if (pivrow != col) {
            for (j = 1; j <= n; j++) { tmp = w[col, j]; w[col, j] = w[pivrow, j]; w[pivrow, j] = tmp }
            result = -result
        }
        piv = w[col, col]
        result *= piv
        for (i = col + 1; i <= n; i++) {
            factor = w[i, col] / piv
            if (factor != 0)
                for (j = col; j <= n; j++) w[i, j] -= factor * w[col, j]
        }
    }
    if (!eig_finite(result)) return eig_fail("det result must be a finite number")
    EIG_DET = result
    return 1
}

function eig_inverse(m, n, out,    eps, aug, i, j, col, pivrow, best, v, tmp, piv, factor, r, c2) {
    if (!eig_validate(m, n, n)) return 0
    eps = eig_pivot_eps(m, n, n)
    c2 = 2 * n
    for (i = 1; i <= n; i++) {
        for (j = 1; j <= n; j++) aug[i, j] = m[i, j]
        for (j = 1; j <= n; j++) aug[i, n + j] = (i == j) ? 1 : 0
    }
    for (col = 1; col <= n; col++) {
        pivrow = col; best = aug[col, col]; if (best < 0) best = -best
        for (i = col + 1; i <= n; i++) {
            v = aug[i, col]; if (v < 0) v = -v
            if (v > best) { best = v; pivrow = i }
        }
        if (best <= eps) return eig_fail("singular matrix: no inverse exists")
        if (pivrow != col)
            for (j = 1; j <= c2; j++) { tmp = aug[col, j]; aug[col, j] = aug[pivrow, j]; aug[pivrow, j] = tmp }
        piv = aug[col, col]
        for (j = 1; j <= c2; j++) aug[col, j] /= piv
        for (r = 1; r <= n; r++) {
            if (r != col) {
                factor = aug[r, col]
                if (factor != 0)
                    for (j = 1; j <= c2; j++) aug[r, j] -= factor * aug[col, j]
            }
        }
    }
    for (i = 1; i <= n; i++)
        for (j = 1; j <= n; j++) out[i, j] = aug[i, n + j]
    EIG_OR = n; EIG_OC = n
    return 1
}

function eig_format_number(v,    s) {
    if (!eig_finite(v + 0)) { EIG_ERR = "value to format must be a finite number"; return "" }
    if (v == 0) return "0"
    s = sprintf("%.12g", v)
    return s
}

# Result string in EIG_FMT.
function eig_format(m, r, c,    i, j, row) {
    if (!eig_validate(m, r, c)) return 0
    EIG_FMT = ""
    for (i = 1; i <= r; i++) {
        row = ""
        for (j = 1; j <= c; j++) {
            if (j > 1) row = row ","
            row = row eig_format_number(m[i, j])
            if (EIG_ERR != "") return 0
        }
        if (i > 1) EIG_FMT = EIG_FMT ";"
        EIG_FMT = EIG_FMT row
    }
    return 1
}

# Split preserving empty fields into arr[1..n]; returns n.
function eig_split(s, sep, arr,    n, parts, i) {
    n = split(s, parts, sep)
    # gawk split with a string separator treats it as regex; ';' and ',' are literal-safe.
    for (i = 1; i <= n; i++) arr[i] = parts[i]
    return n
}

function eig_trim(s) {
    sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s)
    return s
}

# Parse literal into m; sets EIG_PR/EIG_PC. Returns 1 ok / 0 error.
function eig_parse(s, m,    rows, nr, i, j, cols, nc, row, tok, v) {
    s = eig_trim(s)
    if (s == "") return eig_fail("empty matrix literal")
    if (substr(s, 1, 1) == "[") {
        if (substr(s, length(s), 1) != "]") return eig_fail("malformed bracketed matrix literal")
        s = eig_trim(substr(s, 2, length(s) - 2))
        if (substr(s, 1, 1) == "[") {
            # [[..],[..]] : strip inner brackets, turn "],[" into ';'
            gsub(/\][ \t]*,[ \t]*\[/, ";", s)
            sub(/^\[/, "", s); sub(/\]$/, "", s)
            if (s ~ /[\[\]]/) return eig_fail("malformed bracketed matrix literal")
        } else if (s ~ /[\[\]]/) return eig_fail("malformed bracketed matrix literal")
    } else if (s ~ /[\[\]]/) return eig_fail("malformed matrix literal")
    nr = eig_split(s, ";", rows)
    if (nr < 1) return eig_fail("empty matrix literal")
    EIG_PR = nr
    for (i = 1; i <= nr; i++) {
        row = eig_trim(rows[i])
        if (row == "") return eig_fail("empty row in matrix literal")
        nc = eig_split(row, ",", cols)
        if (i == 1) EIG_PC = nc
        else if (nc != EIG_PC) return eig_fail("ragged matrix: rows have different lengths")
        for (j = 1; j <= nc; j++) {
            tok = eig_trim(cols[j])
            if (tok == "") return eig_fail("empty entry in matrix literal")
            if (tok !~ /^[+-]?([0-9]+(\.[0-9]*)?|\.[0-9]+)([eE][+-]?[0-9]+)?$/) {
                return eig_fail("bad number '" tok "' in matrix literal")
            }
            v = tok + 0
            if (!eig_finite(v)) return eig_fail("bad number '" tok "' in matrix literal")
            m[i, j] = v
        }
    }
    return 1
}

function eig_parse_number(tok,    t) {
    t = eig_trim(tok)
    if (t !~ /^[+-]?([0-9]+(\.[0-9]*)?|\.[0-9]+)([eE][+-]?[0-9]+)?$/) return eig_fail("bad number '" tok "'")
    EIG_NUM = t + 0
    if (!eig_finite(EIG_NUM)) return eig_fail("bad number '" tok "'")
    return 1
}
