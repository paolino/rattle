#!/usr/bin/env bash
# Export the closure, including all runtime references, as flat release assets.
set -euo pipefail
root=$(realpath "$1")
dest=$(realpath -m "$2")
mkdir "$dest"
work=$(mktemp -d)
trap 'chmod -R u+w "$work" && rm -rf "$work"' EXIT
ca=$(nix store make-content-addressed --json "$root" | jq -er --arg root "$root" '.rewrites[$root]')
cmp "$root/bin/rattle" "$ca/bin/rattle"
nix copy --to "file://$work?compression=zstd" "$ca"
# Releases use a flat namespace. NAR hashes and content addresses stay intact.
cp "$work/nix-cache-info" "$work"/*.narinfo "$work"/nar/* "$dest/"
sed -i 's|^URL: nar/|URL: |' "$dest"/*.narinfo
printf '%s\n' "$ca" > "$dest/store-path"
cp "$root/bin/rattle" "$dest/rattle"
(cd "$dest" && sha256sum rattle > SHA256SUMS)
nix copy --from "file://$dest" --to "local?root=$work/empty" "$ca"
rmdir "$dest"/{nar,log,realisations}
cmp "$root/bin/rattle" "$work/empty$ca/bin/rattle"
echo "Verified $ca"
