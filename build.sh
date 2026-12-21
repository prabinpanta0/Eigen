#!/usr/bin/env bash
# build.sh - build the Eigen C++ engine (shared library) and the Java app.
#
# Usage:
#   ./build.sh              build engine + app
#   ./build.sh --engine     build only the C++ engine
#   ./build.sh --app        build only the Java app
#   ./build.sh --test       build, then run every available language test
#                           suite (all 31) against the shared
#                           tests/vectors.txt; suites whose toolchain is
#                           missing are skipped with a note
#   ./build.sh --clean      remove build outputs
#
# With Nix, everything is available in one shell:  nix develop
# (`nix flake check` runs the same suites in the sandbox).
#
# Environment overrides:
#   CXX         C++ compiler (default: clang++, then g++)
#   CXXFLAGS    extra compiler flags for the direct-compile fallback
#
# Works on Linux, macOS (bash 3.2+), and Windows (Git Bash / MSYS2 / Cygwin).

set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
engine_dir="${repo_root}/engine"
app_dir="${repo_root}/app"
build_dir="${engine_dir}/build"
output_lib_dir="${build_dir}/lib"
lib_name="eigen"

# ---------------------------------------------------------------- platform --

uname_s="$(uname -s)"
case "${uname_s}" in
    Linux*)
        platform="linux"
        lib_prefix="lib"
        lib_ext="so"
        ;;
    Darwin*)
        platform="macos"
        lib_prefix="lib"
        lib_ext="dylib"
        ;;
    MINGW*|MSYS*|CYGWIN*)
        platform="windows"
        lib_prefix=""
        lib_ext="dll"
        ;;
    *)
        echo "Error: unsupported operating system '${uname_s}'" >&2
        exit 1
        ;;
esac

output_lib="${output_lib_dir}/${lib_prefix}${lib_name}.${lib_ext}"

# ----------------------------------------------------------------- helpers --

log()  { echo "==> $*"; }
info() { echo "    $*"; }
die()  { echo "Error: $*" >&2; exit 1; }

have() { command -v "$1" >/dev/null 2>&1; }

pick_compiler() {
    if [ -n "${CXX:-}" ]; then
        have "${CXX}" || die "CXX is set to '${CXX}' but it was not found"
        echo "${CXX}"
    elif have clang++; then
        echo "clang++"
    elif have g++; then
        echo "g++"
    else
        die "no C++ compiler found (install clang++ or g++)"
    fi
}

# Older compilers only know the C++23 draft as c++2b.
pick_cxx_standard() {
    local cxx="$1"
    if echo "" | "${cxx}" -std=c++23 -x c++ -fsyntax-only - >/dev/null 2>&1; then
        echo "c++23"
    elif echo "" | "${cxx}" -std=c++2b -x c++ -fsyntax-only - >/dev/null 2>&1; then
        echo "c++2b"
    else
        die "${cxx} does not support C++23; install a newer compiler"
    fi
}

check_java() {
    have java || die "java not found; JDK 25 is required"
    have mvn || [ -x "${app_dir}/mvnw" ] || die "Maven not found (install mvn or add app/mvnw)"

    local version_line major
    version_line="$(java -version 2>&1 | head -n 1)"
    major="$(echo "${version_line}" | sed -E 's/.*version "([0-9]+).*/\1/')"
    if [ -n "${major}" ] && [ "${major}" -lt 25 ] 2>/dev/null; then
        die "Java ${major} found, but the project targets Java 25 (pom.xml sets release 25)"
    fi
}

# ------------------------------------------------------------------ engine --

build_engine() {
    log "Building C++ engine (${platform})..."
    mkdir -p "${build_dir}" "${output_lib_dir}"

    if [ -f "${engine_dir}/Makefile" ]; then
        make -C "${engine_dir}" all

        # Collect any library the Makefile produced into build/lib,
        # skipping files that are already there.
        find "${engine_dir}" -maxdepth 4 -name "*.${lib_ext}" -type f \
            -not -path "${output_lib_dir}/*" \
            -exec cp -f {} "${output_lib_dir}/" \;

    elif [ -d "${engine_dir}/src" ]; then
        local cxx std
        local src_files=()
        local f

        while IFS= read -r -d '' f; do
            src_files+=("${f}")
        done < <(find "${engine_dir}/src" -name "*.cpp" -type f -print0)

        if [ "${#src_files[@]}" -eq 0 ]; then
            info "No C++ sources in ${engine_dir}/src yet; skipping engine build."
            return 0
        fi

        cxx="$(pick_compiler)"
        std="$(pick_cxx_standard "${cxx}")"
        info "Compiler: ${cxx} (-std=${std}), ${#src_files[@]} source file(s)"

        local flags=("-std=${std}" -O2 -Wall -Wextra -shared)
        local include_dirs=("-I${engine_dir}")
        [ -d "${engine_dir}/include" ] && include_dirs+=("-I${engine_dir}/include")

        case "${platform}" in
            windows)
                # No -fPIC on Windows. Export every symbol so Java can find
                # them, and link the runtime statically so the JVM does not
                # need MinGW DLLs on PATH.
                flags+=(-Wl,--export-all-symbols -static-libgcc -static-libstdc++)
                ;;
            *)
                flags+=(-fPIC)
                ;;
        esac

        # shellcheck disable=SC2086
        "${cxx}" "${flags[@]}" ${CXXFLAGS:-} \
            "${include_dirs[@]}" \
            "${src_files[@]}" \
            -o "${output_lib}"

        info "Built ${output_lib}"
    else
        info "No Makefile or ${engine_dir}/src yet; skipping engine build."
    fi
}

# --------------------------------------------------------------------- app --

mvn_cmd() {
    if [ -x "${app_dir}/mvnw" ]; then
        (cd "${app_dir}" && ./mvnw -B "$@")
    else
        (cd "${app_dir}" && mvn -B "$@")
    fi
}

build_app() {
    log "Building Java application..."
    if [ ! -f "${app_dir}/pom.xml" ]; then
        info "No pom.xml in ${app_dir} yet; skipping Maven build."
        return 0
    fi
    check_java
    mvn_cmd package -DskipTests
}

# ------------------------------------------------------------------- tests --

run_tests() {
    log "Running C++ tests..."
    if [ -f "${build_dir}/CTestTestfile.cmake" ]; then
        ctest --test-dir "${build_dir}" --output-on-failure
    elif [ -f "${engine_dir}/CMakeLists.txt" ] && have cmake; then
        cmake -S "${engine_dir}" -B "${build_dir}" >/dev/null
        cmake --build "${build_dir}"
        ctest --test-dir "${build_dir}" --output-on-failure
    else
        info "No CMake/CTest configuration; skipping C++ tests."
    fi

    log "Running Java tests (shared vectors via FFM)..."
    if [ -f "${app_dir}/pom.xml" ]; then
        check_java
        local java_test_classes="${build_dir}/java-test-classes"
        mkdir -p "${java_test_classes}"
        javac -d "${java_test_classes}" \
            $(find "${app_dir}/src/main/java" -name '*.java') \
            "${app_dir}/src/test/java/matcalc/VectorsCheck.java"
        EIGEN_LIB="${output_lib}" java --enable-native-access=ALL-UNNAMED \
            -cp "${java_test_classes}" matcalc.VectorsCheck \
            "${repo_root}/tests/vectors.txt"
    else
        info "No pom.xml in ${app_dir} yet; skipping Java tests."
    fi

    log "Running Python tests..."
    if have python3; then
        PYTHONPATH="${repo_root}/clients/python" python3 -m unittest discover \
            -s "${repo_root}/clients/python/tests"
    else
        info "python3 not found; skipping Python tests (try: nix develop)."
    fi

    log "Running Go tests..."
    if have go; then
        (cd "${repo_root}/clients/go" && go test ./...)
    else
        info "go not found; skipping Go tests (try: nix develop)."
    fi

    log "Running Rust tests..."
    if have cargo; then
        cargo test --offline --quiet --manifest-path "${repo_root}/clients/rust/Cargo.toml"
    else
        info "cargo not found; skipping Rust tests (try: nix develop)."
    fi

    # --- Niche language clients (skip-if-missing, same vectors) ---

    log "Running Lua tests..."
    if have lua; then
        (cd "${repo_root}/clients/lua" && lua tests/vectors_test.lua)
    elif have lua5.4; then
        (cd "${repo_root}/clients/lua" && lua5.4 tests/vectors_test.lua)
    else
        info "lua not found; skipping Lua tests (try: nix develop)."
    fi

    log "Running Racket tests..."
    if have raco; then
        raco test --quiet "${repo_root}/clients/racket/tests"
    else
        info "raco not found; skipping Racket tests (try: nix develop)."
    fi

    log "Running Erlang tests..."
    if have erlc && have erl; then
        local erlang_ebin="${build_dir}/erlang-ebin"
        mkdir -p "${erlang_ebin}"
        erlc -o "${erlang_ebin}" "${repo_root}/clients/erlang/src/"*.erl
        erl -noshell -pa "${erlang_ebin}" -s vectors_test main -- \
            "${repo_root}/tests/vectors.txt"
    else
        info "erlang not found; skipping Erlang tests (try: nix develop)."
    fi

    log "Running Elixir tests..."
    if have mix; then
        (cd "${repo_root}/clients/elixir" && \
            HOME="${build_dir}/elixir-home" MIX_HOME="${build_dir}/elixir-home/.mix" \
            HEX_OFFLINE=1 mix test)
    else
        info "mix not found; skipping Elixir tests (try: nix develop)."
    fi

    log "Running Julia tests..."
    if have julia; then
        JULIA_DEPOT_PATH="${build_dir}/julia-depot" \
            julia --startup-file=no "${repo_root}/clients/julia/tests/vectors_test.jl"
    else
        info "julia not found; skipping Julia tests (try: nix develop)."
    fi

    log "Running APL tests..."
    if have apl; then
        apl -s -f "${repo_root}/clients/apl/eigen.apl" \
            -f "${repo_root}/clients/apl/tests/vectors_test.apl" -- \
            "${repo_root}/tests/vectors.txt" "${repo_root}/clients/apl/eigen.apl"
    else
        info "apl not found; skipping APL tests (try: nix develop)."
    fi

    log "Running Fortran tests..."
    if have gfortran; then
        local fortran_test="${build_dir}/fortran-vectors-test"
        gfortran -O2 -o "${fortran_test}" \
            "${repo_root}/clients/fortran/eigen.f90" \
            "${repo_root}/clients/fortran/tests/vectors_test.f90"
        "${fortran_test}" "${repo_root}/tests/vectors.txt"
    else
        info "gfortran not found; skipping Fortran tests (try: nix develop)."
    fi

    log "Running Odin tests..."
    if have odin; then
        odin test "${repo_root}/clients/odin"
    else
        info "odin not found; skipping Odin tests (try: nix develop)."
    fi

    log "Running J tests..."
    if have jconsole; then
        local j_main="${build_dir}/eigen-j-main.ijs"
        local j_test="${build_dir}/eigen-j-test.ijs"
        cat "${repo_root}/clients/j/eigen.ijs" "${repo_root}/clients/j/main.ijs" > "${j_main}"
        cat "${repo_root}/clients/j/eigen.ijs" "${repo_root}/clients/j/tests/vectors_test.ijs" > "${j_test}"
        jconsole "${j_test}" "${j_main}" "${repo_root}/tests/vectors.txt"
    else
        info "jconsole not found; skipping J tests (try: nix develop)."
    fi

    log "Running Prolog tests..."
    if have swipl; then
        EIGEN_VECTORS="${repo_root}/tests/vectors.txt" \
            swipl -q -s "${repo_root}/clients/prolog/eigen.pl" \
            -s "${repo_root}/clients/prolog/tests/vectors_test.pl"
    else
        info "swipl not found; skipping Prolog tests (try: nix develop)."
    fi

    log "Running R tests..."
    if have Rscript; then
        Rscript "${repo_root}/clients/r/tests/vectors_test.R" \
            "${repo_root}/tests/vectors.txt"
    else
        info "Rscript not found; skipping R tests (try: nix develop)."
    fi

    log "Running Octave tests..."
    if have octave; then
        octave --no-gui --quiet "${repo_root}/clients/octave/tests/vectors_test.m" \
            "${repo_root}/tests/vectors.txt"
    else
        info "octave not found; skipping Octave tests (try: nix develop)."
    fi

    log "Running COBOL tests..."
    if have cobc; then
        local cobol_test="${build_dir}/cobol-vectors-test"
        cobc -x -free -I "${repo_root}/clients/cobol" -o "${cobol_test}" \
            "${repo_root}/clients/cobol/tests/vectors_test.cob"
        "${cobol_test}" "${repo_root}/tests/vectors.txt"
    else
        info "cobc not found; skipping COBOL tests (try: nix develop)."
    fi

    log "Running BQN tests..."
    if have bqn; then
        local bqn_main="${build_dir}/eigen-bqn-main.bqn"
        local bqn_test="${build_dir}/eigen-bqn-test.bqn"
        cat "${repo_root}/clients/bqn/eigen.bqn" "${repo_root}/clients/bqn/main.bqn" > "${bqn_main}"
        cat "${repo_root}/clients/bqn/eigen.bqn" "${repo_root}/clients/bqn/tests/vectors_test.bqn" > "${bqn_test}"
        bqn "${bqn_test}" "${bqn_main}" "${repo_root}/tests/vectors.txt"
    else
        info "bqn not found; skipping BQN tests (try: nix develop)."
    fi

    # --- Batch-1 script languages (skip-if-missing, same vectors) ---

    log "Running Ruby tests..."
    if have ruby; then
        ruby "${repo_root}/clients/ruby/tests/vectors_test.rb" "${repo_root}/tests/vectors.txt"
    else
        info "ruby not found; skipping Ruby tests (try: nix develop)."
    fi

    log "Running Perl tests..."
    if have perl; then
        perl "${repo_root}/clients/perl/tests/vectors_test.pl" "${repo_root}/tests/vectors.txt"
    else
        info "perl not found; skipping Perl tests (try: nix develop)."
    fi

    log "Running PHP tests..."
    if have php; then
        php "${repo_root}/clients/php/tests/vectors_test.php" "${repo_root}/tests/vectors.txt"
    else
        info "php not found; skipping PHP tests (try: nix develop)."
    fi

    log "Running JavaScript tests..."
    if have node; then
        node "${repo_root}/clients/javascript/tests/vectors_test.js" "${repo_root}/tests/vectors.txt"
    else
        info "node not found; skipping JavaScript tests (try: nix develop)."
    fi

    log "Running Guile tests..."
    if have guile; then
        guile -s "${repo_root}/clients/guile/tests/vectors_test.scm" "${repo_root}/tests/vectors.txt"
    else
        info "guile not found; skipping Guile tests (try: nix develop)."
    fi

    log "Running Tcl tests..."
    if have tclsh; then
        tclsh "${repo_root}/clients/tcl/tests/vectors_test.tcl" "${repo_root}/tests/vectors.txt"
    else
        info "tclsh not found; skipping Tcl tests (try: nix develop)."
    fi

    log "Running Awk tests..."
    if have gawk; then
        gawk -f "${repo_root}/clients/awk/eigen.awk" \
            -f "${repo_root}/clients/awk/tests/vectors_test.awk" \
            -- "${repo_root}/tests/vectors.txt"
    else
        info "gawk not found; skipping Awk tests (try: nix develop)."
    fi

    log "Running SBCL tests..."
    if have sbcl; then
        sbcl --non-interactive --load "${repo_root}/clients/sbcl/tests/vectors_test.lisp" \
            -- "${repo_root}/tests/vectors.txt"
    else
        info "sbcl not found; skipping SBCL tests (try: nix develop)."
    fi

    log "Running Clojure tests..."
    if have clojure && have java; then
        # Nix's clojure ships a self-contained tools.jar; use it when present
        # so no Maven resolution (network) is needed, else fall back to -M.
        local clj_jar
        clj_jar="$(ls "$(dirname "$(command -v clojure)")/../libexec/"clojure-tools-*.jar 2>/dev/null | head -n1 || true)"
        if [ -n "${clj_jar}" ]; then
            java -cp "${clj_jar}" clojure.main \
                "${repo_root}/clients/clojure/tests/vectors_test.clj" "${repo_root}/tests/vectors.txt"
        else
            clojure -M "${repo_root}/clients/clojure/tests/vectors_test.clj" "${repo_root}/tests/vectors.txt"
        fi
    else
        info "clojure/java not found; skipping Clojure tests (try: nix develop)."
    fi

    log "Running Janet tests..."
    if have janet; then
        local janet_test="${build_dir}/eigen-janet-test.janet"
        cat "${repo_root}/clients/janet/eigen.janet" \
            "${repo_root}/clients/janet/tests/vectors_test.janet" > "${janet_test}"
        janet "${janet_test}" "${repo_root}/tests/vectors.txt"
    else
        info "janet not found; skipping Janet tests (try: nix develop)."
    fi

    log "Running Chicken tests..."
    if have csi; then
        local chicken_test="${build_dir}/eigen-chicken-test.scm"
        cat "${repo_root}/clients/chicken/eigen.scm" \
            "${repo_root}/clients/chicken/tests/vectors_test.scm" > "${chicken_test}"
        csi -s "${chicken_test}" "${repo_root}/tests/vectors.txt"
    else
        info "csi not found; skipping Chicken tests (try: nix develop)."
    fi

    log "Running Zig tests..."
    if have zig; then
        local zig_test="${build_dir}/eigen-zig-vectors-test"
        (cd "${repo_root}" && \
            ZIG_LOCAL_CACHE_DIR="${build_dir}/zig-cache" \
            ZIG_GLOBAL_CACHE_DIR="${build_dir}/zig-global" \
            zig build-exe --dep eigen -Mroot=clients/zig/tests/vectors_test.zig \
                -Meigen=clients/zig/eigen.zig -O ReleaseSafe -femit-bin="${zig_test}")
        "${zig_test}" "${repo_root}/tests/vectors.txt"
    else
        info "zig not found; skipping Zig tests (try: nix develop)."
    fi
}

# ------------------------------------------------------------------- clean --

clean_all() {
    log "Cleaning..."
    if [ -f "${engine_dir}/Makefile" ]; then
        make -C "${engine_dir}" clean || true
    fi
    rm -rf "${output_lib_dir}"
    rm -rf "${repo_root}/clients/rust/target" "${repo_root}/clients/go/eigen" \
        "${repo_root}/clients/elixir/_build" "${repo_root}/clients/elixir/eigen" \
        "${build_dir}/erlang-ebin" "${build_dir}/elixir-home" "${build_dir}/julia-depot"
    if [ -f "${app_dir}/pom.xml" ]; then
        mvn_cmd clean || true
    fi
}

# -------------------------------------------------------------------- main --

usage() {
    sed -n '2,14p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
}

main() {
    local do_engine=1 do_app=1 do_test=0 do_clean=0

    while [ "$#" -gt 0 ]; do
        case "$1" in
            --engine) do_app=0 ;;
            --app)    do_engine=0 ;;
            --test)   do_test=1 ;;
            --clean)  do_clean=1 ;;
            -h|--help) usage; exit 0 ;;
            *) echo "Unknown option: $1" >&2; usage; exit 1 ;;
        esac
        shift
    done

    if [ "${do_clean}" -eq 1 ]; then
        clean_all
        exit 0
    fi

    [ "${do_engine}" -eq 1 ] && build_engine
    [ "${do_app}" -eq 1 ] && build_app
    [ "${do_test}" -eq 1 ] && run_tests

    log "Done. Native library (if built): ${output_lib}"
}

main "$@"