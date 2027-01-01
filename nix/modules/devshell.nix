{inputs, ...}: {
  perSystem = {
    # keep-sorted start
    config,
    pkgs,
    system,
    # keep-sorted end
    ...
  }: let
    inherit
      (pkgs)
      # keep-sorted start
      callPackage
      mkShell
      rustPlatform
      # keep-sorted end
      ;

    cargoCrap = callPackage ../cargo-crap-shell.nix {
      inherit (config.treefmt.programs.rustfmt) edition;
      inherit inputs;
    };
  in {
    # Rootless podman needs the host's newuidmap, so it is not provided here.
    devShells.default = mkShell {
      # Editors' rust-analyzer needs the source of the standard library.
      RUST_SRC_PATH = rustPlatform.rustLibSrc;

      packages = with pkgs; [
        # keep-sorted start
        binutils
        cargo
        cargoCrap
        clippy
        hadolint
        inputs.deslop-please.packages.${system}.default
        rustc
        rustfmt
        shellcheck
        # keep-sorted end
      ];
    };
  };
}
