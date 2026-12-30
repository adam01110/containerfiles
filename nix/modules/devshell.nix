{
  perSystem = {pkgs, ...}: let
    inherit (pkgs) mkShell;
  in {
    # Rootless podman needs the host's newuidmap, so it is not provided here.
    devShells.default = mkShell {
      packages = with pkgs; [
        # keep-sorted start
        binutils
        hadolint
        shellcheck
        # keep-sorted end
      ];
    };
  };
}
