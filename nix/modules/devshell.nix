{
  perSystem = {pkgs, ...}: let
    inherit
      (pkgs)
      # keep-sorted start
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
        binutils
        cargo
        clippy
        hadolint
        rustc
        rustfmt
        shellcheck
        # keep-sorted end
      ];
    };
  };
}
