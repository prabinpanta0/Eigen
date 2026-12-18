#!/usr/bin/env bash
# run.sh - start an Eigen client.
#
# Usage:
#   ./run.sh                Python expression REPL (default; no build needed)
#   ./run.sh python [expr]  same, optionally evaluating exprs from args
#   ./run.sh go <args...>   Go CLI:  ./run.sh go mul "1,2;3,4" "5,6;7,8"
#   ./run.sh rust <args...> Rust CLI, same interface as Go
#   ./run.sh java <args...> Java CLI over the C++ engine (runs ./build.sh
#                           first if the native library is missing)
#
# Everything is available without installing toolchains via Nix:
#   nix develop   (or: nix run .#eigen-go, nix run .#eigen-rust, ...)
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
lang="${1:-python}"
[ $# -gt 0 ] && shift || true

die() { echo "Error: $*" >&2; exit 1; }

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
    *)
        echo "usage: ./run.sh [python|go|rust|java] [args...]" >&2
        exit 2
        ;;
esac
