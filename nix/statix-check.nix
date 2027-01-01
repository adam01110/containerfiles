{
  # keep-sorted start
  statix,
  writeShellApplication,
  # keep-sorted end
}:
writeShellApplication {
  name = "statix-check";

  runtimeInputs = [statix];

  text = ''
    status=0

    for file; do
      statix check "$file" || status=1
    done

    exit "$status"
  '';
}
