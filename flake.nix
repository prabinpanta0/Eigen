{
  description = "Eigen — a multi-language terminal matrix calculator (C++ engine, Java FFM app, Go/Rust/Python clients)";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs = { self, nixpkgs }:
    let
      # NOTE: x86_64-darwin omitted — current nixpkgs no longer supports it,
      # and evaluating it breaks flake resolution for every other system.
      systems = [ "x86_64-linux" "aarch64-linux" "aarch64-darwin" ];
      # Per-system everything; assembled into the canonical
      # packages.<system>.<name> output schema at the bottom of this file.
      mk_all = system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        inherit (pkgs) stdenv;

        # C++23 shared engine (libmatcalc) — the FFM target of the Java app.
        # Built manually (not via the cmake hook) because the CMake project
        # lives in engine/, not at the flake root.
        engine = stdenv.mkDerivation {
          pname = "eigen-engine";
          version = "0.1.0";
          src = self;
          nativeBuildInputs = with pkgs; [ cmake ninja ];
          dontAutoPatchelf = true;
          dontUseCmakeConfigure = true;
          buildPhase = ''
            runHook preBuild
            cmake -S engine -B build -G Ninja -DCMAKE_BUILD_TYPE=Release
            cmake --build build
            runHook postBuild
          '';
          installPhase = ''
            runHook preInstall
            cmake --install build --prefix $out
            runHook postInstall
          '';
        };

        # Java 25 app: FFM bindings + CLI over the C++ engine.
        eigen-java = stdenv.mkDerivation {
          pname = "eigen-java";
          version = "0.1.0";
          meta.mainProgram = "eigen";
          src = self;
          nativeBuildInputs = [ pkgs.jdk25 ];
          buildPhase = ''
            runHook preBuild
            mkdir -p classes
            javac -d classes $(find app/src/main/java -name '*.java')
            runHook postBuild
          '';
          installPhase = ''
            runHook preInstall
            mkdir -p $out/share/java $out/bin
            jar --create --file $out/share/java/eigen.jar \
                --main-class matcalc.Main -C classes .
            cat > $out/bin/eigen <<'EOF'
            #!@SHELL@
            if [ -z "''${EIGEN_LIB:-}" ]; then
              EIGEN_LIB="@ENGINE_LIB@"
              export EIGEN_LIB
            fi
            exec @JAVA@ --enable-native-access=ALL-UNNAMED -jar @JAR@ "$@"
            EOF
            sed -i \
              -e "s|@SHELL@|${stdenv.shell}|g" \
              -e "s|@ENGINE_LIB@|${engine}/lib/libmatcalc.so|g" \
              -e "s|@JAVA@|${pkgs.jdk25}/bin/java|g" \
              -e "s|@JAR@|$out/share/java/eigen.jar|g" \
              $out/bin/eigen
            chmod +x $out/bin/eigen
            runHook postInstall
          '';
        };

        # Go client (stdlib only, builds offline).
        eigen-go = stdenv.mkDerivation {
          pname = "eigen-go";
          version = "0.1.0";
          meta.mainProgram = "eigen";
          src = self;
          nativeBuildInputs = [ pkgs.go ];
          dontAutoPatchelf = true;
          buildPhase = ''
            runHook preBuild
            export GOPATH=$TMPDIR/gopath GOCACHE=$TMPDIR/gocache GOPROXY=off GOFLAGS=-mod=mod
            cd clients/go
            go build -trimpath -o eigen ./cmd/eigen
            cp eigen $TMPDIR/eigen-go-bin
            runHook postBuild
          '';
          installPhase = ''
            runHook preInstall
            install -Dm755 $TMPDIR/eigen-go-bin $out/bin/eigen
            runHook postInstall
          '';
        };

        # Rust client (zero dependencies, builds offline).
        eigen-rust = stdenv.mkDerivation {
          pname = "eigen-rust";
          version = "0.1.0";
          meta.mainProgram = "eigen";
          src = self;
          nativeBuildInputs = with pkgs; [ cargo rustc ];
          dontAutoPatchelf = true;
          buildPhase = ''
            runHook preBuild
            export CARGO_HOME=$TMPDIR/cargo-home
            cd clients/rust
            cargo build --release --offline
            cp target/release/eigen $TMPDIR/eigen-rust-bin
            runHook postBuild
          '';
          installPhase = ''
            runHook preInstall
            install -Dm755 $TMPDIR/eigen-rust-bin $out/bin/eigen
            runHook postInstall
          '';
        };

        # Python client: library + expression REPL (python3 -m eigen).
        eigen-python = stdenv.mkDerivation {
          pname = "eigen-python";
          version = "0.1.0";
          meta.mainProgram = "eigen";
          src = self;
          nativeBuildInputs = [ pkgs.python3 ];
          installPhase = ''
            runHook preInstall
            site=$out/${pkgs.python3.sitePackages}
            mkdir -p $site $out/bin
            cp -r clients/python/eigen $site/
            cat > $out/bin/eigen <<'EOF'
            #!@SHELL@
            if [ -n "''${PYTHONPATH:-}" ]; then
              PYTHONPATH="@SITE@:$PYTHONPATH"
            else
              PYTHONPATH="@SITE@"
            fi
            export PYTHONPATH
            exec @PY@ -m eigen "$@"
            EOF
            sed -i \
              -e "s|@SHELL@|${stdenv.shell}|g" \
              -e "s|@SITE@|$out/${pkgs.python3.sitePackages}|g" \
              -e "s|@PY@|${pkgs.python3}/bin/python3|g" \
              $out/bin/eigen
            chmod +x $out/bin/eigen
            runHook postInstall
          '';
        };

        # --- Niche language clients (just for fun, same vectors) ---

        eigen-lua = stdenv.mkDerivation {
          pname = "eigen-lua";
          version = "0.1.0";
          meta.mainProgram = "eigen";
          src = self;
          nativeBuildInputs = [ pkgs.lua5_4 ];
          installPhase = ''
            runHook preInstall
            mkdir -p $out/share/lua $out/bin
            cp clients/lua/eigen.lua clients/lua/main.lua $out/share/lua/
            cat > $out/bin/eigen <<EOF
            #!${stdenv.shell}
            exec ${pkgs.lua5_4}/bin/lua $out/share/lua/main.lua "\$@"
            EOF
            chmod +x $out/bin/eigen
            runHook postInstall
          '';
        };

        eigen-racket = stdenv.mkDerivation {
          pname = "eigen-racket";
          version = "0.1.0";
          meta.mainProgram = "eigen";
          src = self;
          nativeBuildInputs = [ pkgs.racket ];
          installPhase = ''
            runHook preInstall
            mkdir -p $out/share/racket $out/bin
            cp clients/racket/eigen.rkt clients/racket/main.rkt $out/share/racket/
            cat > $out/bin/eigen <<EOF
            #!${stdenv.shell}
            exec ${pkgs.racket}/bin/racket $out/share/racket/main.rkt "\$@"
            EOF
            chmod +x $out/bin/eigen
            runHook postInstall
          '';
        };

        eigen-erlang = stdenv.mkDerivation {
          pname = "eigen-erlang";
          version = "0.1.0";
          meta.mainProgram = "eigen";
          src = self;
          nativeBuildInputs = [ pkgs.erlang ];
          buildPhase = ''
            runHook preBuild
            cd clients/erlang
            mkdir -p ebin
            erlc -o ebin src/eigen.erl src/eigen_cli.erl src/vectors_test.erl
            cp -r ebin $TMPDIR/eigen-erlang-ebin
            runHook postBuild
          '';
          installPhase = ''
            runHook preInstall
            mkdir -p $out/lib/erlang $out/bin
            cp -r $TMPDIR/eigen-erlang-ebin $out/lib/erlang/ebin
            cat > $out/bin/eigen <<EOF
            #!${stdenv.shell}
            exec ${pkgs.erlang}/bin/erl -noshell -pa $out/lib/erlang/ebin -s eigen_cli main -extra "\$@"
            EOF
            chmod +x $out/bin/eigen
            runHook postInstall
          '';
        };

        eigen-elixir = stdenv.mkDerivation {
          pname = "eigen-elixir";
          version = "0.1.0";
          meta.mainProgram = "eigen";
          src = self;
          nativeBuildInputs = [ pkgs.elixir ];
          buildPhase = ''
            runHook preBuild
            export HOME=$TMPDIR MIX_HOME=$TMPDIR/mix HEX_OFFLINE=1
            cd clients/elixir
            MIX_ENV=prod mix compile
            cp -r _build/prod/lib/eigen/ebin $TMPDIR/eigen-elixir-ebin
            runHook postBuild
          '';
          installPhase = ''
            runHook preInstall
            mkdir -p $out/lib/elixir $out/bin
            cp -r $TMPDIR/eigen-elixir-ebin $out/lib/elixir/ebin
            cat > $out/bin/eigen <<EOF
            #!${stdenv.shell}
            exec ${pkgs.elixir}/bin/elixir -pa $out/lib/elixir/ebin -e 'EigenCli.main(System.argv())' -- "\$@"
            EOF
            chmod +x $out/bin/eigen
            runHook postInstall
          '';
        };

        eigen-julia = stdenv.mkDerivation {
          pname = "eigen-julia";
          version = "0.1.0";
          meta.mainProgram = "eigen";
          src = self;
          installPhase = ''
            runHook preInstall
            mkdir -p $out/share/julia $out/bin
            cp clients/julia/eigen.jl clients/julia/main.jl $out/share/julia/
            cat > $out/bin/eigen <<EOF
            #!${stdenv.shell}
            exec ${pkgs.julia}/bin/julia --startup-file=no $out/share/julia/main.jl "\$@"
            EOF
            chmod +x $out/bin/eigen
            runHook postInstall
          '';
        };

        eigen-apl = stdenv.mkDerivation {
          pname = "eigen-apl";
          version = "0.1.0";
          meta.mainProgram = "eigen";
          src = self;
          installPhase = ''
            runHook preInstall
            mkdir -p $out/share/apl $out/bin
            cp clients/apl/eigen.apl clients/apl/main.apl $out/share/apl/
            cat > $out/bin/eigen <<EOF
            #!${stdenv.shell}
            exec ${pkgs.gnuapl}/bin/apl -s -f $out/share/apl/eigen.apl -f $out/share/apl/main.apl -- "\$@"
            EOF
            chmod +x $out/bin/eigen
            runHook postInstall
          '';
        };

        eigen-fortran = stdenv.mkDerivation {
          pname = "eigen-fortran";
          version = "0.1.0";
          meta.mainProgram = "eigen";
          src = self;
          nativeBuildInputs = [ pkgs.gfortran ];
          buildPhase = ''
            runHook preBuild
            gfortran -O2 -o eigen-fortran clients/fortran/eigen.f90 clients/fortran/main.f90
            runHook postBuild
          '';
          installPhase = ''
            runHook preInstall
            install -Dm755 eigen-fortran $out/bin/eigen
            runHook postInstall
          '';
        };

        eigen-odin = stdenv.mkDerivation {
          pname = "eigen-odin";
          version = "0.1.0";
          meta.mainProgram = "eigen";
          src = self;
          nativeBuildInputs = [ pkgs.odin ];
          buildPhase = ''
            runHook preBuild
            odin build clients/odin -out:eigen-odin-bin
            runHook postBuild
          '';
          installPhase = ''
            runHook preInstall
            install -Dm755 eigen-odin-bin $out/bin/eigen
            runHook postInstall
          '';
        };

        # J ships as one concatenated script (eigen.ijs ++ main.ijs).
        eigen-j = stdenv.mkDerivation {
          pname = "eigen-j";
          version = "0.1.0";
          meta.mainProgram = "eigen";
          src = self;
          installPhase = ''
            runHook preInstall
            mkdir -p $out/share/j $out/bin
            cat clients/j/eigen.ijs clients/j/main.ijs > $out/share/j/main.ijs
            cat > $out/bin/eigen <<EOF
            #!${stdenv.shell}
            exec ${pkgs.j}/bin/jconsole $out/share/j/main.ijs "\$@"
            EOF
            chmod +x $out/bin/eigen
            runHook postInstall
          '';
        };

        eigen-prolog = stdenv.mkDerivation {
          pname = "eigen-prolog";
          version = "0.1.0";
          src = self;
          installPhase = ''
            runHook preInstall
            mkdir -p $out/share/prolog $out/bin
            cp clients/prolog/eigen.pl clients/prolog/main.pl $out/share/prolog/
            cat > $out/bin/eigen <<EOF
            #!${stdenv.shell}
            printf '%s\n' "\$*" | exec ${pkgs.swi-prolog}/bin/swipl -q -s $out/share/prolog/eigen.pl -s $out/share/prolog/main.pl
            EOF
            chmod +x $out/bin/eigen
            runHook postInstall
          '';
          meta.mainProgram = "eigen";
        };

        eigen-r = stdenv.mkDerivation {
          pname = "eigen-r";
          version = "0.1.0";
          src = self;
          installPhase = ''
            runHook preInstall
            mkdir -p $out/share/R $out/bin
            cp clients/r/eigen.R clients/r/main.R $out/share/R/
            cat > $out/bin/eigen <<EOF
            #!${stdenv.shell}
            exec ${pkgs.R}/bin/Rscript $out/share/R/main.R "\$@"
            EOF
            chmod +x $out/bin/eigen
            runHook postInstall
          '';
          meta.mainProgram = "eigen";
        };

        eigen-octave = stdenv.mkDerivation {
          pname = "eigen-octave";
          version = "0.1.0";
          src = self;
          installPhase = ''
            runHook preInstall
            mkdir -p $out/share/octave $out/bin
            cp clients/octave/*.m $out/share/octave/
            cat > $out/bin/eigen <<EOF
            #!${stdenv.shell}
            exec ${pkgs.octave}/bin/octave --no-gui --quiet $out/share/octave/main.m "\$@"
            EOF
            chmod +x $out/bin/eigen
            runHook postInstall
          '';
          meta.mainProgram = "eigen";
        };

        eigen-cobol = stdenv.mkDerivation {
          pname = "eigen-cobol";
          version = "0.1.0";
          src = self;
          nativeBuildInputs = [ pkgs.gnucobol pkgs.gnucobol.bin ];
          buildPhase = ''
            runHook preBuild
            cobc -x -free -I clients/cobol -o eigen-cobol-bin clients/cobol/main.cob
            runHook postBuild
          '';
          installPhase = ''
            runHook preInstall
            install -Dm755 eigen-cobol-bin $out/bin/eigen
            runHook postInstall
          '';
          meta.mainProgram = "eigen";
        };

        # BQN ships as one concatenated script (eigen.bqn ++ main.bqn).
        eigen-bqn = stdenv.mkDerivation {
          pname = "eigen-bqn";
          version = "0.1.0";
          meta.mainProgram = "eigen";
          src = self;
          installPhase = ''
            runHook preInstall
            mkdir -p $out/share/bqn $out/bin
            cat clients/bqn/eigen.bqn clients/bqn/main.bqn > $out/share/bqn/main.bqn
            cat > $out/bin/eigen <<EOF
            #!${stdenv.shell}
            exec ${pkgs.cbqn}/bin/bqn $out/share/bqn/main.bqn "\$@"
            EOF
            chmod +x $out/bin/eigen
            runHook postInstall
          '';
        };
        # --- Batch-1 script languages (same vectors, more suffering) ---

        eigen-ruby = stdenv.mkDerivation {
          pname = "eigen-ruby";
          version = "0.1.0";
          meta.mainProgram = "eigen";
          src = self;
          nativeBuildInputs = [ pkgs.ruby ];
          installPhase = ''
            runHook preInstall
            mkdir -p $out/share/ruby $out/bin
            cp clients/ruby/eigen.rb clients/ruby/main.rb $out/share/ruby/
            cat > $out/bin/eigen <<EOF
            #!${stdenv.shell}
            exec ${pkgs.ruby}/bin/ruby $out/share/ruby/main.rb "\$@"
            EOF
            chmod +x $out/bin/eigen
            runHook postInstall '';
        };

        eigen-perl = stdenv.mkDerivation {
          pname = "eigen-perl";
          version = "0.1.0";
          meta.mainProgram = "eigen";
          src = self;
          nativeBuildInputs = [ pkgs.perl ];
          installPhase = ''
            runHook preInstall
            mkdir -p $out/share/perl $out/bin
            cp clients/perl/eigen.pl clients/perl/main.pl $out/share/perl/
            cat > $out/bin/eigen <<EOF
            #!${stdenv.shell}
            exec ${pkgs.perl}/bin/perl $out/share/perl/main.pl "\$@"
            EOF
            chmod +x $out/bin/eigen
            runHook postInstall '';
        };

        eigen-php = stdenv.mkDerivation {
          pname = "eigen-php";
          version = "0.1.0";
          meta.mainProgram = "eigen";
          src = self;
          nativeBuildInputs = [ pkgs.php ];
          installPhase = ''
            runHook preInstall
            mkdir -p $out/share/php $out/bin
            cp clients/php/eigen.php clients/php/main.php $out/share/php/
            cat > $out/bin/eigen <<EOF
            #!${stdenv.shell}
            exec ${pkgs.php}/bin/php $out/share/php/main.php "\$@"
            EOF
            chmod +x $out/bin/eigen
            runHook postInstall '';
        };

        eigen-javascript = stdenv.mkDerivation {
          pname = "eigen-javascript";
          version = "0.1.0";
          meta.mainProgram = "eigen";
          src = self;
          nativeBuildInputs = [ pkgs.nodejs ];
          installPhase = ''
            runHook preInstall
            mkdir -p $out/share/javascript $out/bin
            cp clients/javascript/eigen.js clients/javascript/main.js $out/share/javascript/
            cat > $out/bin/eigen <<EOF
            #!${stdenv.shell}
            exec ${pkgs.nodejs}/bin/node $out/share/javascript/main.js "\$@"
            EOF
            chmod +x $out/bin/eigen
            runHook postInstall '';
        };

        eigen-guile = stdenv.mkDerivation {
          pname = "eigen-guile";
          version = "0.1.0";
          meta.mainProgram = "eigen";
          src = self;
          nativeBuildInputs = [ pkgs.guile ];
          installPhase = ''
            runHook preInstall
            mkdir -p $out/share/guile $out/bin
            cp clients/guile/eigen.scm clients/guile/main.scm $out/share/guile/
            cat > $out/bin/eigen <<EOF
            #!${stdenv.shell}
            exec ${pkgs.guile}/bin/guile -s $out/share/guile/main.scm "\$@"
            EOF
            chmod +x $out/bin/eigen
            runHook postInstall '';
        };

        eigen-tcl = stdenv.mkDerivation {
          pname = "eigen-tcl";
          version = "0.1.0";
          meta.mainProgram = "eigen";
          src = self;
          nativeBuildInputs = [ pkgs.tcl ];
          installPhase = ''
            runHook preInstall
            mkdir -p $out/share/tcl $out/bin
            cp clients/tcl/eigen.tcl clients/tcl/main.tcl $out/share/tcl/
            cat > $out/bin/eigen <<EOF
            #!${stdenv.shell}
            exec ${pkgs.tcl}/bin/tclsh $out/share/tcl/main.tcl "\$@"
            EOF
            chmod +x $out/bin/eigen
            runHook postInstall '';
        };

        eigen-awk = stdenv.mkDerivation {
          pname = "eigen-awk";
          version = "0.1.0";
          meta.mainProgram = "eigen";
          src = self;
          nativeBuildInputs = [ pkgs.gawk ];
          installPhase = ''
            runHook preInstall
            mkdir -p $out/share/awk $out/bin
            cp clients/awk/eigen.awk clients/awk/main.awk $out/share/awk/
            cat > $out/bin/eigen <<EOF
            #!${stdenv.shell}
            exec ${pkgs.gawk}/bin/gawk -f $out/share/awk/eigen.awk -f $out/share/awk/main.awk -- "\$@"
            EOF
            chmod +x $out/bin/eigen
            runHook postInstall '';
        };

        eigen-sbcl = stdenv.mkDerivation {
          pname = "eigen-sbcl";
          version = "0.1.0";
          meta.mainProgram = "eigen";
          src = self;
          nativeBuildInputs = [ pkgs.sbcl ];
          installPhase = ''
            runHook preInstall
            mkdir -p $out/share/sbcl $out/bin
            cp clients/sbcl/eigen.lisp clients/sbcl/main.lisp $out/share/sbcl/
            cat > $out/bin/eigen <<EOF
            #!${stdenv.shell}
            exec ${pkgs.sbcl}/bin/sbcl --noinform --non-interactive --load $out/share/sbcl/main.lisp -- "\$@"
            EOF
            chmod +x $out/bin/eigen
            runHook postInstall '';
        };

        # Clojure via the tools.jar bundled with nixpkgs' clojure package:
        # plain clojure.main, no tools.deps resolution (offline-safe).
        eigen-clojure = stdenv.mkDerivation {
          pname = "eigen-clojure";
          version = "0.1.0";
          meta.mainProgram = "eigen";
          src = self;
          nativeBuildInputs = [ pkgs.jdk25 ];
          installPhase = ''
            runHook preInstall
            mkdir -p $out/share/clojure $out/bin
            cp clients/clojure/eigen.clj clients/clojure/main.clj $out/share/clojure/
            jar=$(echo ${pkgs.clojure}/libexec/clojure-tools-*.jar)
            cat > $out/bin/eigen <<EOF
            #!${stdenv.shell}
            exec ${pkgs.jdk25}/bin/java -cp $jar clojure.main $out/share/clojure/main.clj "\$@"
            EOF
            chmod +x $out/bin/eigen
            runHook postInstall '';
        };

        # Janet ships as one concatenated script (eigen.janet ++ main.janet).
        eigen-janet = stdenv.mkDerivation {
          pname = "eigen-janet";
          version = "0.1.0";
          meta.mainProgram = "eigen";
          src = self;
          nativeBuildInputs = [ pkgs.janet ];
          installPhase = ''
            runHook preInstall
            mkdir -p $out/share/janet $out/bin
            cat clients/janet/eigen.janet clients/janet/main.janet > $out/share/janet/main.janet
            cat > $out/bin/eigen <<EOF
            #!${stdenv.shell}
            exec ${pkgs.janet}/bin/janet $out/share/janet/main.janet "\$@"
            EOF
            chmod +x $out/bin/eigen
            runHook postInstall '';
        };

        # Chicken ships as one concatenated script (eigen.scm ++ main.scm).
        eigen-chicken = stdenv.mkDerivation {
          pname = "eigen-chicken";
          version = "0.1.0";
          meta.mainProgram = "eigen";
          src = self;
          nativeBuildInputs = [ pkgs.chicken ];
          installPhase = ''
            runHook preInstall
            mkdir -p $out/share/chicken $out/bin
            cat clients/chicken/eigen.scm clients/chicken/main.scm > $out/share/chicken/main.scm
            cat > $out/bin/eigen <<EOF
            #!${stdenv.shell}
            exec ${pkgs.chicken}/bin/csi -s $out/share/chicken/main.scm "\$@"
            EOF
            chmod +x $out/bin/eigen
            runHook postInstall '';
        };

        # Zig builds a real binary; nixpkgs' zig links it statically, so it
        # runs anywhere without patchelf.
        eigen-zig = stdenv.mkDerivation {
          pname = "eigen-zig";
          version = "0.1.0";
          meta.mainProgram = "eigen";
          src = self;
          nativeBuildInputs = [ pkgs.zig ];
          buildPhase = ''
            runHook preBuild
            export ZIG_LOCAL_CACHE_DIR=$TMPDIR/zig-cache ZIG_GLOBAL_CACHE_DIR=$TMPDIR/zig-global
            zig build-exe clients/zig/main.zig -O ReleaseSafe -femit-bin=eigen
            runHook postBuild '';
          installPhase = ''
            runHook preInstall
            install -Dm755 eigen $out/bin/eigen
            runHook postInstall '';
        };
      in
      {
        packages = {
          inherit engine eigen-java eigen-go eigen-rust eigen-python
            eigen-lua eigen-racket eigen-erlang eigen-elixir eigen-julia
            eigen-apl eigen-bqn eigen-fortran eigen-odin eigen-j eigen-prolog eigen-r eigen-octave eigen-cobol
            eigen-ruby eigen-perl eigen-php eigen-javascript eigen-guile eigen-tcl
            eigen-awk eigen-sbcl eigen-clojure eigen-janet eigen-chicken eigen-zig;
          eigen = eigen-java;
          default = eigen-java;
        };

        # One check per language, all driven by the shared tests/vectors.txt.
        checks = {
          cpp-vectors = stdenv.mkDerivation {
            name = "eigen-cpp-vectors";
            src = self;
            nativeBuildInputs = with pkgs; [ cmake ninja ];
            dontAutoPatchelf = true;
            dontUseCmakeConfigure = true;
            buildPhase = ''
              runHook preBuild
              cmake -S engine -B build -G Ninja -DCMAKE_BUILD_TYPE=Release
              cmake --build build
              runHook postBuild
            '';
            checkPhase = ''
              runHook preCheck
              ctest --test-dir build --output-on-failure
              runHook postCheck
            '';
            doCheck = true;
            installPhase = ''
              mkdir -p $out
              touch $out/cpp-vectors-ok
            '';
          };

          java-vectors = stdenv.mkDerivation {
            name = "eigen-java-vectors";
            src = self;
            nativeBuildInputs = [ pkgs.jdk25 ];
            buildPhase = ''
              runHook preBuild
              mkdir -p classes
              # Plain javac harness: no JUnit download needed in the sandbox.
              javac -d classes \
                $(find app/src/main/java -name '*.java') \
                app/src/test/java/matcalc/VectorsCheck.java
              runHook postBuild
            '';
            checkPhase = ''
              runHook preCheck
              export EIGEN_LIB="${engine}/lib/libmatcalc.so"
              java --enable-native-access=ALL-UNNAMED -cp classes \
                matcalc.VectorsCheck tests/vectors.txt
              runHook postCheck
            '';
            doCheck = true;
            installPhase = ''
              mkdir -p $out
              touch $out/java-vectors-ok
            '';
          };

          go-vectors = stdenv.mkDerivation {
            name = "eigen-go-vectors";
            src = self;
            nativeBuildInputs = [ pkgs.go ];
            buildPhase = ''
              runHook preBuild
              export GOPATH=$TMPDIR/gopath GOCACHE=$TMPDIR/gocache GOPROXY=off GOFLAGS=-mod=mod
              cd clients/go
              go test ./...
              go build -o eigen ./cmd/eigen
              ./eigen det "1,2;3,4"
              runHook postBuild
            '';
            installPhase = ''
              mkdir -p $out
              touch $out/go-vectors-ok
            '';
          };

          rust-vectors = stdenv.mkDerivation {
            name = "eigen-rust-vectors";
            src = self;
            nativeBuildInputs = with pkgs; [ cargo rustc ];
            buildPhase = ''
              runHook preBuild
              export CARGO_HOME=$TMPDIR/cargo-home
              cd clients/rust
              cargo test --offline
              runHook postBuild
            '';
            installPhase = ''
              mkdir -p $out
              touch $out/rust-vectors-ok
            '';
          };

          python-vectors = stdenv.mkDerivation {
            name = "eigen-python-vectors";
            src = self;
            nativeBuildInputs = [ pkgs.python3 ];
            buildPhase = ''
              runHook preBuild
              export PYTHONPATH=$PWD/clients/python
              python3 -m unittest discover -s clients/python/tests -v
              runHook postBuild
            '';
            installPhase = ''
              mkdir -p $out
              touch $out/python-vectors-ok
            '';
          };

          lua-vectors = stdenv.mkDerivation {
            name = "eigen-lua-vectors";
            src = self;
            nativeBuildInputs = [ pkgs.lua5_4 ];
            buildPhase = ''
              runHook preBuild
              cd clients/lua
              lua tests/vectors_test.lua
              runHook postBuild
            '';
            installPhase = ''
              mkdir -p $out
              touch $out/lua-vectors-ok
            '';
          };

          racket-vectors = stdenv.mkDerivation {
            name = "eigen-racket-vectors";
            src = self;
            nativeBuildInputs = [ pkgs.racket ];
            buildPhase = ''
              runHook preBuild
              export HOME=$TMPDIR
              raco test clients/racket/tests
              runHook postBuild
            '';
            installPhase = ''
              mkdir -p $out
              touch $out/racket-vectors-ok
            '';
          };

          erlang-vectors = stdenv.mkDerivation {
            name = "eigen-erlang-vectors";
            src = self;
            nativeBuildInputs = [ pkgs.erlang ];
            buildPhase = ''
              runHook preBuild
              cd clients/erlang
              mkdir -p ebin
              erlc -o ebin src/eigen.erl src/eigen_cli.erl src/vectors_test.erl
              erl -noshell -pa ebin -s vectors_test main -- ../../tests/vectors.txt
              runHook postBuild
            '';
            installPhase = ''
              mkdir -p $out
              touch $out/erlang-vectors-ok
            '';
          };

          elixir-vectors = stdenv.mkDerivation {
            name = "eigen-elixir-vectors";
            src = self;
            nativeBuildInputs = [ pkgs.elixir ];
            buildPhase = ''
              runHook preBuild
              export HOME=$TMPDIR MIX_HOME=$TMPDIR/mix HEX_OFFLINE=1
              cd clients/elixir
              mix test
              runHook postBuild
            '';
            installPhase = ''
              mkdir -p $out
              touch $out/elixir-vectors-ok
            '';
          };

          julia-vectors = stdenv.mkDerivation {
            name = "eigen-julia-vectors";
            src = self;
            nativeBuildInputs = [ pkgs.julia ];
            buildPhase = ''
              runHook preBuild
              export HOME=$TMPDIR JULIA_DEPOT_PATH=$TMPDIR/julia-depot
              julia --startup-file=no clients/julia/tests/vectors_test.jl
              runHook postBuild
            '';
            installPhase = ''
              mkdir -p $out
              touch $out/julia-vectors-ok
            '';
          };

          apl-vectors = stdenv.mkDerivation {
            name = "eigen-apl-vectors";
            src = self;
            nativeBuildInputs = [ pkgs.gnuapl ];
            buildPhase = ''
              runHook preBuild
              apl -s -f clients/apl/eigen.apl \
                  -f clients/apl/tests/vectors_test.apl -- \
                  "$PWD/tests/vectors.txt" "$PWD/clients/apl/eigen.apl"
              runHook postBuild
            '';
            installPhase = ''
              mkdir -p $out
              touch $out/apl-vectors-ok
            '';
          };

          fortran-vectors = stdenv.mkDerivation {
            name = "eigen-fortran-vectors";
            src = self;
            nativeBuildInputs = [ pkgs.gfortran ];
            buildPhase = ''
              runHook preBuild
              gfortran -O2 -o vectors_test clients/fortran/eigen.f90 clients/fortran/tests/vectors_test.f90
              ./vectors_test "$PWD/tests/vectors.txt"
              runHook postBuild
            '';
            installPhase = ''
              mkdir -p $out
              touch $out/fortran-vectors-ok
            '';
          };

          odin-vectors = stdenv.mkDerivation {
            name = "eigen-odin-vectors";
            src = self;
            nativeBuildInputs = [ pkgs.odin ];
            buildPhase = ''
              runHook preBuild
              odin test clients/odin
              runHook postBuild
            '';
            installPhase = ''
              mkdir -p $out
              touch $out/odin-vectors-ok
            '';
          };

          j-vectors = stdenv.mkDerivation {
            name = "eigen-j-vectors";
            src = self;
            nativeBuildInputs = [ pkgs.j ];
            buildPhase = ''
              runHook preBuild
              cat clients/j/eigen.ijs clients/j/main.ijs > $TMPDIR/eigen-j-main.ijs
              cat clients/j/eigen.ijs clients/j/tests/vectors_test.ijs > $TMPDIR/eigen-j-test.ijs
              jconsole $TMPDIR/eigen-j-test.ijs $TMPDIR/eigen-j-main.ijs "$PWD/tests/vectors.txt"
              runHook postBuild
            '';
            installPhase = ''
              mkdir -p $out
              touch $out/j-vectors-ok
            '';
          };

          prolog-vectors = stdenv.mkDerivation {
            name = "eigen-prolog-vectors";
            src = self;
            nativeBuildInputs = [ pkgs.swi-prolog ];
            buildPhase = ''
              runHook preBuild
              EIGEN_VECTORS="$PWD/tests/vectors.txt" \
                swipl -q -s clients/prolog/eigen.pl -s clients/prolog/tests/vectors_test.pl
              runHook postBuild
            '';
            installPhase = ''
              mkdir -p $out
              touch $out/prolog-vectors-ok
            '';
          };

          r-vectors = stdenv.mkDerivation {
            name = "eigen-r-vectors";
            src = self;
            nativeBuildInputs = [ pkgs.R ];
            buildPhase = ''
              runHook preBuild
              Rscript clients/r/tests/vectors_test.R "$PWD/tests/vectors.txt"
              runHook postBuild
            '';
            installPhase = ''
              mkdir -p $out
              touch $out/r-vectors-ok
            '';
          };

          octave-vectors = stdenv.mkDerivation {
            name = "eigen-octave-vectors";
            src = self;
            nativeBuildInputs = [ pkgs.octave ];
            buildPhase = ''
              runHook preBuild
              octave --no-gui --quiet clients/octave/tests/vectors_test.m "$PWD/tests/vectors.txt"
              runHook postBuild
            '';
            installPhase = ''
              mkdir -p $out
              touch $out/octave-vectors-ok
            '';
          };

          cobol-vectors = stdenv.mkDerivation {
            name = "eigen-cobol-vectors";
            src = self;
            nativeBuildInputs = [ pkgs.gnucobol pkgs.gnucobol.bin ];
            buildPhase = ''
              runHook preBuild
              cobc -x -free -I clients/cobol -o vectors_test clients/cobol/tests/vectors_test.cob
              ./vectors_test "$PWD/tests/vectors.txt"
              runHook postBuild
            '';
            installPhase = ''
              mkdir -p $out
              touch $out/cobol-vectors-ok
            '';
          };

          bqn-vectors = stdenv.mkDerivation {
            name = "eigen-bqn-vectors";
            src = self;
            nativeBuildInputs = [ pkgs.cbqn ];
            buildPhase = ''
              runHook preBuild
              cat clients/bqn/eigen.bqn clients/bqn/main.bqn > $TMPDIR/eigen-main.bqn
              cat clients/bqn/eigen.bqn clients/bqn/tests/vectors_test.bqn > $TMPDIR/eigen-bqn-test.bqn
              bqn $TMPDIR/eigen-bqn-test.bqn $TMPDIR/eigen-main.bqn "$PWD/tests/vectors.txt"
              runHook postBuild
            '';
            installPhase = ''
              mkdir -p $out
              touch $out/bqn-vectors-ok
            '';
          };
          ruby-vectors = stdenv.mkDerivation {
            name = "eigen-ruby-vectors";
            src = self;
            nativeBuildInputs = [ pkgs.ruby ];
            buildPhase = ''
              runHook preBuild
              ruby clients/ruby/tests/vectors_test.rb "$PWD/tests/vectors.txt"
              runHook postBuild '';
            installPhase = ''
              mkdir -p $out
              touch $out/ruby-vectors-ok'';
          };

          perl-vectors = stdenv.mkDerivation {
            name = "eigen-perl-vectors";
            src = self;
            nativeBuildInputs = [ pkgs.perl ];
            buildPhase = ''
              runHook preBuild
              perl clients/perl/tests/vectors_test.pl "$PWD/tests/vectors.txt"
              runHook postBuild '';
            installPhase = ''
              mkdir -p $out
              touch $out/perl-vectors-ok'';
          };

          php-vectors = stdenv.mkDerivation {
            name = "eigen-php-vectors";
            src = self;
            nativeBuildInputs = [ pkgs.php ];
            buildPhase = ''
              runHook preBuild
              php clients/php/tests/vectors_test.php "$PWD/tests/vectors.txt"
              runHook postBuild '';
            installPhase = ''
              mkdir -p $out
              touch $out/php-vectors-ok'';
          };

          javascript-vectors = stdenv.mkDerivation {
            name = "eigen-javascript-vectors";
            src = self;
            nativeBuildInputs = [ pkgs.nodejs ];
            buildPhase = ''
              runHook preBuild
              node clients/javascript/tests/vectors_test.js "$PWD/tests/vectors.txt"
              runHook postBuild '';
            installPhase = ''
              mkdir -p $out
              touch $out/javascript-vectors-ok'';
          };

          guile-vectors = stdenv.mkDerivation {
            name = "eigen-guile-vectors";
            src = self;
            nativeBuildInputs = [ pkgs.guile ];
            buildPhase = ''
              runHook preBuild
              guile -s clients/guile/tests/vectors_test.scm "$PWD/tests/vectors.txt"
              runHook postBuild '';
            installPhase = ''
              mkdir -p $out
              touch $out/guile-vectors-ok'';
          };

          tcl-vectors = stdenv.mkDerivation {
            name = "eigen-tcl-vectors";
            src = self;
            nativeBuildInputs = [ pkgs.tcl ];
            buildPhase = ''
              runHook preBuild
              tclsh clients/tcl/tests/vectors_test.tcl "$PWD/tests/vectors.txt"
              runHook postBuild '';
            installPhase = ''
              mkdir -p $out
              touch $out/tcl-vectors-ok'';
          };

          awk-vectors = stdenv.mkDerivation {
            name = "eigen-awk-vectors";
            src = self;
            nativeBuildInputs = [ pkgs.gawk ];
            buildPhase = ''
              runHook preBuild
              gawk -f clients/awk/eigen.awk -f clients/awk/tests/vectors_test.awk \
                -- "$PWD/tests/vectors.txt"
              runHook postBuild '';
            installPhase = ''
              mkdir -p $out
              touch $out/awk-vectors-ok'';
          };

          sbcl-vectors = stdenv.mkDerivation {
            name = "eigen-sbcl-vectors";
            src = self;
            nativeBuildInputs = [ pkgs.sbcl ];
            buildPhase = ''
              runHook preBuild
              sbcl --non-interactive --load clients/sbcl/tests/vectors_test.lisp \
                -- "$PWD/tests/vectors.txt"
              runHook postBuild '';
            installPhase = ''
              mkdir -p $out
              touch $out/sbcl-vectors-ok'';
          };

          clojure-vectors = stdenv.mkDerivation {
            name = "eigen-clojure-vectors";
            src = self;
            nativeBuildInputs = [ pkgs.jdk25 ];
            buildPhase = ''
              runHook preBuild
              java -cp ${pkgs.clojure}/libexec/clojure-tools-*.jar clojure.main \
                clients/clojure/tests/vectors_test.clj "$PWD/tests/vectors.txt"
              runHook postBuild '';
            installPhase = ''
              mkdir -p $out
              touch $out/clojure-vectors-ok'';
          };

          janet-vectors = stdenv.mkDerivation {
            name = "eigen-janet-vectors";
            src = self;
            nativeBuildInputs = [ pkgs.janet ];
            buildPhase = ''
              runHook preBuild
              cat clients/janet/eigen.janet clients/janet/tests/vectors_test.janet \
                > $TMPDIR/eigen-janet-test.janet
              janet $TMPDIR/eigen-janet-test.janet "$PWD/tests/vectors.txt"
              runHook postBuild '';
            installPhase = ''
              mkdir -p $out
              touch $out/janet-vectors-ok'';
          };

          chicken-vectors = stdenv.mkDerivation {
            name = "eigen-chicken-vectors";
            src = self;
            nativeBuildInputs = [ pkgs.chicken ];
            buildPhase = ''
              runHook preBuild
              cat clients/chicken/eigen.scm clients/chicken/tests/vectors_test.scm \
                > $TMPDIR/eigen-chicken-test.scm
              csi -s $TMPDIR/eigen-chicken-test.scm "$PWD/tests/vectors.txt"
              runHook postBuild '';
            installPhase = ''
              mkdir -p $out
              touch $out/chicken-vectors-ok'';
          };

          zig-vectors = stdenv.mkDerivation {
            name = "eigen-zig-vectors";
            src = self;
            nativeBuildInputs = [ pkgs.zig ];
            buildPhase = ''
              runHook preBuild
              export ZIG_LOCAL_CACHE_DIR=$TMPDIR/zig-cache ZIG_GLOBAL_CACHE_DIR=$TMPDIR/zig-global
              zig build-exe --dep eigen -Mroot=clients/zig/tests/vectors_test.zig \
                -Meigen=clients/zig/eigen.zig -O ReleaseSafe -femit-bin=vectors_test
              ./vectors_test "$PWD/tests/vectors.txt"
              runHook postBuild '';
            installPhase = ''
              mkdir -p $out
              touch $out/zig-vectors-ok'';
          };
        };

        devShells.default = pkgs.mkShell {
          packages = with pkgs; [
            cmake ninja clang-tools pkg-config jq
            jdk25 maven
            cargo rustc
            go
            python3
            lua5_4 racket erlang elixir julia gnuapl cbqn gfortran odin j swi-prolog R octave gnucobol
            ruby perl php nodejs guile tcl gawk sbcl clojure janet chicken zig
          ];
          shellHook = ''
            echo "Eigen dev shell — C++ engine, Java 25 (FFM), Go, Rust, Python"
            echo "  nix build .#eigen-go | .#eigen-rust | .#eigen-python | .#engine"
            echo "  nix flake check   # all language test suites vs tests/vectors.txt"
            echo "  ./build.sh --test # same, without Nix"
          '';
        };

        apps.default = {
          type = "app";
          program = "${eigen-java}/bin/eigen";
        };
        };
      all = nixpkgs.lib.genAttrs systems mk_all;
    in
    {
      packages = nixpkgs.lib.mapAttrs (_: v: v.packages) all;
      checks = nixpkgs.lib.mapAttrs (_: v: v.checks) all;
      devShells = nixpkgs.lib.mapAttrs (_: v: v.devShells) all;
      apps = nixpkgs.lib.mapAttrs (_: v: v.apps) all;
    };
}
