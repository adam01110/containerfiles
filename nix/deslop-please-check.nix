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
    mkdir "$out/src"
    cp --parents "$@" "$out/src"
    cd "$out/src"
    printf '[workspace]\nresolver = "3"\nmembers = [\n' >Cargo.toml

    for file; do
      dir=$(dirname "$file")
      printf '"%s",\n' "$dir" >>Cargo.toml
      printf '[package]\nname = "%s"\nedition = "%s"\n[[bin]]\nname = "%s"\npath = "%s"\n' \
        "''${dir//\//-}" ${edition} \
        "''${dir//\//-}" "$(basename "$file")" >"$dir/Cargo.toml"
    done

    echo ']' >>Cargo.toml
    deslop-please --lang rust
  '';
}
