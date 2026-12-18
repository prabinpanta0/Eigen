# Contributing to Eigen

Eigen is a solo project (the original team moved on) and a polyglot gathering:
one matrix calculator reimplemented across many languages, all tested against
the shared vectors in `tests/vectors.txt`. Contributions are welcome.

## Rules

1. **No Exceptions Cross the Boundary**: the C++ engine must catch _all_
   exceptions and return a status code. A C++ crash takes down the entire JVM.
2. **One Contract**: every implementation exposes
   `add / sub / mul / scale / transpose / det / inverse`, rejects dimension
   mismatches, non-square det/inverse, and singular inverses, and passes the
   cases in `tests/vectors.txt`. Singularity is scale-aware everywhere: a
   pivot at or below `1e-12 * max|entry|` of the input counts as zero (so
   `[1e-13]` inverts, scaled-up singular matrices do not). If you change
   semantics, change the vectors first and update every affected language
   in the same PR.
3. **Naming**: idiomatic per language (Java classes `PascalCase`, Rust/Go/Python
   functions `snake_case`, ...); filenames `snake_case` where the language
   allows it. Git branches use `<type>/<kebab-description>`.

## Git Workflow

1. **Branch per feature**: `feat/`, `fix/`, `test/`, `build/`, `docs/`, `chore/`
   prefixes, e.g. `feat/rust-client`, `fix/det-pivot-tolerance`.
2. **Small PRs**: one language/feature per PR, stacked on the previous one when
   they depend on each other (e.g. Nix check wiring lands after the client).
   Small, working PRs merge fast; big-bang rewrites don't.
3. **Commits**: small and descriptive (`Rust: add CLI subcommands`,
   `Engine: return EIGEN_ERR_SINGULAR from inverse`).

## Testing Requirements

Before a PR merges, verify (in `nix develop`, or with local toolchains):

- [ ] `nix flake check` passes (all languages vs `tests/vectors.txt`), or
      `./build.sh --test` for the toolchains you have.
- [ ] New code ships with tests; a new language client wires its test runner
      to `tests/vectors.txt` and reports the count (currently 24 cases).
- [ ] The touched clients still build and run their CLIs.

## Adding a language

1. Create `clients/<lang>/` with a library, a CLI using the `"1,2;3,4"` literal
   format, and a test runner for `tests/vectors.txt`.
2. Add a `nix flake check` entry (and a package if it builds a binary).
3. Add a row to the README table. Weird languages especially welcome.
