# Used both by the Nix check and by the development shell gate.
set -euo pipefail
umask 077
work=$(mktemp -d)
trap 'chmod -R u+w "$work"; rm -rf "$work"' EXIT
cd "$work"
mkdir -p "example project/Example"
cd "example project"

cat > Seed.lean <<'LEAN'
namespace Seed

def bump (n : Nat) := n + 1

end Seed
LEAN
cat > Example/Use.lean <<'LEAN'
import Seed

theorem bump_zero : Seed.bump 0 = 1 := rfl
LEAN
cat > Main.lean <<'LEAN'
import Example.Use

def main : IO Unit := IO.println (Seed.bump 0)
LEAN
cat > lakefile.toml <<'LAKE'
name = "example"
defaultTargets = ["example"]

[[lean_lib]]
name = "Seed"

[[lean_lib]]
name = "Example"
roots = ["Example.Use"]

[[lean_exe]]
name = "example"
root = "Main"
LAKE
export HOME="$work/home"
mkdir "$HOME"
unset LEAN_PATH LEAN_SRC_PATH
lake build
test "$(.lake/build/bin/example)" = 1

# Both named modules must contribute declarations, including the theorem.
out="$work/translations here"
JOBS=2 lean-to-antt . "$out" Seed Example.Use | tee "$work/verdict"
grep -q '^PASSED: ' "$work/verdict"
for report in "$out/out/fail.tsv" "$out/left-out.tsv"; do
  test -f "$report" && test ! -s "$report" || exit 1
done
grep -Fq '"lean":"Seed.bump"' "$out/out/draft/Seed.jsonl"
grep -Fq '"lean":"bump_zero"' "$out/out/draft/Example.Use.jsonl"
test -s "$out/statements/axioms.txt"

# Refuse a missing named module and an existing destination before reuse.
for pair in 'missing NoModule' 'existing Seed'; do
  read -r dir name <<< "$pair"
  mkdir -p "$work/$dir"
  if [[ $dir == existing ]]; then echo keep > "$work/$dir/marker"; fi
  status=0
  lean-to-antt . "$work/$dir" "$name" > "$work/$dir.log" 2>&1 || status=$?
  test "$status" = 2
done
grep -q 'missing compiled project module' "$work/missing.log"
grep -q 'WORK must be empty' "$work/existing.log"
grep -qx keep "$work/existing/marker"
echo "Verified two named modules and both refusal controls."
