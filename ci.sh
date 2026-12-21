#!/usr/bin/env bash
# Run the fixture independently in the Nix sandbox and the development shell.
set -euo pipefail
cd "$(dirname "$0")"
nix flake check --no-eval-cache "$@"
nix develop --quiet "$@" -c bash -euo pipefail nix/test-translation.sh
