{
  # keep-sorted start
  clippy,
  edition,
  rustc,
  writeShellApplication,
  # keep-sorted end
}:
writeShellApplication {
  name = "clippy-check";

  runtimeInputs = [
    # keep-sorted start
    clippy
    rustc
    # keep-sorted end
  ];

  text = ''
    out=$(mktemp -d)
    trap 'rm -rf "$out"' EXIT

    status=0

    # Only the files that changed are in the arguments, and modules are next to main.rs.
    mapfile -t dirs < <(dirname "$@" | sort --unique)

    for dir in "''${dirs[@]}"; do
      clippy-driver --color always --edition ${edition} \
        --crate-name main --crate-type bin --emit metadata --out-dir "$out" \
        @.config/clippy-lints.txt "$dir/main.rs" || status=1
    done

    exit "$status"
  '';
}
