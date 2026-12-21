# Rattle and Lean to AnTT on x86_64 Linux

This flake builds [Rattle](https://github.com/anthropics/rattle/tree/3237c1496bb7566637d2bacf51c67d8c984d4e56)
and runs the upstream `small` translation pipeline on named Lean modules.
The translator can be used without building the self-hosted compiler.

## Use the compiler without compiling it

For the standalone compiler pinned to upstream `3237c14`, use Nix with flakes.

```sh
nix shell github:lambdasistemi/rattle#prebuilt
```

For Rattle **and** the AnTT checker, copy the complete content-addressed closure.
These commands use Nix with the nix-command feature. They need no extra signing key.

```sh
root=/nix/store/g3w6zd9vmm714cfzy2l0772956246pg5-rattle-0-unstable-3237c14
nix copy --from https://github.com/paolino/rattle/releases/download/nix-3237c14 "$root"
nix shell "$root"
```

Use `nix profile add "$root"` to keep both tools on PATH. The content address
pins all 24 store paths. The executable hash below is unchanged after conversion.
The Lean translator has a separate package.

## Daily upstream merge

At 02:17 UTC the [organization workflow](https://github.com/lambdasistemi/rattle/actions/workflows/nix.yml)
runs on EPYC. It also supports manual dispatch on main. It merges upstream main
locally, stops for conflicts or changes to the fork's workflow and packaging,
builds the full compiler with Nix and runs the translation check. Nix can reuse
an unchanged derivation. A separate job verifies the merged tree matches the
build before pushing to main. It publishes the closure once per upstream
revision. Each [release](https://github.com/lambdasistemi/rattle/releases)
includes its own pinned install commands. The standalone package above stays
at its named release until its URL and hash are updated together.

## Check a project

Use Nix with flakes and a Linux sandbox. Build the Lean project first
with the official Lean 4.35.0 release. Pass the checkout directory,
an empty or nonexistent output directory and one or more module names.

```bash
nix build .#translator --no-link
out=$(mktemp -d)
nix run --offline .#translate -- /path/to/checkout "$out" Example.One
```

For multiple modules, append names such as `Example.One Example.Two`.
The app reads `.lake/build/lib/lean` and the standard Lake package
directories. Module names have no file extension. They refer to project
modules. Dependencies must already be compiled. A missing module or a
nonempty destination is an error. Use a fresh directory per run.

The checkout is a runtime argument. Keep private projects and generated
outputs outside this flake so they stay out of the Nix store. First use
can fetch the locked sources, fixed-output archives and binary caches.
Cargo uses frozen or offline builds in the sandbox. Once the inputs and
outputs are available locally, add `--offline` to Nix commands.
The app launches the packaged tools with a fresh environment and does
not call Cargo, Lake, elan or a network service.

A zero exit and `PASSED` mean the upstream `--all` check passed, including
the final check by both AnTT kernels. See `out/draft/*.jsonl` for Lean
names, `tree/src` for AnTT, `out/fail.tsv` for translation failures,
`left-out.tsv` for omissions and `statements` for checked assumptions.
Counted declarations include dependencies and generated helpers. A
failed run may leave partial output. Treat the exit code as authoritative.
The checker has an explicit axiom and native extension policy in upstream
`antt/mathlib/tools/check.py`. This check alone establishes neither fidelity
to the original Lean statements nor compiler correctness.

`JOBS` defaults to 6. `TASK_MEMORY` defaults to 8GiB per task. Use a positive
integer with MiB or GiB units. Increasing it can increase peak memory
across parallel workers. Neither setting changes the checks performed.

## Build the compiler

```bash
nix build -L .#rattle --cores 12 --out-link result-rattle
sha256sum result-rattle/bin/rattle
cmp result-rattle/bin/rattle /path/to/earlier/rattle
```

Use a builder with the `big-parallel` system feature. The upstream
`bootstrap.sh` starts from the Rust checker, generates the bootstrap
compiler and rebuilds Rattle through Stage 5. It compares all of
Stages 4 and 5 before installing the binary. Nix leaves the compiler
unstripped and does not rewrite its ELF paths. The stage comparison
checks convergence of this build. Cross-environment byte equality
requires a separate comparison.

## Outputs and indicative elapsed times

These are local observations with shared CPU load and cached dependencies.
The earlier full build used an FHS environment and took 199 min 28 s.

| Output | Purpose | Time |
| --- | --- | --- |
| `rattle`, `default` | Full bootstrap, installs `rattle` and `antt` | 3 h 53 min 53 s |
| `antt` | Stage 0 checker alone | 19 min 46 s of Rust compilation in this bootstrap |
| `lean` | Official Lean 4.35.0, Lake and C compiler wrapper | Part of the 95 s tools build |
| `dump` | Lean and C exporter with precomputed base overrides | Same tools build |
| `translator-rust` | Standalone `tr` and its base library | Same tools build |
| `antt-core` | Independent rechecker without elaboration | Same tools build |
| `translator`, app `translate` | `lean-to-antt` and the upstream runner with named roots | About 12 s to assemble after dependencies, seconds for small projects |
| app `test-translation`, check `translation` | Build and run a Lake fixture, check two named modules and two refusal cases | About 14 s in the sandbox with tools built |
| `devShells.default` | Pinned Rust, musl target, Lean, checker and translator | Cached shell and fixture together take seconds |

## Reproduce the checks

```bash
nix flake check -L
nix run .#test-translation
./ci.sh --offline
```

The local CI script runs both the flake check and a separate test inside
`nix develop`. Use `./ci.sh` on first use to allow fetching missing
inputs. The small checks do not build the full compiler.

The compiler source comes from this checkout. `flake.lock` pins nixpkgs and rust-overlay. Rust comes from
the source's `nightly-2026-08-15` toolchain with the musl target.
The AnTT workspace uses a vendor directory generated from its Cargo.lock.
The standalone translator has a separate lockfile and no external crates.
Its links into the pinned source are materialized at build time.
The [runner patch](nix/named-modules.patch) supplies prebuilt tools and
passes one `-m` per module. The official Lean archive has SHA-256
`7289597a44543246c9227b8cae501767e095ce17f6d448b95fc4a8dc97268f6d`.
The build checks compiler commit
`eb6cafb7290e8bd5f2937522d8d804f58f02bafc` for object compatibility.

## Compiler comparison on 20 December 2026

The full Nix bootstrap completed in 3 h 53 min 53 s, including input
realization. Its recursive comparison found Stages 4 and 5 identical.
The installed executable has the same hash as the Stage 5 build output.
A separate Stage 0 AnTT build also matched the installed checker.

| Compiler | Bytes | SHA-256 |
| --- | ---: | --- |
| Nix | 111,865,824 | `d1f3a4fe775e090cf5aea9930d5a35e694679372661772f3e90e0321d9f6937f` |
| Earlier FHS build | 111,869,920 | `f33002fbf311d44a0c1d4df229dbcbed5bdb06e401a992fb12f615fdc35747e0` |

Both builds use Rust `d453bdd8f092d099bc336f0bda4163f809ad18e0`.
Cargo's `trim-paths = "all"` keeps virtual source paths in the Rust image.
Nineteen dependency paths use `/cargo/deps/` with the vendored sources
and `/cargo/registry/25cdd57fae9f0462/` with the earlier registry.
Rust read-only data is 384 bytes shorter in the Nix compiler. The
subsequent Rattle load segments start one 4 KiB page earlier.

The relink test reproduced each executable byte for byte. With Cargo's
normal vendor mapping it produced the Nix hash. Changing only that mapping
to the earlier registry prefix reproduced both the earlier Rust image and
the FHS compiler, including its hash. The default flake uses the vendor
mapping. This test isolates the cross-environment difference without a
second independent full bootstrap.

### Reproduce the comparison

Use an existing, trusted build of this exact upstream revision with its
intermediate products intact. Pass the directory containing `stage2`,
`stage5`, `cargo` and `rattle`.

```bash
./compare-images.sh /path/to/rattle/rattle/build
```

The diagnostic first relinks the original Rust image and checks the
control output. It reuses the same 209 Stage 5 objects and the same
two Stage 2 inputs for both trials. It builds the Rust image twice
using the flake's vendored dependencies, changing only the destination
prefix of Cargo's dependency path mappings for the second build.
The standard compiler derivation is unaffected. The script runs Nix
offline and uses impure evaluation to locate these two local inputs.
The builds themselves run in the sandbox. Each diagnostic image took
about 22 min 20 s when built concurrently on this host. The script runs
them in sequence if neither is cached.

### Resource planning

Upstream Stage 1 sets its parallelism from the number of CPUs and
available memory at the start of that stage. Even with `--cores 12`,
this run started 36 workers and later experienced memory pressure on
a shared 251 GiB host. For a smaller worker budget, override `JOBS`
inside the derivation. This selects a separate build. The following
variant was evaluated with `--dry-run` only.

```bash
nix build --impure --out-link result-limited --expr '
  let f = builtins.getFlake (toString ./.);
  in f.packages.x86_64-linux.rattle.overrideAttrs { JOBS = "6"; }'
```

Stage 1 uses the upstream unproved bootstrap and reported 11 functions
left as stubs in both environments. This warning concerns the intermediate
bootstrap executable. The final compiler has no end-to-end correctness
theorem. The Lean translator and AnTT checks are separate from bootstrap.
