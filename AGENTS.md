# Agent instructions

Static, distroless container images, one per directory in `images/`. The
[README](README.md) explains building, updates and publishing.

## Adding an image

1. Copy [`template/Containerfile`](template/Containerfile) and
   [`template/README.md`](template/README.md) to `images/<name>/`, and replace
   the example values.
2. Add the image to the table in the root README.
3. If the Containerfile copies in local files, add them to `paths` in
   [`publish-images.yml`](.tangled/workflows/publish-images.yml). Otherwise
   changes to them don't publish the image.

If you change a template, update the existing images to match.

## Containerfiles

- The final stage is `gcr.io/distroless/static-debian13:nonroot`. Every binary
  has to be static, and there can't be a shell or a root user.
  `scripts/build.sh` checks this.
- Optimise for speed. Rust gets `opt-level=3`, fat LTO and one codegen unit. C
  gets `-O3 -flto=auto -flto-partition=none`, and `AR=gcc-ar` if it makes
  archives. Go has no such flags.
- The images have to run on every x86-64 CPU, so don't set `-march`,
  `target-cpu` or `GOAMD64`.
- Keep all the labels from the template. `io.atcr.readme` points at the README
  of the image, and `scripts/update.sh` reads `org.opencontainers.image.source`.
- `scripts/update.sh` finds versions by pattern, so keep the forms the template
  uses and the ones in the [Updates](README.md#updates) section of the README.
- If the program has an HTTP server, use the shared `healthcheck` and set
  `HEALTHCHECK_URL`.
- If the program needs a TOML config file, use the shared `env-config` with a
  `variables.txt`, so Compose can set everything. Compare the table with the config
  in the source when the version changes.

## Image READMEs

- Keep the headings of the template in the same order: Running it,
  Configuration, Permissions, Updating. Sections that only one image needs go
  between Permissions and Updating. `.config/rumdl.toml` enforces this, so
  don't change it to make a README pass.
- Remove the template's comments.
- List every environment variable the programs read, with its default and a
  description. Take them from the source at the pinned revision, because
  upstream docs can leave some out. Where the image sets a different default,
  list that one.
- Leave out variables users shouldn't set, such as ones for features the image
  doesn't support, ones only for the upstream developer, and deprecated ones.
- Nothing checks the variables, so compare them with the source again when a
  version or an `ENV` changes.
- Describe limits of the image, such as features that need a missing library.

## Checks

Run these after every change:

```console
nix fmt
nix flake check
```

They need the `pipe-operators` experimental feature. `nix flake check` skips new
files until they're tracked, so run `jj st` first. Neither builds the images, so
if you change a Containerfile or a file it copies in, also run
`./scripts/build.sh <name>`. Only use `--push` when asked to publish.
