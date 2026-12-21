{ base, stage2, remap ? false }:
# Only used by compare-images.sh. Keep the two diagnostic builds separate
# from the normal compiler. Reuse exactly the earlier Stage 2 link inputs.
# Record Cargo's path mappings before changing the destination prefix for
# vendored dependencies to the registry ID embedded by the earlier build.
base.overrideAttrs (_: {
  pname = "rattle-image-" + (if remap then "registry" else "vendor");
  buildPhase = ''
    runHook preBuild
    cd rattle
    source bootstrap/steps.sh
    mkdir -p build/stage2
    cp ${stage2 + "/antt.shims"} build/stage2/antt.shims
    cp ${stage2 + "/rattle.imports"} build/stage2/rattle.imports
    sed -i '/^exec /i for arg in "$@"; do case "$arg" in --remap-path-prefix=*) echo "$arg" >>/build/remaps;; esac; done' bootstrap/for-musl.sh
    ${if remap then ''sed -i '/^exec /i set -- "''${@/=\\/cargo\\/deps\\//=\\/cargo\\/registry\\/25cdd57fae9f0462\\/}"' bootstrap/for-musl.sh'' else ""}
    build_image
    runHook postBuild
  '';
  installPhase = ''
    install -Dm755 "$image" "$out/bin/image"
    sort -u /build/remaps > "$out/remaps"
  '';
})
