#!/usr/bin/env bash
set -euo pipefail
repo=$1 upstream=$2 assets=$3
tag=nix-${upstream:0:7}
root=$(cat "$assets/store-path")
hash=$(cut -d' ' -f1 "$assets/SHA256SUMS")
cat <<DOC
Rattle and AnTT for x86_64 Linux from [upstream ${upstream:0:7}](https://github.com/anthropics/rattle/commit/$upstream).
With Nix and the nix-command feature enabled, copy the content-addressed closure and enter a shell.

\`\`\`sh
root=$root
nix copy --from https://github.com/$repo/releases/download/$tag "\$root"
nix shell "\$root"
\`\`\`

For a persistent installation, use \`nix profile add "\$root"\` after copying.
The SHA-256 of \`bin/rattle\` is \`$hash\`.
See [NIX.md](https://github.com/$repo/blob/$tag/NIX.md) for the bootstrap and translator.
DOC
