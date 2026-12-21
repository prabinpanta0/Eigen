#!/usr/bin/env bash
# run.sh - start an Eigen client. Now with 100% more chaos.
#
# Usage:
#   ./run.sh                Python expression REPL (default; no build needed)
#   ./run.sh python [expr]  same, optionally evaluating exprs from args
#   ./run.sh go <args...>   Go CLI:  ./run.sh go mul "1,2;3,4" "5,6;7,8"
#   ./run.sh rust <args...> Rust CLI, same interface as Go
#   ./run.sh java <args...> Java CLI over the C++ engine (runs ./build.sh
#                           first if the native library is missing)
#   ./run.sh <lang> ...     any other client by name (lua, racket, erlang,
#                           elixir, julia, apl, bqn, fortran, odin, j,
#                           prolog, r, octave, cobol, ruby, perl, php,
#                           javascript, guile, tcl, awk, sbcl, clojure,
#                           janet, chicken, zig) via `nix run`
#   ./run.sh random <op> <args...>   language roulette: pick one at random
#   ./run.sh --fortune      a random matrix proverb, in a random voice
#
# Everything is available without installing toolchains via Nix:
#   nix develop   (or: nix run .#eigen-go, nix run .#eigen-rust, ...)
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
die() { echo "Error: $*" >&2; exit 1; }

ALL_LANGS=(python go rust java lua racket erlang elixir julia apl bqn
           fortran odin j prolog r octave cobol ruby perl php javascript
           guile tcl awk sbcl clojure janet chicken zig)

fortune() {
    local entries=(
        "PERFORM UNTIL SUCCESSFUL. — COBOL"
        "false. — Prolog, on being asked for an inverse that does not exist"
        "let it crash. — Erlang, supervising your matrix"
        "¯2 is just 2 with commitment. — APL"
        "There is no spoon, only the stack. — Forth (future tenant)"
        "A matrix is a list of lists is a list of lists... — Python, at 3am"
        "Pivot early, pivot often. — every Gaussian elimination proverb"
        "If it compiles, it converges. — Rust, probably"
        "SHOW ME THE PIVOT. — the C++ engine, 2003"
        "In space, no one can hear your determinant. — Fortran, on the Moon"
        "Normalise your rows before they normalise you. — Gauss (attributed)"
        "0.9999999999999999 is 1 with trust issues. — floating point, everywhere"
    )
    local pick=$((RANDOM % ${#entries[@]}))
    echo "${entries[$pick]}"
}

if [ "${1:-}" = "--fortune" ]; then
    fortune
    exit 0
fi

lang="${1:-python}"
[ $# -gt 0 ] && shift || true

if [ "${lang}" = "random" ]; then
    lang="${ALL_LANGS[$((RANDOM % ${#ALL_LANGS[@]}))]}"
    echo "roulette picked: ${lang}" >&2
fi

case "${lang}" in
    python)
        command -v python3 >/dev/null 2>&1 || \
            die "python3 not found (try: nix develop)"
        PYTHONPATH="${repo_root}/clients/python" exec python3 -m eigen "$@"
        ;;
    go)
        command -v go >/dev/null 2>&1 || die "go not found (try: nix develop)"
        cd "${repo_root}/clients/go" && exec go run ./cmd/eigen "$@"
        ;;
    rust)
        command -v cargo >/dev/null 2>&1 || die "cargo not found (try: nix develop)"
        exec cargo run --quiet --offline \
            --manifest-path "${repo_root}/clients/rust/Cargo.toml" -- "$@"
        ;;
    java)
        # build.sh names it libeigen.*, CMake/Nix name it libmatcalc.* — take either.
        ext=so; [ "${OSTYPE:-}" = "darwin"* ] && ext=dylib
        lib=""
        for cand in libmatcalc libeigen; do
            p="${repo_root}/engine/build/lib/${cand}.${ext}"
            [ -f "${p}" ] && { lib="${p}"; break; }
        done
        if [ -z "${lib}" ]; then
            "${repo_root}/build.sh" --engine
            for cand in libmatcalc libeigen; do
                p="${repo_root}/engine/build/lib/${cand}.${ext}"
                [ -f "${p}" ] && { lib="${p}"; break; }
            done
        fi
        [ -n "${lib}" ] || die "native engine library not found after build"
        classes="${repo_root}/engine/build/java-classes"
        mkdir -p "${classes}"
        javac -d "${classes}" $(find "${repo_root}/app/src/main/java" -name '*.java')
        EIGEN_LIB="${lib}" exec java --enable-native-access=ALL-UNNAMED \
            -cp "${classes}" matcalc.Main "$@"
        ;;
    lua|racket|erlang|elixir|julia|apl|bqn|fortran|odin|j|prolog|r|octave|cobol|ruby|perl|php|javascript|guile|tcl|awk|sbcl|clojure|janet|chicken|zig)
        command -v nix >/dev/null 2>&1 || \
            die "${lang} client needs Nix (try: nix develop) or its own toolchain"
        cd "${repo_root}" && exec nix run ".#eigen-${lang}" -- "$@"
        ;;
    *)
        echo "usage: ./run.sh [--fortune|random|<lang>] [args...]" >&2
        echo "languages: ${ALL_LANGS[*]}" >&2
        exit 2
        ;;
esac
