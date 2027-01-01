{
  # keep-sorted start
  cargo,
  deslop-please,
  edition,
  rustc,
  writeShellApplication,
  # keep-sorted end
}:
writeShellApplication {
  name = "deslop-please-check";

  runtimeInputs = [
    # keep-sorted start
    cargo
    deslop-please
    rustc
    # keep-sorted end
  ];

  runtimeEnv.CARGO_TERM_COLOR = "always";

  text = ''
    out=$(mktemp -d)
    trap 'rm -rf "$out"' EXIT

    export CARGO_HOME=$out/cargo
    # Only the files that changed are in the arguments, and modules are next to main.rs.
    mapfile -t dirs < <(dirname "$@" | sort --unique)

    mkdir "$out/src"
    cp --parents --recursive "''${dirs[@]}" "$out/src"
    cd "$out/src"
    printf '[workspace]\nresolver = "3"\nmembers = [\n' >Cargo.toml

    for dir in "''${dirs[@]}"; do
      printf '"%s",\n' "$dir" >>Cargo.toml
      printf '[package]\nname = "%s"\nedition = "%s"\n[[bin]]\nname = "%s"\npath = "main.rs"\n' \
        "''${dir//\//-}" ${edition} \
        "''${dir//\//-}" >"$dir/Cargo.toml"
    done

    echo ']' >>Cargo.toml
    deslop-please --lang rust
  '';
}
