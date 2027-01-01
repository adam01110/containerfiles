# ncro

[ncro](https://github.com/manic-systems/ncro), a proxy that sends every Nix
request to the fastest binary cache that has the path, published as
`atcr.io/adam0.dev/ncro`.

## Running it

List your caches in `config.toml`:

```toml
[[upstreams]]
url = "https://cache.nixos.org"
public_key = "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
priority = 10

[[upstreams]]
url = "https://nix-community.cachix.org"
public_key = "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
priority = 20
```

```yaml
services:
  ncro:
    image: atcr.io/adam0.dev/ncro:latest
    read_only: true
    ports:
      - "8080:8080"
    environment:
      NCRO_CONFIG: /etc/ncro/config.toml
    volumes:
      - ./config.toml:/etc/ncro/config.toml:ro
      - ncro:/var/lib/ncro
    healthcheck:
      test: ["CMD", "healthcheck"]

volumes:
  ncro:
```

Then make it the only substituter in the `nix.conf` of your machines, and add the
public keys of the caches to `trusted-public-keys`, because Nix still checks the
signatures itself:

```ini
substituters = http://ncro.example.com:8080
```

## Configuration

| Variable | Default | Description |
| --- | --- | --- |
| `NCRO_CONFIG` | unset | Path of the config file. Without one, the only cache is `https://cache.nixos.org` |
| `NCRO_LISTEN` | `:8080` | Address it listens on: `:PORT`, `IP:PORT` or `localhost:PORT` |
| `NCRO_DB_PATH` | `/var/lib/ncro/routes.db` | Path of the SQLite database, or `:memory:` |
| `NCRO_LOG_LEVEL` | `info` | Log level, or a filter like `ncro=debug,tower_http=warn` |
| `NETRC` | `.netrc` in `HOME` | Path of a netrc file with logins for the caches |
| `HEALTHCHECK_URL` | `http://127.0.0.1:8080/health` | Address the health check requests |

Everything else goes in the config file, which the
[configuration reference](https://github.com/manic-systems/ncro/blob/v2.5.0/docs/configuration.md)
describes. `NCRO_LISTEN`, `NCRO_DB_PATH` and `NCRO_LOG_LEVEL` override it, and the
image always sets `NCRO_LISTEN`, so `server.listen` in the file does nothing. If
you change the port, change `HEALTHCHECK_URL` too.

ncro exits if the config file is missing or has an error or an unknown key. To
check a file without starting the server:

```console
podman run --rm -v ./config.toml:/config.toml:ro \
    atcr.io/adam0.dev/ncro --config /config.toml --check
```

[Other settings](#other-settings) lists the variables of the libraries it uses.

## Permissions

The user you run it as has to be able to read the config file and write to
`/var/lib/ncro`. The default user, `65532`, can write to a new named volume. A
directory you mount there instead has to belong to the user. The database only
remembers which cache has which path, so you can delete it.

Anyone who can reach the port can use the caches through it, including ones that
need a login, since there's no authentication. `/status` and `/metrics` are public
too.

## Health check

`/health` returns a 503 when every cache has failed 10 times in a row, so the
container is also unhealthy while the caches are unreachable.

## Limitations

- Discovery uses multicast DNS, which doesn't reach a container on a bridge
  network. It needs `network_mode: host`.
- The mesh listens on UDP port 7946, which you have to publish as well. Put its
  `private_key` in `/var/lib/ncro`, where ncro creates it if it's missing.
- `credential_process` in an AWS config file doesn't work, because the image has
  no shell.
- SOCKS proxies don't work, because ncro is built without support for them.

## Other settings

| Variable | Default | Description |
| --- | --- | --- |
| `HTTP_PROXY`, `HTTPS_PROXY`, `ALL_PROXY` | unset | HTTP proxy for requests to the caches |
| `NO_PROXY` | unset | Hosts to reach without the proxy, separated by commas |
| `SSL_CERT_FILE` | `/etc/ssl/certs/ca-certificates.crt` | File with the CA certificates it trusts, which replaces the ones in the image |
| `SSL_CERT_DIR` | unset | Directory with CA certificates it trusts as well |
| `HOME` | home directory of the user | Directory where it looks for `.netrc` and `.aws` |
| `NO_COLOR` | unset | Any value turns off colours when `logging.format` is `text` |
| `TOKIO_WORKER_THREADS` | number of CPUs | Number of threads that handle requests |

For `s3://` caches, it also reads the variables of the AWS SDK:

| Variable | Default | Description |
| --- | --- | --- |
| `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY` | unset | Access key |
| `AWS_SESSION_TOKEN` | unset | Session token of a temporary access key |
| `AWS_PROFILE` | `default` | Profile to use from the files below, unless the URL of the cache has one |
| `AWS_CONFIG_FILE` | `.aws/config` in `HOME` | Path of the AWS config file |
| `AWS_SHARED_CREDENTIALS_FILE` | `.aws/credentials` in `HOME` | Path of the AWS credentials file |
| `AWS_ROLE_ARN`, `AWS_WEB_IDENTITY_TOKEN_FILE`, `AWS_ROLE_SESSION_NAME` | unset | Role to assume with a web identity token |
| `AWS_CONTAINER_CREDENTIALS_RELATIVE_URI`, `AWS_CONTAINER_CREDENTIALS_FULL_URI` | unset | Address of the ECS or EKS credentials |
| `AWS_CONTAINER_AUTHORIZATION_TOKEN`, `AWS_CONTAINER_AUTHORIZATION_TOKEN_FILE` | unset | Token for that address |
| `AWS_EC2_METADATA_DISABLED` | `false` | `true` doesn't ask the EC2 metadata service for credentials |
| `AWS_EC2_METADATA_SERVICE_ENDPOINT` | `http://169.254.169.254` | Address of that service |
| `AWS_EC2_METADATA_SERVICE_ENDPOINT_MODE` | `IPv4` | `IPv4` or `IPv6` |

The region comes from the URL of the cache, not from `AWS_REGION`.

## Updating

[`scripts/update.sh`](../../scripts/update.sh) sets the ncro version in the
[Containerfile](Containerfile) to the latest release. A
[daily workflow](../../README.md#updates) opens a pull request with it. The image
is tagged with the version of ncro.
