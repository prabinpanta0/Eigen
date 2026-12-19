# Eigen

<img align="right" width="400" height="400" alt="#創作 創作【ういつぐ】2018_09フォルダ3 - mikata1のイラスト - pixiv" src="https://github.com/user-attachments/assets/308ac862-4178-42b9-ab3f-b94037e5eae4" />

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

| Directory          | Language  | Role / flavor                                                                                  |
| ------------------ | --------- | ---------------------------------------------------------------------------------------------- |
| `engine/`          | C++23     | The original core: shared library with a C ABI (no exceptions cross the boundary), CMake/CTest |
| `app/`             | Java 25   | The original app: FFM (Project Panama) bindings calling the C++ engine directly — no JNI       |
| `clients/python/`  | Python    | Expression evaluator + REPL (`A=[[1,2],[3,4]]`, `det(A*B)`) — the interactive one              |
| `clients/go/`      | Go        | Stdlib-only CLI, single static binary                                                          |
| `clients/rust/`    | Rust      | Zero-dependency CLI (`cargo test --offline` just works)                                        |
| `clients/lua/`     | Lua 5.4   | Tiny scriptable core, no framework                                                             |
| `clients/racket/`  | Racket    | List/vector-of-vectors, RackUnit tests                                                         |
| `clients/erlang/`  | Erlang    | BEAM-native, `{error, _}` tuples instead of exceptions                                         |
| `clients/elixir/`  | Elixir    | Struct-based `%Eigen{}`, ExUnit; `mix escript.build` makes an `eigen` binary                   |
| `clients/julia/`   | Julia     | Native `Matrix{Float64}` + LinearAlgebra semantics                                             |
| `clients/bqn/`     | BQN       | Array-language one-liners, just because (library+CLI concatenated into one script)             |
| `clients/apl/`     | APL (GNU) | `×` for multiply, `⌹` for inverse, obviously                                                   |
| `clients/fortran/` | Fortran   | Modern free-form F2008, `ieee_arithmetic`, status codes like the C engine                      |
| `clients/odin/`    | Odin      | Single-package library + CLI + `odin test` suites, `[][]f64` matrices                          |
| `clients/j/`       | J         | APL's ASCII cousin: own pivoted elimination, concatenated script                               |
| `clients/r/`       | R         | Native matrices, base-R loops for pivoted elimination (not `det()`/`solve()`)                  |
| `clients/octave/`  | Octave    | Native matrices, own elimination loops (not `det()`/`inv()`)                                   |
| `clients/cobol/`   | COBOL     | GnuCOBOL free format, fixed 10×10 tables, shared copybooks for math                            |
| `clients/prolog/`  | Prolog    | Logic style: singular inverse is a failed query (thrown `eigen_error(_)`)                      |

## Quick start (Nix, recommended)

Everything — all toolchains — comes from the flake, so no per-language installs
are needed. You do need Nix itself (with flakes enabled), and a network
connection the first time: the flake downloads each toolchain from the binary
cache on first use (several hundred MB across all of them). After that first
fetch, builds and checks run offline in the sandbox:

```bash
nix develop          # shell with C++ / Java 25 / Go / Rust / Python / Lua / Racket / Erlang / Elixir / Julia / APL / BQN / Fortran / Odin / J / Prolog
nix flake check      # all 19 language suites vs tests/vectors.txt, in the sandbox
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
  note). Inside `nix develop` all toolchains are present, so `--test` runs all 15.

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
