{ pkgs }:

# The official release includes the commit ID stored in the project's .olean
# files. The nixpkgs source build sets USE_GITHASH=OFF.
pkgs.stdenv.mkDerivation rec {
  pname = "lean-bin";
  version = "4.35.0";
  src = pkgs.fetchurl {
    url = "https://github.com/leanprover/lean4/releases/download/v${version}/lean-${version}-linux.tar.zst";
    hash = "sha256-colZekRUMkbJInuMrlAXZ+CVzhf21Ei5X8So3Jcmj20=";
  };

  nativeBuildInputs = [ pkgs.zstd pkgs.patchelf pkgs.makeWrapper ];
  dontConfigure = true;
  dontBuild = true;
  dontFixup = true;
  installPhase = ''
    mkdir "$out"
    mv bin lib share include src LICENSE* "$out/"
    for exe in "$out"/bin/*; do
      if [[ ! -L "$exe" ]] && patchelf --print-interpreter "$exe" >/dev/null 2>&1; then
        patchelf --set-interpreter ${pkgs.stdenv.cc.bintools.dynamicLinker} "$exe"
      fi
    done
    patchShebangs "$out/bin"

    # Use a Nix-aware linker for the generated C. Keep the release's own
    # headers, libraries, Lean executable and compiled modules together.
    makeWrapper ${pkgs.stdenv.cc}/bin/cc "$out/bin/lean-cc" \
      --add-flags "-L$out/lib"
    for exe in leanc lake; do
      wrapProgram "$out/bin/$exe" --set LEAN_CC "$out/bin/lean-cc"
    done
    "$out/bin/lean" --version | grep -F 'version 4.35.0,' | \
      grep -F eb6cafb7290e8bd5f2937522d8d804f58f02bafc
    test "$("$out/bin/lean" --print-prefix)" = "$out"
  '';
  meta.mainProgram = "lean";
}
