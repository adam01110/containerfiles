# raco fmt and raco review, which nixpkgs doesn't package. They use libraries that
# racket-minimal doesn't have.
{
  # keep-sorted start
  inputs,
  makeWrapper,
  racket,
  runCommand,
  # keep-sorted end
}:
runCommand "racket-tools" {
  nativeBuildInputs = [makeWrapper];
  meta.mainProgram = "raco";
} ''
  export PLTADDONDIR=$out/share/racket
  cp -r --no-preserve=mode ${inputs.racket-fmt} fmt
  cp -r --no-preserve=mode ${inputs.racket-pretty-expressive}/pretty-expressive-lib .
  cp -r --no-preserve=mode ${inputs.racket-pretty-expressive}/pretty-expressive .
  cp -r --no-preserve=mode ${inputs.racket-review} review
  ${racket}/bin/raco pkg install --batch --deps fail --no-docs --scope user --copy \
    ./pretty-expressive-lib ./pretty-expressive ./fmt ./review
  makeWrapper ${racket}/bin/raco $out/bin/raco --set PLTADDONDIR "$PLTADDONDIR"
''
