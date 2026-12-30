# containerfiles

Container images for things I run. Every image is static musl binaries on
Google's `distroless/static`: no shell, no libc, no package manager, and a
non-root user (uid 65532). Alpine is used only to compile.

| Image | Published as |
| --- | --- |
| [spindle](images/spindle/Containerfile) | `atcr.io/adam0.dev/spindle` |

## Build and publish

```sh
./build.sh spindle          # build and check
podman login atcr.io -u adam0.dev   # atproto app password
./build.sh spindle --push   # also push :<version> and :latest
```

Needs `podman` and `readelf`. The build fails if an image contains a
dynamically linked binary or a shell, or runs as root. Set `REGISTRY` to push
somewhere other than `atcr.io/adam0.dev`.

## Add an image

Copy `template/Containerfile` to `images/<name>/Containerfile`. The final stage
must be `FROM gcr.io/distroless/static-debian13:nonroot`, which provides CA
certificates, time zones, `/tmp` and the non-root user.

`ARG VERSION` sets the image tag.

## spindle

State goes in `/app`: `spindle.db`, `repos/` and `hydrant/`. Logs go in
`/var/log/spindle`. Mount both, writable by the uid the container runs as. It
refuses to start without a signing key at `SPINDLE_SERVER_KEY_PATH`.

The image ships `spindle` and `git` only. The microVM engine runs QEMU,
slirp4netns and other tools from `PATH`, so mount those from the host. Health
checks also need a host tool, such as a mounted `curl`.

To update, change `VERSION` and set `REVISION` to the commit that tag points to.
