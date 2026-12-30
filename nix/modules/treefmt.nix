{inputs, ...}: {
  imports = [inputs.treefmt-nix.flakeModule];

  perSystem = {
    # keep-sorted start
    lib,
    pkgs,
    # keep-sorted end
    ...
  }: let
    inherit (lib) getExe;

    containerfiles = ["Containerfile" "*/Containerfile"];
  in {
    treefmt = {
      projectRootFile = "flake.nix";
      settings.global.excludes = [".tack/*"];

      programs = {
        # Nix.
        # keep-sorted start
        alejandra.enable = true;
        deadnix.enable = true;
        nixf-diagnose.enable = true;
        statix.enable = true;
        # keep-sorted end

        # Containerfiles.
        dockerfmt = {
          enable = true;
          includes = containerfiles;
        };

        # Shell.
        # keep-sorted start block=yes
        shellcheck = {
          enable = true;
          severity = "style";
        };
        shfmt = {
          enable = true;
          indent_size = 2;
        };
        # keep-sorted end

        # Everything else.
        # keep-sorted start
        gofmt.enable = true;
        keep-sorted.enable = true;
        rumdl-check.enable = true;
        rumdl-format.enable = true;
        rustfmt.enable = true;
        taplo.enable = true;
        # keep-sorted end

        # Yamlfmt decides the layout, so yamllint only checks the rest.
        # keep-sorted start block=yes
        yamlfmt = {
          enable = true;
          settings.formatter.include_document_start = true;
        };
        yamllint = {
          enable = true;
          settings = {
            extends = "default";
            rules.line-length = "disable";
          };
        };
        # keep-sorted end
      };

      # Containerfile linters without a treefmt-nix module.
      settings.formatter = {
        # keep-sorted start block=yes newline_separated=yes
        droast = {
          command = getExe pkgs.droast;
          options = ["--config" "droast.toml"];
          includes = containerfiles;
        };

        hadolint = {
          command = getExe pkgs.hadolint;
          options = ["--config" ".hadolint.yaml"];
          includes = containerfiles;
        };
        # keep-sorted end
      };
    };
  };
}
