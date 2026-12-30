# Spindle

[Spindle](https://tangled.org/tangled.org/core), the
[Tangled](https://tangled.org) CI runner, published as
`atcr.io/adam0.dev/spindle`.

## Running it

Spindle needs a signing key, which you have to generate yourself:

```console
openssl ecparam -name prime256v1 -genkey -noout -out spindle-key.pem
```

```yaml
services:
  spindle:
    image: atcr.io/adam0.dev/spindle:latest
    user: "1000:1000"
    ports:
      - "6555:6555"
    environment:
      SPINDLE_SERVER_HOSTNAME: spindle.example.com
      SPINDLE_SERVER_OWNER: did:plc:your-did
      SPINDLE_CONTACT_EMAIL: you@example.com
    volumes:
      - ./data:/app
      - ./logs:/var/log/spindle
      - /var/run/docker.sock:/var/run/docker.sock
    healthcheck:
      test: ["CMD", "healthcheck"]
```

Put the key in `./data`, where the image looks for it by default. With Podman,
use `/run/podman/podman.sock:/var/run/docker.sock` for the socket.

## Configuration

| Variable | Default | Description |
| --- | --- | --- |
| `SPINDLE_SERVER_HOSTNAME` | required | Hostname of the spindle |
| `SPINDLE_SERVER_OWNER` | required | DID of the owner |
| `SPINDLE_CONTACT_EMAIL` | required | Contact email address the spindle shows |
| `SPINDLE_SERVER_KEY_PATH` | `/app/spindle-key.pem` | Path of the signing key |
| `SPINDLE_NIXERY_PIPELINES_NIXERY` | `nixery.dev` | Nixery instance the `nixery` engine uses |
| `SPINDLE_MICROVM_PIPELINES_IMAGE_DIR` | `/images` | Directory with the `microvm` images |
| `SPINDLE_MICROVM_PIPELINES_OVERLAY_DIR` | `/app/overlays` | Directory for the temporary disks of the VMs |
| `HEALTHCHECK_URL` | `http://127.0.0.1:6555/_health` | Address the health check requests |

## Permissions

The user you run the container as has to be able to write to both directories
and use the socket. Access to that socket is effectively root on the host, so
only run CI for people you trust.

## Engines

The image has `spindle` and `git` in it, which is enough for the `nixery`
engine, since the jobs run in containers that Docker or Podman starts. Spindle
uses `nixery.tangled.sh` by default, but its nixpkgs is outdated, so the image
sets `SPINDLE_NIXERY_PIPELINES_NIXERY` to `nixery.dev` instead.

The `microvm` engine doesn't work with the image alone. It needs QEMU,
`mkfs.ext4`, `slirp4netns`, `ip`, `mount`, `unshare` and `/bin/sh` from the
host. On NixOS, install those tools and add this to the service:

```yaml
    security_opt:
      - "seccomp=unconfined"
    environment:
      PATH: /usr/bin:/run/current-system/sw/bin
      SPINDLE_MICROVM_PIPELINES_DEFAULT_IMAGE: nixos
    volumes:
      - ./images:/images:ro
      - /bin/sh:/bin/sh:ro
      - /nix/store:/nix/store:ro
      - /run/current-system/sw:/run/current-system/sw:ro
    devices:
      - /dev/kvm
      - /dev/net/tun
      - /dev/vhost-vsock
      - /dev/vsock
```

The default seccomp profile blocks vsock, which spindle uses to talk to the VM,
but no extra capabilities are needed. Create `./data/overlays` yourself, and
link `./images/nixos` to the `spindle-nixos-image` package of the Tangled flake,
from the same version as the container.

## Updating

[`scripts/update.sh`](../../scripts/update.sh) sets the Spindle and git
versions in the [Containerfile](Containerfile) to the latest releases. A
[daily workflow](../../README.md#updates) opens a pull request with them. The
image is tagged with the version of Spindle. If you use the `microvm` engine,
update its image to the same version too.
