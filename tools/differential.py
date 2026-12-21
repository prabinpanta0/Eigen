#!/usr/bin/env python3
"""Differential tester: run every Eigen client on the same inputs
(the 30 shared vectors plus generated cases) and report who disagrees
with a reference implementation.

Usage (from the repo root, inside `nix develop` or with nix on PATH):
    python3 tools/differential.py [--seed N] [--cases N] [--clients a,b,c]

Client binaries are built with `nix build .#eigen-<lang>` into a cache
directory (default: $TMPDIR/eigen-differential-pkgs) on first use.
The C++ engine is represented by the Java CLI (FFM over libmatcalc).
Exits 1 if any client disagrees with the reference on any case.
"""
import argparse
import math
import os
import random
import subprocess
import sys

CLIENTS = [
    "java", "go", "rust", "python", "lua", "racket", "erlang", "elixir",
    "julia", "apl", "bqn", "fortran", "odin", "j", "prolog", "r",
    "octave", "cobol", "ruby", "perl", "php", "javascript", "guile", "tcl",
    "awk", "sbcl", "clojure", "janet", "chicken", "zig",
]

# ---------------- reference implementation ----------------

EPS_REL = 1e-12


def pivot_eps(m):
    return EPS_REL * max(abs(v) for row in m for v in row)


def gj_solve(a):
    """Gauss-Jordan inverse; returns None when singular by policy."""
    n = len(a)
    aug = [row[:] + [1.0 if i == j else 0.0 for j in range(n)]
           for i, row in enumerate(a)]
    eps = pivot_eps(a)
    for k in range(n):
        piv_row = max(range(k, n), key=lambda i: abs(aug[i][k]))
        if abs(aug[piv_row][k]) <= eps:
            return None
        aug[k], aug[piv_row] = aug[piv_row], aug[k]
        piv = aug[k][k]
        aug[k] = [v / piv for v in aug[k]]
        for i in range(n):
            if i != k and aug[i][k] != 0:
                f = aug[i][k]
                aug[i] = [x - f * y for x, y in zip(aug[i], aug[k])]
    return [row[n:] for row in aug]


def det_ref(m):
    n = len(m)
    w = [row[:] for row in m]
    eps = pivot_eps(m)
    det = 1.0
    for k in range(n):
        piv_row = max(range(k, n), key=lambda i: abs(w[i][k]))
        if abs(w[piv_row][k]) <= eps:
            return 0.0
        if piv_row != k:
            w[k], w[piv_row] = w[piv_row], w[k]
            det = -det
        piv = w[k][k]
        det *= piv
        for i in range(k + 1, n):
            f = w[i][k] / piv
            if f != 0:
                w[i] = [x - f * y if j >= k else x
                        for j, (x, y) in enumerate(zip(w[i], w[k]))]
    return det


def reference(op, a, b, scalar):
    """Returns (ok, matrix_or_None). a/b are lists of lists."""
    try:
        if op in ("add", "sub", "mul"):
            if len(a) != len(b) and op != "mul":
                return False, None
            if op == "add":
                if len(a[0]) != len(b[0]):
                    return False, None
                return True, [[x + y for x, y in zip(r1, r2)]
                              for r1, r2 in zip(a, b)]
            if op == "sub":
                if len(a[0]) != len(b[0]):
                    return False, None
                return True, [[x - y for x, y in zip(r1, r2)]
                              for r1, r2 in zip(a, b)]
            if len(a[0]) != len(b):
                return False, None
            return True, [[sum(a[i][k] * b[k][j] for k in range(len(b)))
                          for j in range(len(b[0]))] for i in range(len(a))]
        if op == "scale":
            return True, [[scalar * v for v in row] for row in a]
        if op == "transpose":
            return True, [list(r) for r in zip(*a)]
        if op == "det":
            if len(a) != len(a[0]):
                return False, None
            return True, [[det_ref(a)]]
        if op == "inverse":
            if len(a) != len(a[0]):
                return False, None
            inv = gj_solve(a)
            return (inv is not None), inv
    except Exception:
        return False, None
    return False, None


def fmt_num(v):
    if v == int(v) and abs(v) < 1e15:
        return str(int(v))
    return repr(float(v))


def literal(m):
    return ";".join(",".join(fmt_num(v) for v in row) for row in m)


def bracket(m):
    return "[" + ",".join(
        "[" + ",".join(fmt_num(v) for v in row) + "]" for row in m) + "]"


# ---------------- client invocation ----------------

def build_clients(wanted):
    cache = os.environ.get(
        "EIGEN_DIFF_CACHE",
        os.path.join(os.environ.get("TMPDIR", "/tmp"), "eigen-differential-pkgs"))
    os.makedirs(cache, exist_ok=True)
    bins = {}
    for name in wanted:
        link = os.path.join(cache, f"eigen-{name}")
        # Always run nix build: it is a no-op when the derivation is
        # unchanged, and it refreshes stale links after source edits.
        subprocess.run(
            ["nix", "build", f".#eigen-{name}", "-o", link],
            check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        bins[name] = os.path.join(link, "bin", "eigen")
    return bins


def run_client(name, binary, op, a, b, scalar):
    """Returns (is_error, matrix_or_None, note).

    note is "" for a clean run, otherwise a description of a contract
    violation (timeout, non-contract exit, garbage output) that must be
    reported as a disagreement regardless of the expected status.
    """
    if name == "python":
        la, lb = bracket(a), bracket(b) if b else None
        expr = {
            "add": f"{la}+{lb}", "sub": f"{la}-{lb}", "mul": f"{la}*{lb}",
            "scale": f"{fmt_num(scalar)}*{la}", "transpose": f"T({la})",
            "det": f"det({la})", "inverse": f"inv({la})",
        }[op]
        cmd = [binary, expr]
    elif op == "scale":
        cmd = [binary, "scale", fmt_num(scalar), literal(a)]
    elif op in ("add", "sub", "mul"):
        cmd = [binary, op, literal(a), literal(b)]
    else:
        cmd = [binary, op, literal(a)]
    try:
        p = subprocess.run(cmd, capture_output=True, text=True, timeout=60)
    except subprocess.TimeoutExpired:
        return True, None, "timeout after 60s"
    if p.returncode != 0:
        # Contract: errors exit 1 with an "error:" line on stderr.
        if p.returncode == 1 and "error:" in p.stderr:
            return True, None, ""
        return False, None, (f"non-contract failure: exit {p.returncode}, "
                             "stderr lacks 'error:' (want exit 1 + error:)")
    # Parse stdout numbers: separators ';' ',' or whitespace/newlines.
    text = p.stdout.replace(";", " ").replace(",", " ")
    try:
        vals = [float(t) for t in text.split()]
    except ValueError:
        return False, None, f"exit 0 but unparseable stdout: {p.stdout!r:.80}"
    if not vals:
        return False, None, "exit 0 but empty stdout"
    if op == "det":
        return False, vals, ""
    # Shape from reference a (or computed result shape passed via a/b).
    return False, vals, ""


def reshape(vals, rows, cols):
    return [vals[i * cols:(i + 1) * cols] for i in range(rows)]


def result_shape(op, a, b):
    if op in ("add", "sub"):
        return len(a), len(a[0])
    if op == "mul":
        return len(a), len(b[0])
    if op == "scale":
        return len(a), len(a[0])
    if op == "transpose":
        return len(a[0]), len(a)
    return len(a), len(a[0])  # det handled separately; inverse square


# ---------------- case generation ----------------

def parse_vectors(path):
    toks = []
    with open(path) as f:
        for line in f:
            if line.lstrip().startswith("#"):
                continue
            toks.extend(line.split())
    cases = []
    i = 0
    while i < len(toks):
        assert toks[i] == "case", toks[i]
        name, op, status = toks[i + 1], toks[i + 2], toks[i + 3]
        i += 4
        tol, scalar = 1e-9, 0.0
        while i < len(toks) and "=" in toks[i]:
            k, v = toks[i].split("=", 1)
            if k == "tol":
                tol = float(v)
            elif k == "scalar":
                scalar = float(v)
            i += 1

        def read_mat(i):
            r, c = int(toks[i]), int(toks[i + 1])
            vals = [float(x) for x in toks[i + 2:i + 2 + r * c]]
            m = [vals[k * c:(k + 1) * c] for k in range(r)]
            return m, i + 2 + r * c

        assert toks[i] == "a"
        i += 1
        a, i = read_mat(i)
        b = None
        if op in ("add", "sub", "mul"):
            assert toks[i] == "b"
            i += 1
            b, i = read_mat(i)
        if status == "ok":
            assert toks[i] == "expect"
            i += 1
            _, i = read_mat(i)
        else:
            i += 0  # error cases have no expect; next token is end
        assert toks[i] == "end", (name, toks[i])
        i += 1
        cases.append((name, op, a, b, scalar, tol))
    return cases


def gen_cases(rng, count):
    cases = []

    def rand_mat(r, c, style):
        m = [[rng.randint(-9, 9) * rng.choice([1, 1, 0.5])
              for _ in range(c)] for _ in range(r)]
        if style == "singular" and r > 1 and c > 1:
            m[-1] = m[0][:]
        if style == "scaled":
            f = rng.choice([1e-6, 1e6, 1e-9, 1e9])
            m = [[v * f for v in row] for row in m]
        if style == "diag":
            m = [[0.0] * c for _ in range(r)]
            for k in range(min(r, c)):
                m[k][k] = rng.choice([1.0, 1e-6, 1e-7, 3.0, -2.0])
        if style == "swap":
            m = [[0.0] * c for _ in range(r)]
            for k in range(min(r, c)):
                m[k][(k + 1) % c] = rng.choice([1.0, 2.0, -3.0])
        return m

    ops = ["add", "sub", "mul", "scale", "transpose", "det", "inverse"]
    for idx in range(count):
        op = ops[idx % len(ops)]
        style = rng.choice(["plain", "plain", "singular", "scaled", "diag",
                            "swap", "badshape"])
        if op in ("add", "sub"):
            r, c = rng.randint(1, 4), rng.randint(1, 4)
            a = rand_mat(r, c, style)
            # "badshape": b never matches a, so every client must error.
            b = (rand_mat(r + 1, c, "plain") if style == "badshape"
                 else rand_mat(r, c, "plain"))
            cases.append((f"rand{idx}_{op}", op, a, b, 0.0, 1e-9))
        elif op == "mul":
            r, k, c = rng.randint(1, 4), rng.randint(1, 4), rng.randint(1, 4)
            a = rand_mat(r, k, style)
            # inner dims differ when style is "badshape" -> dimension error.
            b = rand_mat(k + 1 if style == "badshape" else k, c, "plain")
            cases.append((f"rand{idx}_{op}", op, a, b, 0.0, 1e-9))
        elif op == "scale":
            r, c = rng.randint(1, 4), rng.randint(1, 4)
            cases.append((f"rand{idx}_{op}", op, rand_mat(r, c, style), None,
                          rng.choice([-2.5, 0.5, 3.0, -1.0]), 1e-9))
        elif op == "transpose":
            r, c = rng.randint(1, 4), rng.randint(1, 4)
            cases.append((f"rand{idx}_{op}", op, rand_mat(r, c, style), None, 0.0, 1e-9))
        else:  # det / inverse
            n = rng.randint(1, 4)
            st = style if style in ("singular", "scaled", "diag", "swap") else "plain"
            if style == "badshape":
                # rectangular input -> every client must error (non-square).
                cases.append((f"rand{idx}_{op}", op, rand_mat(n, n + 1, st),
                              None, 0.0, 1e-9))
            else:
                cases.append((f"rand{idx}_{op}", op, rand_mat(n, n, st),
                              None, 0.0, 1e-9))
    return cases


# ---------------- main ----------------

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--seed", type=int, default=20261219)
    ap.add_argument("--cases", type=int, default=24, help="generated cases")
    ap.add_argument("--clients", default=",".join(CLIENTS))
    ap.add_argument("--vectors", default="tests/vectors.txt")
    args = ap.parse_args()

    wanted = [c.strip() for c in args.clients.split(",") if c.strip()]
    bins = build_clients(wanted)
    cases = parse_vectors(args.vectors)
    cases += gen_cases(random.Random(args.seed), args.cases)
    print(f"{len(cases)} cases x {len(wanted)} clients = {len(cases) * len(wanted)} runs")

    disagreements = []
    per_client_fail = {c: 0 for c in wanted}
    for (name, op, a, b, scalar, tol) in cases:
        ref_ok, ref = reference(op, a, b, scalar)
        tol_eff = tol
        if ref_ok:
            scale = max(1.0, max(abs(v) for row in ref for v in row))
            tol_eff = max(tol, 1e-6 * scale)
        for client in wanted:
            is_err, vals, note = run_client(client, bins[client], op, a, b, scalar)
            bad = None
            if note:
                bad = note
            elif is_err == ref_ok:
                bad = f"expected {'error' if not ref_ok else 'ok'}, got {'error' if is_err else 'ok'}"
            elif not is_err:
                rr, rc = result_shape(op, a, b)
                if op == "det":
                    rr, rc = 1, 1
                if vals is None or len(vals) != rr * rc:
                    bad = f"bad output shape: {vals!r:.80}"
                else:
                    got = reshape(vals, rr, rc)
                    md = max(abs(got[i][j] - ref[i][j])
                             for i in range(rr) for j in range(rc))
                    if not (math.isfinite(md) and md <= tol_eff):
                        bad = f"max diff {md:.3g} > tol {tol_eff:.3g} (got {got}, want {ref})"
            if bad:
                disagreements.append((name, client, bad))
                per_client_fail[client] += 1
    print()
    for client in wanted:
        print(f"{client:10s} failures: {per_client_fail[client]}")
    if disagreements:
        print(f"\n{len(disagreements)} DISAGREEMENT(S):")
        for name, client, why in disagreements:
            print(f"  [{client}] {name}: {why}")
        return 1
    print("\nAll clients agree with the reference on all cases.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
