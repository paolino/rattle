{ pkgs, rattle-src, lean, antt, translation }:

let
  inherit (translation) antt-core translator-rust dump;
  runner = pkgs.runCommand "lean-to-antt-runner" {
    nativeBuildInputs = [ pkgs.patch ];
  } ''
    tools=${rattle-src}/antt/mathlib/tools
    mkdir -p "$out/tools/translate" "$out/antt"
    cd "$out/tools"
    cp "$tools"/{run.sh,check.py} .
    chmod u+w run.sh
    patch --fuzz=0 -p1 < ${./named-modules.patch}
    ln -s ${translator-rust}/base translate/base
    cp -rL ${rattle-src}/antt/lib "$out/antt/lib"
  '';
  runtime = [ lean antt antt-core pkgs.bash pkgs.coreutils pkgs.python3 ];
in
pkgs.writeShellApplication {
  name = "lean-to-antt";
  runtimeInputs = runtime;
  text = ''
    # No host Cargo, elan, signature-only mode, user cache or Python modules.
    umask 077
    if (( $# < 3 )); then
      echo 'usage: lean-to-antt CHECKOUT WORK MODULE [MODULE ...]' >&2
      exit 2
    fi
    if ! [[ "''${JOBS:-6}" =~ ^[1-9][0-9]*$ ]]; then
      echo 'JOBS must be a positive integer' >&2
      exit 2
    fi
    if ! [[ "''${TASK_MEMORY:-8GiB}" =~ ^[1-9][0-9]*(MiB|GiB)$ ]]; then
      echo 'TASK_MEMORY must be a positive number of MiB or GiB' >&2
      exit 2
    fi
    checkout=$(realpath -- "$1")
    work=$(realpath -m -- "$2")
    shift 2
    if [[ $checkout == *:* || $work == *:* ]]; then
      echo 'Lean search paths cannot contain a colon' >&2
      exit 2
    fi
    env -i PATH=${pkgs.lib.makeBinPath runtime} LC_ALL=C.UTF-8 \
      JOBS="''${JOBS:-6}" TASK_MEMORY="''${TASK_MEMORY:-8GiB}" \
      ANTT=${runner}/antt DUMP=${dump} TRANSLATOR=${translator-rust} \
      bash ${runner}/tools/run.sh small "$checkout" "$work" "$@"
  '';
}
