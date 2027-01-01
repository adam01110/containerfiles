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

    for file; do
      clippy-driver --color always --edition ${edition} \
        --crate-name main --crate-type bin --emit metadata --out-dir "$out" \
        @.config/clippy-lints.txt "$file" || status=1
    done

    exit "$status"
  '';
}
