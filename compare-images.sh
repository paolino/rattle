#!/usr/bin/env bash
# Compare a trusted upstream bootstrap with the Nix compiler. No writes in
# the earlier build tree. Link the same objects with three different images.
set -euo pipefail
umask 077
if [[ $# != 1 ]]; then
  echo "usage: $0 PATH_TO_EARLIER_RATTLE_BUILD_DIRECTORY" >&2
  exit 2
fi
build=$(realpath -- "$1")
cd "$(dirname "$0")"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cmp "$build/stage4/rattle" "$build/stage5/rattle"
cmp "$build/stage5/rattle" "$build/rattle"
export STAGE_TWO="$build/stage2"
for input in antt.shims rattle.imports; do
  test -s "$STAGE_TWO/$input"
  test ! -L "$STAGE_TWO/$input"
done
objects=("$build"/stage5/*.object)
test -s "${objects[0]}"
echo "Using ${#objects[@]} Stage 5 objects"
nix build --offline .#rattle --out-link "$work/nix-compiler"
nixbin="$work/nix-compiler/bin/rattle"
sha256sum "$build/rattle" "$nixbin"

relink() {
  local name=$1 image=$2 expected=$3
  "$build/rattle" link --library-crates core,os,access,heap,global,alloc,std \
    --crate-name rattle --output "$work/$name.link" --unproved --image "$image" "${objects[@]}"
  sha256sum "$work/$name.link"
  cmp "$work/$name.link" "$expected"
}

# The control must reproduce the earlier executable before testing Nix.
relink control "$build/cargo/x86_64-unknown-linux-musl/release/image" "$build/rattle"
for mode in vendor registry; do
  export IMAGE_MODE="$mode"
  NIX_PATH="" nix build --offline --impure --out-link "$work/$mode" --expr '
    let flake = builtins.getFlake (toString ./.);
    in import ./nix/compare-images.nix {
      base = flake.packages.x86_64-linux.rattle;
      stage2 = /. + builtins.getEnv "STAGE_TWO";
      remap = builtins.getEnv "IMAGE_MODE" == "registry";
    }'
done
cmp "$work/vendor/remaps" "$work/registry/remaps"
grep -q '=/cargo/deps/' "$work/vendor/remaps"
relink vendor "$work/vendor/bin/image" "$nixbin"
cmp "$work/registry/bin/image" "$build/cargo/x86_64-unknown-linux-musl/release/image"
relink registry "$work/registry/bin/image" "$build/rattle"
echo "The vendored paths reproduce Nix and the registry paths reproduce the earlier build."
