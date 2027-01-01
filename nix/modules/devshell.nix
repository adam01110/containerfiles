{inputs, ...}: {
  perSystem = {
    # keep-sorted start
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
  in {
    # Rootless podman needs the host's newuidmap, so it is not provided here.
    devShells.default = mkShell {
      # Editors' rust-analyzer needs the source of the standard library.
      RUST_SRC_PATH = rustPlatform.rustLibSrc;

      packages = with pkgs; [
        # keep-sorted start
        (callPackage ../cargo-crap.nix {inherit inputs;})
        binutils
        cargo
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
