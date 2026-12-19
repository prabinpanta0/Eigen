# Eigen

<img align="right" width="400" height="400" alt="#創作 創作【ういつぐ】2018_09フォルダ3 - mikata1のイラスト - pixiv" src="https://github.com/user-attachments/assets/308ac862-4178-42b9-ab3f-b94037e5eae4" />

<div align="left">
A terminal-based matrix calculator that grew into a **polyglot gathering**: the same
matrix operations reimplemented in every language we found interesting — from the
C++23 engine at its core to APL, BQN, Erlang, and friends just for the joy of it.

Originally a Java/C++ team project; the team moved on, so this is now a solo project
and a weird little library of one idea expressed many ways: parse a matrix, do
`add / sub / mul / scale / transpose / det / inverse`, print the result.

Every implementation agrees on:

- the **CLI literal format**: matrices look like `"1,2;3,4"` (rows by `;`, entries by `,`)
- the **shared test vectors** in [`tests/vectors.txt`](tests/vectors.txt) — one file
  drives every language's test suite (happy paths _and_ error cases: dimension
  mismatch, non-square, singular). Singularity is judged **scale-aware** everywhere:
  a pivot at or below `1e-12 × max|entry|` counts as zero, so `[1e-13]` inverts
  correctly while scaled-up singular matrices are still rejected. That threshold
  is a scale check, not a conditioning measure: near-singular matrices (e.g.
  `[[1,1],[1,1+1e-10]]`) invert without complaint but with noisy results — don't
  trust Eigen with ill-conditioned problems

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

## Quick start (Nix, recommended)

Everything — all toolchains — comes from the flake. No global installs needed:

```bash
nix develop          # shell with C++ / Java 25 / Go / Rust / Python / Lua / Racket / Erlang / Elixir / Julia / APL / BQN / Fortran / Odin / J
nix flake check      # all 15 language suites vs tests/vectors.txt, in the sandbox
nix build .#eigen-java   # or eigen-go, eigen-rust, eigen-python, engine
nix run .#eigen-go -- mul "1,2;3,4" "5,6;7,8"
```

## Without Nix

You need: a C++23 compiler, JDK 25 + Maven, Python 3, Go, Rust (whatever you
plan to run — each client is independent):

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

## Contributing

Solo project, small stacked feature PRs — see [CONTRIBUTING.md](CONTRIBUTING.md).
Adding a language? Implement the ops, wire your test runner to
`tests/vectors.txt`, and it'll feel right at home.
