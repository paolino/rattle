{ pkgs, rattle-src, toolchain, cargoConfig, lean }:

let
  src = "${rattle-src}/antt";
  tr = "${src}/mathlib/tools/translate";
in {
  # antt-core is the separate, elaborator-free rechecker. It uses the
  # same vendored workspace lock and pinned nightly as the bootstrap.
  antt-core = pkgs.stdenv.mkDerivation {
    pname = "antt-core";
    version = "0-unstable-${rattle-src.shortRev or "dirty"}";
    inherit src;
    nativeBuildInputs = [ toolchain ];
    dontConfigure = true;
    buildPhase = ''
      export HOME="$TMPDIR/home" CARGO_HOME="$TMPDIR/cargo"
      mkdir -p "$HOME" "$CARGO_HOME"
      cp ${cargoConfig} "$CARGO_HOME/config.toml"
      cargo build --frozen --release -j "$NIX_BUILD_CORES" -p antt-core --bin antt-core
    '';
    installPhase = ''
      install -Dm755 target/release/antt-core "$out/bin/antt-core"
    '';
    meta.mainProgram = "antt-core";
  };

  translator-rust = pkgs.stdenv.mkDerivation {
    pname = "lean-antt-translate";
    version = "0-unstable-${rattle-src.shortRev or "dirty"}";
    nativeBuildInputs = [ toolchain ];
    # The translator is a separate, dependency-free workspace. Materialize
    # its two links into third_party/lean4 before leaving the source tree.
    dontUnpack = true;
    dontConfigure = true;
    buildPhase = ''
      cp -rL ${tr} translator
      chmod -R u+w translator
      cd translator
      export HOME="$TMPDIR/home" CARGO_HOME="$TMPDIR/cargo"
      mkdir -p "$HOME" "$CARGO_HOME"
      cp ${cargoConfig} "$CARGO_HOME/config.toml"
      cargo build --release --frozen --bin tr
    '';
    installPhase = ''
      install -Dm755 target/release/tr "$out/bin/tr"
      cp -r base "$out/base"
    '';
    meta.mainProgram = "tr";
  };

  dump = pkgs.stdenv.mkDerivation {
    pname = "lean-antt-dump";
    version = lean.version;
    nativeBuildInputs = [ lean ];
    dontUnpack = true;
    dontConfigure = true;
    buildPhase = ''
      cp -rL ${tr}/lean/* .
      lean -c Dump.c Dump.lean
      leanc -O2 -o dump Dump.c dump.c
      cp -L ${tr}/base/TrOv.lean .
      lean -o TrOv.olean TrOv.lean
      LEAN_PATH="$PWD" LEAN_SYSROOT="${lean}" ./dump overrides.dump -a TrOv
    '';
    installPhase = ''
      install -Dm755 dump "$out/bin/dump"
      install -Dm644 overrides.dump "$out/share/overrides.dump"
    '';
    meta.mainProgram = "dump";
  };
}
