# Cilogs

[Cilogs](https://tangled.org/tangled.org/core), the SSH server that shows
[Tangled](https://tangled.org) CI logs in a terminal, published as
`atcr.io/adam0.dev/cilogs`.

## Running it

```yaml
services:
  cilogs:
    image: atcr.io/adam0.dev/cilogs:latest
    user: "1000:1000"
    read_only: true
    ports:
      - "3333:3333"
    volumes:
      - ./data:/app
```

Then set `SPINDLE_SERVER_LOGS_ADDR` on the [spindle](../spindle/README.md) to the
public address of this server, such as `spindle.example.com:3333`. Pushes that
start a pipeline then print the command that follows it:

```console
ssh -t -p 3333 spindle.example.com <repository DID> <commit hash>
```

## Configuration

| Variable | Default | Description |
| --- | --- | --- |
| `CILOGS_LISTEN_ADDR` | `0.0.0.0:3333` | SSH listen address |
| `CILOGS_HOST_KEY_PATH` | `/app/ssh_host_ed25519_key` | Path of the SSH host key, which is created if it's missing |
| `CILOGS_PLC_URL` | `https://plc.directory` | PLC directory for DID resolution |
| `CILOGS_DEV` | `false` | Development mode: `true` allows plain HTTP and private-network addresses for knots and spindles |
| `IDRESOLVER_DEV` | unset | `1` allows private-network addresses for the PLC directory and `did:web` documents |

## Permissions

The user you run the container as has to be able to write to `./data`, where the
host key is. Keep that directory, because SSH clients warn about a changed host
key if it's lost.

Anyone who can reach the port can connect, since there's no authentication.

## Limitations

Cilogs finds the spindle through the repository's knot, so it doesn't have to run
next to it. It refuses private addresses, so the hostnames of both have to
resolve to public ones inside the container.

There's no health check, because the server only speaks SSH.

## Moving from the NixOS module

To keep the same host key, stop the `cilogs` service and copy
`/var/lib/cilogs/ssh_host_ed25519_key` to `./data` before you start the
container. The user you run it as has to own the copy.

## Updating

[`scripts/update.sh`](../../scripts/update.sh) sets the Tangled version in the
[Containerfile](Containerfile) to the latest release. A
[daily workflow](../../README.md#updates) opens a pull request with it. The image
is tagged with the version of Tangled, the same as the spindle image.
