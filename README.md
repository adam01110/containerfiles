<!-- rumdl-disable MD023 MD033 MD041 -->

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
| [`anonymous-overflow`](images/anonymous-overflow/README.md) | [AnonymousOverflow](https://git.canine.tools/canine.tools/anonymous_overflow), a Stack Overflow frontend |
| [`breezewiki`](images/breezewiki/README.md) | [BreezeWiki](https://gitdab.com/cadence/breezewiki), a Fandom frontend |
| [`glance-updater`](images/glance-updater/README.md) | [Glance](https://github.com/glanceapp/glance) config updater |
| [`spindle`](images/spindle/README.md) | [Tangled](https://tangled.org) CI runner |

Each image has its own README with how to run it. They're published under
`atcr.io/adam0.dev`, tagged with the program's version and `latest`, and only
built for `x86_64`. They have no shell or package manager.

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
`ARG VERSION=` becomes the tag. Put the usage docs in a `README.md` next to it,
point the `io.atcr.readme` label at it so ATCR shows it, and link it in the table
above.

Images can share the static [`healthcheck`](healthcheck/main.go) program, which
requests `HEALTHCHECK_URL` and fails unless it gets a 2xx response. The template
shows how to copy it in. Podman leaves `HEALTHCHECK` out of OCI images, so
Compose has to call it:

```yaml
healthcheck:
  test: ["CMD", "healthcheck"]
```

## Updates

Every day between 04:00 and 05:00 Amsterdam time, the
[`update-images`](.tangled/workflows/update-images.yml) workflow runs
[`scripts/update.sh`](scripts/update.sh) and opens a pull request if anything changed. The
script pins the base images to their current digests and runs each image's own
`update.sh`, if it has one, to update the program. The description lists what
changed. A pull request that is still open gets a new round instead.

Merging it starts [`publish-images`](.tangled/workflows/publish-images.yml),
which builds every image and pushes them. Any other push to `main` that changes
a Containerfile, a file it copies in or the health check does the same.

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
