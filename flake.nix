{
  description = "Nix build of Anthropic's Rattle compiler and the AnTT proof checker";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    rust-overlay = {
      url = "github:oxalica/rust-overlay";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { self, nixpkgs, rust-overlay }:
    let
      # Build this checkout. Only exclude the fork's packaging and CI files.
      # Keep the upstream tree's original store identity for the first build.
      source = builtins.path {
        path = ./.;
        name = "source";
        filter = path: _: !(builtins.elem (toString path) (map (name: "${toString ./.}/${name}") [
          ".gitignore" ".github" "NIX.md" "ci.sh" "compare-images.sh" "flake.nix" "flake.lock" "nix"
        ]));
      };
      rattle-src = {
        outPath = source;
        shortRev =
          if builtins.baseNameOf source == "08k27vkcwav24jmwimpk21yfxaf9nxzc-source"
          then "3237c14"
          else builtins.substring 0 7 (builtins.baseNameOf source);
      };
      system = "x86_64-linux";
      pkgs = import nixpkgs {
        inherit system;
        overlays = [ rust-overlay.overlays.default ];
      };
      lib = pkgs.lib;

      # The toolchain that antt/rust-toolchain.toml names, with the musl target bootstrap.sh adds.
      toolchainFile = builtins.fromTOML (builtins.readFile "${rattle-src}/antt/rust-toolchain.toml");
      channel = toolchainFile.toolchain.channel; # nightly-YYYY-MM-DD
      date = lib.removePrefix "nightly-" channel;
      toolchain = pkgs.rust-bin.nightly.${date}.minimal.override {
        extensions = toolchainFile.toolchain.components or [ ];
        targets = [ "x86_64-unknown-linux-musl" ];
      };

      # Every crate of antt's lock file, so that no step needs the network.
      vendored = pkgs.rustPlatform.importCargoLock {
        lockFile = "${rattle-src}/antt/Cargo.lock";
      };
      cargoConfig = pkgs.writeText "cargo-config.toml" ''
        [source.crates-io]
        replace-with = "vendored-sources"
        [source.vendored-sources]
        directory = "${vendored}"
        [net]
        offline = true
      '';

      tools = with pkgs; [
        toolchain
        bash
        coreutils
        findutils
        gawk
        gnused
        gnugrep
        diffutils
        gnutar
        gzip
        which
        file
      ];

      lean = import ./nix/lean.nix { inherit pkgs; };
      translation = import ./nix/tools.nix {
        inherit pkgs rattle-src toolchain cargoConfig lean;
      };

      translator = import ./nix/translator.nix {
        inherit pkgs rattle-src lean translation;
        antt = self.packages.${system}.antt;
      };

      testTranslation = pkgs.writeShellApplication {
        name = "test-translation";
        runtimeInputs = [ lean translator pkgs.coreutils pkgs.gnugrep ];
        text = builtins.readFile ./nix/test-translation.sh;
      };

      common = {
        src = rattle-src;
        nativeBuildInputs = tools;
        dontConfigure = true;
        dontStrip = true; # the compiler's stages are compared byte for byte
        dontPatchELF = true;
        postUnpack = ''
          patchShebangs --build "$sourceRoot"
        '';
        preBuild = ''
          export HOME=$TMPDIR/home CARGO_HOME=$TMPDIR/cargo-home
          mkdir -p "$HOME" "$CARGO_HOME"
          install -m 644 ${cargoConfig} "$CARGO_HOME/config.toml"
        '';
      };
    in
    {
      packages.${system} = {
        inherit lean translator;

        cache-tools = pkgs.buildEnv {
          name = "rattle-cache-tools";
          paths = [ pkgs.jq pkgs.diffutils ];
        };

        # Pin the downloadable standalone compiler independently of upstream HEAD.
        prebuilt = let
          binary = pkgs.fetchurl {
            url = "https://github.com/paolino/rattle/releases/download/nix-3237c14/rattle";
            hash = "sha256-0fOk/ndeCQz1rqmTDVo15pRnk3JmF3Lz6Q4DIdn2k38=";
          };
        in pkgs.runCommand "rattle-bin-3237c14" { meta.mainProgram = "rattle"; } ''
          install -Dm755 ${binary} "$out/bin/rattle"
        '';
        inherit (translation) antt-core dump translator-rust;

        # Stage 0 only: the AnTT proof checker, about twenty minutes on the reference host.
        antt = pkgs.stdenv.mkDerivation (common // {
          pname = "antt";
          version = "0-unstable-${rattle-src.shortRev or "dirty"}";
          buildPhase = ''
            runHook preBuild
            cd rattle
            source bootstrap/steps.sh
            build_antt
            runHook postBuild
          '';
          installPhase = ''
            install -D build/cargo/release/antt $out/bin/antt
          '';
        });

        # The full bootstrap: antt, then the compiler rebuilt by itself until two stages match.
        # Four to six hours on 12 cores with 32 GiB.
        rattle = pkgs.stdenv.mkDerivation (common // {
          pname = "rattle";
          version = "0-unstable-${rattle-src.shortRev or "dirty"}";
          requiredSystemFeatures = [ "big-parallel" ];
          buildPhase = ''
            runHook preBuild
            cd rattle
            ./bootstrap.sh
            runHook postBuild
          '';
          installPhase = ''
            install -D build/rattle $out/bin/rattle
            install -D build/cargo/release/antt $out/bin/antt
          '';
        });

        default = self.packages.${system}.rattle;
      };

      apps.${system} = {
        translate = {
          type = "app";
          program = lib.getExe translator;
          meta.description = "Translate and check named modules of a built Lean project";
        };
        test-translation = {
          type = "app";
          program = lib.getExe testTranslation;
          meta.description = "Check translation, native linking and input refusals";
        };
      };

      checks.${system}.translation = pkgs.runCommand "test-translation" {
        LC_ALL = "C.UTF-8";
      } ''
        ${lib.getExe testTranslation}
        touch "$out"
      '';

      # The same toolchain for working on a checkout of rattle by hand.
      devShells.${system}.default = pkgs.mkShell {
        packages = tools ++ [ lean translator self.packages.${system}.antt translation.antt-core ];
        shellHook = ''
          echo "Rust ${channel} with the musl target. Scripts start with #!/bin/bash: run them as 'bash script.sh'."
        '';
      };
    };
}
