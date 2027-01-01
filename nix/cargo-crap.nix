# Not in nixpkgs.
{
  # keep-sorted start
  inputs,
  lib,
  rustPlatform,
  # keep-sorted end
}: let
  inherit (lib) importTOML;
  inherit (importTOML "${inputs.cargo-crap}/Cargo.toml") package;
in
  rustPlatform.buildRustPackage {
    pname = package.name;
    inherit (package) version;

    src = inputs.cargo-crap;

    cargoLock.lockFile = "${inputs.cargo-crap}/Cargo.lock";
    cargoBuildFlags = ["--package" package.name];
    doCheck = false;

    meta = {
      inherit (package) description;
      homepage = "https://github.com/minikin/cargo-crap";
      license = lib.licenses.mit;
      mainProgram = package.name;
    };
  }
