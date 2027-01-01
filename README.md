<!-- rumdl-disable MD033 MD041 -->

<div align="center">

# containerfiles

Container images for the things I run, built as static musl binaries on
[distroless](https://github.com/GoogleContainerTools/distroless).

[![Nix](https://img.shields.io/badge/Nix-flakes-8ec07c?style=flat-square&labelColor=504945&logo=nixos&logoColor=ebdbb2)](https://nixos.wiki/wiki/Flakes)
[![Podman](https://img.shields.io/badge/Podman-builds-d3869b?style=flat-square&labelColor=504945&logo=podman&logoColor=ebdbb2)](https://podman.io)
[![Distroless](https://img.shields.io/badge/distroless-static-83a598?style=flat-square&labelColor=504945)](https://github.com/GoogleContainerTools/distroless)
[![ATCR](https://img.shields.io/badge/ATCR-registry-fabd2f?style=flat-square&labelColor=504945)](https://atcr.io)

</div>

<!-- rumdl-enable MD023 MD033 MD041 -->

| Image | Program |
| --- | --- |
| [`anonymous-overflow`](images/anonymous-overflow/README.md) | [AnonymousOverflow](https://github.com/httpjamesm/AnonymousOverflow), a Stack Overflow frontend |
| [`breezewiki`](images/breezewiki/README.md) | [BreezeWiki](https://gitdab.com/cadence/breezewiki), a Fandom frontend |
| [`celler`](images/celler/README.md) | [Celler](https://github.com/celler-cache/celler), a Nix binary cache server |
| [`cilogs`](images/cilogs/README.md) | [Tangled](https://tangled.org) CI logs over SSH |
| [`glance-updater`](images/glance-updater/README.md) | [Glance](https://github.com/glanceapp/glance) config updater |
| [`ncro`](images/ncro/README.md) | [ncro](https://github.com/manic-systems/ncro), a proxy that picks the fastest Nix binary cache |
| [`qui-sync`](images/qui-sync/README.md) | [qui-sync](https://github.com/prophetse7en/qui-sync), which shares and backs up [Qui](https://github.com/autobrr/qui) automations |
| [`soundcloak`](images/soundcloak/README.md) | [soundcloak](https://git.maid.zone/stuff/soundcloak), a SoundCloud frontend |
| [`spindle`](images/spindle/README.md) | [Tangled](https://tangled.org) CI runner |

Each image has its own README with how to run it. They're published under
`atcr.io/adam0.dev`, tagged with the program's version and `latest`, and only
built for `x86_64`, where they run on any CPU. They have no shell or package
manager.

## Building

You need Podman and `readelf`, which is in the Nix development shell.

```console
./scripts/build.sh spindle
./scripts/build.sh spindle --push
```

The script refuses images that contain a dynamic binary or a shell, or that run
as root. To push, first log in with `podman login atcr.io`. `REGISTRY` changes
where it pushes, and the default is `atcr.io/adam0.dev`. To build with Docker, set
`CONTAINER_ENGINE=docker`.

To add an image, copy [`template/Containerfile`](template/Containerfile) to
`images/<name>/Containerfile` and change the build stage. The first
`ARG VERSION=` becomes the tag. Copy [`template/README.md`](template/README.md)
next to it for the usage docs, point the `io.atcr.readme` label at it so ATCR
shows it, and link it in the table above.

Every image README has the headings of the template in the same order, and
`nix flake check` fails if one doesn't. Sections that only one image needs go
between Permissions and Updating.

Images can share the static [`healthcheck`](healthcheck/main.rs) program, which
requests `HEALTHCHECK_URL` and fails unless it gets a 2xx response. The URL has
to be plain `http://`, and redirects count as failures. The template shows how to
copy it in. Podman leaves `HEALTHCHECK` out of OCI images, so
Compose has to call it:

```yaml
healthcheck:
  test: ["CMD", "healthcheck"]
```

For a program that only reads a TOML config file, images can share the static
[`env-config`](env-config/main.rs) launcher. It turns environment variables into
that file, using a `variables.txt` that lists the key and type of each one.
`celler` and `ncro` show how to use it.

## Updates

Every day between 04:00 and 05:00 Amsterdam time, the
[`update-images`](.tangled/workflows/update-images.yml) workflow runs
[`scripts/update.sh`](scripts/update.sh) and opens a pull request if anything changed. The
script pins the base images to their current digests and the programs to their
latest versions. The description lists what changed. A pull request that is still
open gets a new round instead.

The script reads what to update from each `Containerfile`:

- `VERSION` and `REVISION` follow the repository in the
  `org.opencontainers.image.source` label. If the build clones
  `--branch "v$VERSION"`, with or without the `v`, they're set to the latest
  stable release. Otherwise they're set to the date and hash of the last commit.
- Any other program needs `ARG <NAME>_VERSION=` and `ARG <NAME>_SHA256=`, and an
  `ADD --checksum=sha256:$<NAME>_SHA256` that downloads it. A
  `# releases: <repository>` comment directly above the version says where to
  look for releases. The checksum is computed from the download.

Merging the pull request starts
[`publish-images`](.tangled/workflows/publish-images.yml), which builds every
image and pushes them. Any other push to `main` that changes a Containerfile, a
file it copies in or the health check does the same.

Every Friday at 08:00 Amsterdam time,
[`update-pins`](.tangled/workflows/update-pins.yml) opens a pull request with new
tack pins.

The workflows need a spindle with the `microvm` engine, with
`SPINDLE_MICROVM_PIPELINES_WORKFLOW_TIMEOUT` raised from the default 5 minutes,
and a repository secret called `APP_PASSWORD` with an app password for
`adam0.dev`.

## Development

`nix fmt` runs all the formatters and linters, and `nix flake check` runs the
same checks in CI. Neither builds the images.

The checks include two for the structure of the Rust programs.
[`deslop-please`](https://github.com/deterministic-machines/deslop-please) looks for
leaky or shallow modules, and [`cargo-crap`](https://github.com/minikin/cargo-crap)
runs the unit tests and fails on complex functions that they don't cover. In the
dev shell, `cargo crap` without options does the same.
