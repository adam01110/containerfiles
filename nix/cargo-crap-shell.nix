# Without coverage, cargo-crap scores every function as untested. This replaces it in the
# dev shell, so a plain `cargo crap` gives the same scores as `nix flake check`.
{
  # keep-sorted start
  callPackage,
  edition,
  findutils,
  inputs,
  lib,
  writeShellApplication,
  # keep-sorted end
}: let
  inherit (lib) getExe;
in
  writeShellApplication {
    name = "cargo-crap";

    runtimeInputs = [findutils];

    text = ''
      # Cargo passes the name of the subcommand.
      args=("$@")
      [[ ''${1:-} != crap ]] || args=("''${@:2}")

      # With options, run the original, which needs --lcov for coverage.
      if ((''${#args[@]})); then
        exec ${getExe (callPackage ./cargo-crap.nix {inherit inputs;})} "''${args[@]}"
      fi

      until [[ -f flake.nix ]]; do
        [[ $PWD != / ]] || {
          echo "cargo-crap: not in the repository" >&2
          exit 1
        }
        cd ..
      done

      mapfile -t files < <(find env-config healthcheck images -name main.rs | sort)
      exec ${getExe (callPackage ./cargo-crap-check.nix {inherit edition inputs;})} "''${files[@]}"
    '';
  }
