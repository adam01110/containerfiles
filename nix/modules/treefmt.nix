{inputs, ...}: {
  imports = [inputs.treefmt-nix.flakeModule];

  perSystem = {
    # keep-sorted start
    config,
    lib,
    pkgs,
    # keep-sorted end
    ...
  }: let
    inherit (lib) getExe;

    inherit
      (pkgs)
      # keep-sorted start
      callPackage
      writeShellApplication
      writeTextDir
      # keep-sorted end
      ;

    containerfiles = ["Containerfile" "*/Containerfile"];

    racketTools = callPackage ../racket-tools.nix {inherit inputs;};

    # Statix can't fix every lint, and its treefmt-nix module only fixes.
    statixCheck = writeShellApplication {
      name = "statix-check";
      runtimeInputs = [pkgs.statix];
      text = ''
        status=0
        for file; do
          statix check "$file" || status=1
        done
        exit "$status"
      '';
    };

    # The images compile single files with rustc, so there is no Cargo.toml for the
    # lints. They are in .config/clippy-lints.txt, which can't have comments.
    clippyCheck = writeShellApplication {
      name = "clippy-check";
      runtimeInputs = with pkgs; [
        # keep-sorted start
        clippy
        rustc
        # keep-sorted end
      ];
      text = ''
        out=$(mktemp -d)
        trap 'rm -rf "$out"' EXIT
        status=0
        for file; do
          clippy-driver --edition ${config.treefmt.programs.rustfmt.edition} \
            --crate-name main --crate-type bin --emit metadata --out-dir "$out" \
            @.config/clippy-lints.txt "$file" || status=1
        done
        exit "$status"
      '';
    };

    # The build of the BreezeWiki image generates this header.
    symbolsHeader = writeTextDir "symbols.h" "SYMBOL(SSL_new)\n";
  in {
    treefmt = {
      projectRootFile = "flake.nix";

      programs = {
        # Nix.
        # keep-sorted start block=yes
        alejandra.enable = true;
        deadnix.enable = true;
        nixf-diagnose = {
          enable = true;
          variableLookup = true;
        };
        statix.enable = true;
        # keep-sorted end

        # C.
        # keep-sorted start block=yes
        # Settings are in images/.clang-format.
        clang-format.enable = true;
        # Settings are in images/.clang-tidy.
        clang-tidy.enable = true;
        # keep-sorted end

        # Containerfiles.
        dockerfmt = {
          enable = true;
          includes = containerfiles;
        };

        # Markdown.
        # keep-sorted start
        rumdl-check.enable = true;
        rumdl-format.enable = true;
        # keep-sorted end

        # Rust.
        rustfmt.enable = true;

        # Shell.
        # keep-sorted start block=yes
        # The optional checks are in scripts/.shellcheckrc.
        shellcheck = {
          enable = true;
          severity = "style";
        };
        shfmt = {
          enable = true;
          indent_size = 2;
          simplify = true;
        };
        # keep-sorted end

        # TOML.
        tombi.enable = true;

        # YAML.
        # keep-sorted start block=yes
        # Settings are in .yamlfmt.
        yamlfmt.enable = true;
        # Settings are in .yamllint.yaml.
        yamllint.enable = true;
        # keep-sorted end

        # Any language.
        keep-sorted.enable = true;
      };

      settings = {
        # Tools without a treefmt-nix module, and options that the modules don't have.
        formatter = {
          # keep-sorted start block=yes newline_separated=yes
          clang-tidy.options = ["--extra-arg=-I${symbolsHeader}"];

          clippy = {
            command = getExe clippyCheck;
            includes = ["*.rs"];
          };

          droast = {
            command = getExe pkgs.droast;
            includes = containerfiles;
          };

          hadolint = {
            command = getExe pkgs.hadolint;
            includes = containerfiles;
          };

          raco-fmt = {
            command = getExe racketTools;
            options = ["fmt" "-i"];
            includes = ["*.rkt"];
          };

          raco-review = {
            command = getExe racketTools;
            options = ["review"];
            includes = ["*.rkt"];
          };

          statix-check = {
            command = getExe statixCheck;
            includes = ["*.nix"];
          };

          tombi-lint = {
            command = getExe pkgs.tombi;
            options = ["lint" "--offline" "--error-on-warnings"];
            includes = ["*.toml"];
          };

          yamllint.options = ["--strict"];
          # keep-sorted end
        };

        global.excludes = [
          # keep-sorted start
          ".tack/*"
          # keep-sorted end
        ];
      };
    };
  };
}
