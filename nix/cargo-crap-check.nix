{
  # keep-sorted start
  callPackage,
  edition,
  inputs,
  rustc,
  stdenv,
  writeShellApplication,
  # keep-sorted end
}:
writeShellApplication {
  name = "cargo-crap-check";

  runtimeInputs = [
    # keep-sorted start
    (callPackage ./cargo-crap.nix {inherit inputs;})
    rustc
    rustc.llvmPackages.llvm
    stdenv.cc
    # keep-sorted end
  ];

  runtimeEnv.FORCE_COLOR = 1;

  text = ''
    out=$(mktemp -d)
    trap 'rm -rf "$out"' EXIT

    mkdir "$out/src"
    cp --parents "$@" "$out/src"
    cd "$out/src"
    objects=()

    for file; do
      test=$out/test-''${#objects[@]}
      rustc --edition ${edition} --test \
        -C instrument-coverage -o "$test" "$file"
      LLVM_PROFILE_FILE=$test.profraw "$test" --quiet >"$out/log" || {
        cat "$out/log"
        exit 1
      }
      objects+=(--object "$test")
    done

    llvm-profdata merge --sparse -o "$out/profdata" "$out"/*.profraw
    llvm-cov export --format lcov --instr-profile "$out/profdata" \
      "''${objects[@]}" >"$out/lcov.info"

    cargo-crap --lcov "$out/lcov.info" --fail-above
  '';
}
