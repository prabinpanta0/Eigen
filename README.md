# Eigen

<img align="right" width="400" height="400" alt="#創作 創作【ういつぐ】2018_09フォルダ3 - mikata1のイラスト - pixiv" src="https://github.com/user-attachments/assets/308ac862-4178-42b9-ab3f-b94037e5eae4" />

![builds on my machine](https://img.shields.io/badge/builds-on%20my%20machine-brightgreen)
![languages](https://img.shields.io/badge/languages-31-blue)
![vibes](https://img.shields.io/badge/vibes-immaculate-yellow)
![segfaults](https://img.shields.io/badge/segfaults-0%20(checked)-success)

<div align="left">
A terminal-based matrix calculator that grew into a **polyglot gathering**: the same
matrix operations reimplemented in every language we found interesting — from the
C++23 engine at its core to APL, BQN, Erlang, and friends just for the joy of it.

Originally a Java/C++ team project; the team moved on, so this is now a solo project
and a weird little library of one idea expressed many ways: parse a matrix, do
`add / sub / mul / scale / transpose / det / inverse`, print the result.

## The shared contract

"Agrees" here means something precise: every client is tested against the same
file, [`tests/vectors.txt`](tests/vectors.txt) (30 cases), and the CLIs all speak
the same literal format. On those terms — and only those terms — the clients agree:

- **Accepted inputs.** CLI matrices are `"1,2;3,4"`: positive-sized grids of
  finite decimal numbers (plain or scientific notation), rows separated by `;`,
  entries by `,`. Ragged rows, empty entries, and non-finite values (`NaN`,
  `inf`, overflowing literals) are rejected by every client. The Python REPL
  additionally accepts `[[1,2],[3,4]]` literals and full expressions.
- **Output formatting.** CLIs print the same literal format back (integral
  values without a decimal point, ASCII `-`, determinant as a bare number).
  Byte-for-byte formatting is *not* identical across languages (exponent
  spellings like `1e13` vs `10000000000000` differ); outputs are numerically
  equivalent, and the test suites parse and compare numerically rather than
  comparing strings.
- **Floating-point tolerance.** All arithmetic is IEEE double (Racket may use
  exact rationals internally, compared inexactly). Vector cases carry a
  per-case tolerance (default `1e-9` absolute); a result passes when every
  entry is within tolerance and no entry is NaN. Extreme overflow behaviour
  differs (e.g. Python's `det` raises on overflow, others may return `inf`) —
  the vectors deliberately don't cover overflow.
- **Error behaviour.** Dimension mismatch, non-square `det`/`inverse`, and
  singular `inverse` are errors in every client — as an exception, an
  `{error, _}` tuple, a status code, a thrown domain error, or a failed query,
  depending on the language. At the CLI this always looks the same: a message
  on stderr and a non-zero exit (1 for errors, 2 for usage). The exact message
  text differs per language; only error-vs-success is contractual.
- **Singularity policy.** Judged scale-aware everywhere: a pivot at or below
  `1e-12 × max|entry|` of the input counts as zero. See
  [Numerics and limitations](#numerics-and-limitations).

## Try it

Fastest route in: the **Python REPL** (no build step, expressions supported):

```console
$ ./run.sh
eigen> A=[[1,2],[3,4]]
1 2
3 4
eigen> B=[[5,6],[7,8]]
5 6
7 8
eigen> A*B
19 22
43 50
eigen> det(A)
-2
eigen> inv(A)
-1.9999999999999996 0.9999999999999998
1.4999999999999998 -0.49999999999999994
eigen> oops
error: undefined variable 'oops'
```

Prefer a standalone binary? `nix run .#eigen-go -- mul "1,2;3,4" "5,6;7,8"`
(or `eigen-rust`, `eigen-odin`, `eigen-fortran`, …). The Java app
(`nix run .#eigen-java`) is the original flagship frontend over the C++ engine.

## Numerics and limitations

The singularity threshold is a **scale check, not a conditioning measure**:
`eps = 1e-12 × max|a_ij|` over the *input* matrix. Two consequences worth
knowing, both pinned by cases in `tests/vectors.txt`:

- `diag(1, 1e-6, 1e-7)` inverts fine — every pivot is large relative to the
  largest entry (`1`), even though `det = 1e-13` is tiny in absolute terms.
  A determinant-magnitude check would wrongly reject it.
- `[[1000000,2000000],[2000000,4000000]]` is rejected as singular even though
  its entries are huge — after eliminating the first row its remaining pivot
  is ~0 relative to the entry scale.

What the threshold does *not* do is measure conditioning: a near-singular
matrix like `[[1,1],[1,1+1e-10]]` passes the check and inverts, but the result
is mostly noise. This is a toy — don't trust it with ill-conditioned problems.

</div>

## The languages

| Directory          | Language  | Role / flavor                                                                                  | Suffering level (self-reported) |
| ------------------ | --------- | ---------------------------------------------------------------------------------------------- | --- |
| `engine/`          | C++23     | The original core: shared library with a C ABI (no exceptions cross the boundary), CMake/CTest | 3 — sane, until the ABI bites |
| `app/`             | Java 25   | The original app: FFM (Project Panama) bindings calling the C++ engine directly — no JNI | 3 — FFM segments are zero-sized, apparently |
| `clients/python/`  | Python    | Expression evaluator + REPL (`A=[[1,2],[3,4]]`, `det(A*B)`) — the interactive one | 1 — actually pleasant? |
| `clients/go/`      | Go        | Stdlib-only CLI, single static binary | 1 — go vet approved |
| `clients/rust/`    | Rust      | Zero-dependency CLI (`cargo test --offline` just works) | 0 — cargo test --offline just works |
| `clients/lua/`     | Lua 5.4   | Tiny scriptable core, no framework | 2 — integer overflow wraps quietly |
| `clients/racket/`  | Racket    | List/vector-of-vectors, RackUnit tests | 2 — define-runtime-path spelunking |
| `clients/erlang/`  | Erlang    | BEAM-native, `{error, _}` tuples instead of exceptions | 3 — let it crash, then debug it |
| `clients/elixir/`  | Elixir    | Struct-based `%Eigen{}`, ExUnit; `mix escript.build` makes an `eigen` binary | 2 — pivot boundary tests, twice |
| `clients/julia/`   | Julia     | Native `Matrix{Float64}` + LinearAlgebra semantics | 3 — 2 s startup per invocation |
| `clients/bqn/`     | BQN       | Array-language one-liners, just because (library+CLI concatenated into one script) | 5 — glyphs, roles, immediate blocks |
| `clients/apl/`     | APL (GNU) | `×` for multiply, `⌹` for inverse, obviously | 5 — reading my own code |
| `clients/fortran/` | Fortran   | Modern free-form F2008, `ieee_arithmetic`, status codes like the C engine | 3 — string lengths forever |
| `clients/odin/`    | Odin      | Single-package library + CLI + `odin test` suites, `[][]f64` matrices | 1 — modern and chill |
| `clients/j/`       | J         | APL's ASCII cousin: own pivoted elimination, concatenated script | 4 — the ¨ glyph is illegal, apparently |
| `clients/r/`       | R         | Native matrices, base-R loops for pivoted elimination (not `det()`/`solve()`) | 2 — recycling rules everywhere |
| `clients/octave/`  | Octave    | Native matrices, own elimination loops (not `det()`/`inv()`) | 2 — spaces in function calls matter |
| `clients/cobol/`   | COBOL     | GnuCOBOL free format, fixed 10×10 tables, shared copybooks for math | 5 — two bugs were comments (perl ate the asterisks) |
| `clients/prolog/`  | Prolog    | Logic style: singular inverse is a failed query (thrown `eigen_error(_)`) | 3 — false. (everything is false.) |
| `clients/ruby/`    | Ruby      | `require_relative` and out of the way — the smoothest batch-1 arrival | 1 — it just ran |
| `clients/perl/`    | Perl      | FindBin + sigils, one-liner heritage, no framework | 2 — `//` saves you, `$` reminds you why |
| `clients/php/`     | PHP       | `__DIR__` requires, CLI-friendly, older than the repo's C++ engine | 1 — 2005 called, it still works |
| `clients/javascript/` | JavaScript | Node + CommonJS, `__dirname` script-relative loading | 1 — no build step, no drama |
| `clients/guile/`   | Guile     | Scheme with a script-dir prelude of our own making | 3 — I wrote `string-contains-char` by hand |
| `clients/tcl/`     | Tcl       | Everything is a string, `expr{}` braces or it eats you | 3 — `format` shadowed itself |
| `clients/awk/`     | Awk       | Flat-array matrix encoding, gawk only | 3 — two-dimensional life in one-dimensional space |
| `clients/sbcl/`    | SBCL      | ANSI Common Lisp, `*load-pathname*` tricks, `~E` printing | 4 — your floats want to be `d` exponents |
| `clients/clojure/` | Clojure   | EDN-shaped data, `load-file` for the lib, JVM startup | 2 — parentheses, but reasonable ones |
| `clients/janet/`   | Janet     | Lisper with `(label)`/`(break)` control flow, no stdlib split | 3 — `(return)` escapes the `try`, apparently |
| `clients/chicken/` | Chicken   | Scheme that ships as concatenated source, `condition-case` | 4 — the exn library has opinions about `error` |
| `clients/zig/`     | Zig       | Compiled like Go, stdlib API churned mid-build (0.17 `std.Io`) | 4 — the standard library moved while I compiled |

### Tier list (self-reported, unstable)

- **S-tier**: Rust, Odin, Go, Ruby — fast, boring in the best way.
- **A-tier**: Python (the REPL you will actually use), Fortran (boringly correct), JavaScript, PHP (dull in a good way).
- **B-tier**: Java (FFM excellence, JVM startup), Julia (great language, two seconds to say hello), Lua, R, Octave, Zig (great language, stdlib moved while it compiled), Perl, Clojure, SBCL, Guile, Tcl.
- **C-tier**: Erlang, Elixir, Racket, Chicken — fine languages, slow hellos and strong opinions.
- **D-tier**: APL, BQN, J, Awk — brilliant ideas, hostile notation.
- **F-tier**: COBOL (took the longest to debug; two of its bugs were comments a conversion script created) — and whatever broke today, until fixed.

### Benchmarks & differential testing

Two honesty tools live in `tools/`:

- `python3 tools/differential.py` — runs the 30 shared vectors plus seeded
  generated cases (singular constructions, badly-scaled diagonals,
  swap-required matrices, deliberately bad shapes) through **every** client
  and compares against a reference implementation (success/error class +
  numeric tolerance). A run must exit 1 with `error:` on stderr to count as
  an error case; timeouts and crashes are their own failures.
  Latest full run: **54 cases × 30 clients, 0 disagreements.**
- `python3 tools/benchmark.py` — times inverting a fixed 6×6 matrix
  50 times per client via the CLI (process startup included, so this mostly
  ranks startup, not math). Measured here (2026-12-19, this machine):

| Rank | Client | Total (50 runs) | Per run |
|-----:|--------|----------------:|--------:|
| 1 | rust | 0.03s | 0.7 ms |
| 2 | odin | 0.04s | 0.7 ms |
| 3 | go | 0.05s | 1.0 ms |
| 4 | fortran | 0.05s | 1.0 ms |
| 5 | cobol | 0.14s | 2.8 ms |
| 6 | lua | 0.19s | 3.7 ms |
| 7 | bqn | 0.29s | 5.7 ms |
| 8 | prolog | 1.80s | 36.0 ms |
| 9 | python | 2.20s | 44.0 ms |
| 10 | apl | 3.46s | 69.3 ms |
| 11 | j | 4.02s | 80.3 ms |
| 12 | octave | 6.48s | 129.5 ms |
| 13 | java | 7.75s | 154.9 ms |
| 14 | erlang | 8.74s | 174.8 ms |
| 15 | r | 10.75s | 215.0 ms |
| 16 | elixir | 13.60s | 272.1 ms |
| 17 | racket | 31.60s | 632.0 ms |
| 18 | julia | 104.06s | 2081.2 ms |

Yes, COBOL (2.8 ms) beats Java, BQN beats both APL and J, and Julia is last
by 3× — that's startup cost, not arithmetic. Rerun it on your machine and
prepare to argue.

## Quick start (Nix, recommended)

Everything — all toolchains — comes from the flake, so no per-language installs
are needed. You do need Nix itself (with flakes enabled), and a network
connection the first time: the flake downloads each toolchain from the binary
cache on first use (several hundred MB across all of them). After that first
fetch, builds and checks run offline in the sandbox:

```bash
nix develop          # shell with every toolchain: C++ / Java 25 / Go / Rust / Python / Lua / Racket / Erlang / Elixir / Julia / APL / BQN / Fortran / Odin / J / Prolog / R / Octave / COBOL / Ruby / Perl / PHP / Node / Guile / Tcl / Awk / SBCL / Clojure / Janet / Chicken / Zig
nix flake check      # all 31 language suites vs tests/vectors.txt, in the sandbox
nix build .#eigen-java   # or eigen-go, eigen-rust, eigen-python, engine
nix run .#eigen-go -- mul "1,2;3,4" "5,6;7,8"
```

## Without Nix

Without Nix you install whatever you plan to run — each client is independent
(C++23 compiler + CMake for the engine, JDK 25 + Maven for the Java app, and
one toolchain per other client). Note what `build.sh` actually does:

- **Builds** only two things: the C++ engine (`engine/build/lib/`) and the
  Java app (`app/target/`). Other clients are script-based or built on demand
  by `run.sh`.
- **Tests** every suite whose toolchain is installed (skipping the rest with a
  note). Inside `nix develop` all toolchains are present, so `--test` runs all 31.

```bash
./build.sh            # C++ engine, then the Java app
./build.sh --test     # run every suite whose toolchain is present
./run.sh              # Python REPL (no build step)
./run.sh go mul "1,2;3,4" "5,6;7,8"
./run.sh java det "1,2;3,4"        # builds the engine first if needed
```

## Layout

```
engine/            C++ engine (libmatcalc) + CTest driver
app/               Java app (FFM + CLI), Maven, JUnit tests
clients/<lang>/    standalone reimplementations, each with lib + CLI + tests
tests/vectors.txt  the shared contract every implementation is tested against
flake.nix          packages + per-language checks + dev shell for all of the above
build.sh / run.sh  toolchain-agnostic build/test/run entry points
```

How the pieces fit:

```
tests/vectors.txt ──► every client's test runner (30 shared cases)
        │
        ├─► engine/ (C++ libmatcalc) ──FFM──► app/ (Java CLI) ──► eigen-java
        ├─► clients/python ──► REPL / CLI          clients/go ──► eigen-go
        ├─► clients/rust   ──► eigen-rust          clients/odin ──► eigen-odin
        └─► … (lua, racket, erlang, elixir, julia, apl, bqn, fortran, j)
flake.nix packages/checks/devShell wrap all of the above;
build.sh / run.sh are the no-Nix entry points.
```

Adding a language: implement the seven ops under the contract above, wire a
test runner to `tests/vectors.txt`, add a flake package + check, a `build.sh`
test section, and a README table row. [CONTRIBUTING.md](CONTRIBUTING.md) has
the details.

## Contributing

Solo project, small stacked feature PRs — see [CONTRIBUTING.md](CONTRIBUTING.md).
Adding a language? Implement the ops, wire your test runner to
`tests/vectors.txt`, and it'll feel right at home.
