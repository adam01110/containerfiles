# Celler

[Celler](https://github.com/celler-cache/celler), a Nix binary cache server
forked from [Attic](https://github.com/zhaofengli/attic), published as
`atcr.io/adam0.dev/celler`.

## Running it

Celler checks access tokens with a public key. Generate the key pair, and keep
the private key away from the server, because it's only for making tokens:

```console
mkdir -p config data
openssl genrsa -out private-key.pem 4096
openssl rsa -in private-key.pem -pubout -out config/public-key.pem
```

Put the settings in `config/server.toml`. This one uses SQLite and keeps the
cached files in a local directory:

```toml
# The health check uses the second one.
allowed-hosts = ["cache.example.com", "127.0.0.1:8080"]
api-endpoint = "https://cache.example.com/"

[database]
url = "sqlite:///data/server.db?mode=rwc"

[storage]
type = "local"
path = "/data/storage"

[jwt]
rs256-public-key-file = "/config/public-key.pem"
```

```yaml
services:
  celler:
    image: atcr.io/adam0.dev/celler:latest
    user: "1000:1000"
    init: true
    read_only: true
    ports:
      - "8080:8080"
    volumes:
      - ./config:/config:ro
      - ./data:/data
    healthcheck:
      test: ["CMD", "healthcheck"]
```

Celler doesn't handle the stop signal itself. Without `init`, stopping the
container takes 10 seconds.

Make a token with the `celler` client in the image, which reads the private key
from standard input here:

```console
podman run --rm -i --entrypoint celler atcr.io/adam0.dev/celler:latest \
  admin make-token --signing-key /dev/stdin --sub admin --validity "1 year" \
  --pull "*" --push "*" --delete "*" --create-cache "*" --configure-cache "*" \
  --configure-cache-retention "*" --destroy-cache "*" < private-key.pem
```

On a machine with Nix, install the client, log in with that token and create a
cache:

```console
celler login example https://cache.example.com/ <token>
celler cache create main
celler push main ./result
```

## Configuration

Most settings are in `/config/server.toml`, and Celler exits if it's missing or
invalid. The
[reference](https://celler.x86.lol/reference/server-config.html) lists them all.
`allowed-hosts` and `api-endpoint` are optional, but without them Celler trusts
the `Host` header of every request. If you set `allowed-hosts`, include the host
and port of `HEALTHCHECK_URL`. If you change `listen`, change `HEALTHCHECK_URL`
too.

Check the file without starting the server:

```console
podman run --rm -v ./config:/config:ro atcr.io/adam0.dev/celler:latest --mode check-config
```

| Variable | Default | Description |
| --- | --- | --- |
| `RUST_LOG` | `error` | What to log, such as `info` or `celler_server=debug` |
| `AWS_ACCESS_KEY_ID` | unset | Access key for S3 storage, if it isn't in the config file |
| `AWS_SECRET_ACCESS_KEY` | unset | Secret key for S3 storage, if it isn't in the config file |
| `AWS_ALLOW_HTTP` | `false` | Allow an S3 `endpoint` that starts with `http://` |
| `SSL_CERT_FILE` | `/etc/ssl/certs/ca-certificates.crt` | Certificates it trusts for S3 |
| `HEALTHCHECK_URL` | `http://127.0.0.1:8080/` | Address the health check requests |

The rest are under [Other settings](#other-settings). Celler exits if one of the
old `ATTIC_SERVER_` or `CELLER_SERVER_` variables with keys or configuration is
set. The
[migration guide](https://celler.x86.lol/admin-guide/attic-migration.html)
explains what replaces them.

## Permissions

It runs as any user, who has to be able to read `/config` and write to `/data`.
Create both directories yourself, with that user as the owner. With PostgreSQL
and S3 it doesn't need `/data`.

## Modes

By default one container does everything. Arguments after the image name, or
`command` in Compose, go to `cellerd`, so `--mode` can split it up:

| Mode | Description |
| --- | --- |
| `monolithic` | Migrate the database, then run the server and the garbage collector. This is the default |
| `api-server` | Only run the server. It doesn't migrate the database |
| `garbage-collector` | Only run the garbage collector, every 12 hours unless the config file changes it |
| `garbage-collector-once` | Collect garbage once and exit |
| `db-migrations` | Migrate the database and exit |
| `check-config` | Check the config file and exit |

Several servers need PostgreSQL and S3. Nothing is deleted by age until you set
a retention period, either for a cache with the client or for all of them with
`default-retention-period`.

## Limitations

- Only use the `celler` in the image for `admin make-token`. Commands such as
  `push` and `use` need the Nix store and configuration of your machine.
- The Attic client can't push to Celler. Use the client from the same version as
  the server.

## Other settings

The libraries Celler uses read these. Durations look like `30s`.

### Server

| Variable | Default | Description |
| --- | --- | --- |
| `TOKIO_WORKER_THREADS` | number of CPUs | Threads that handle requests |
| `NO_COLOR` | unset | Set it to anything to turn off colors in the logs |
| `RUST_BACKTRACE` | `0` | `1` adds a backtrace to crashes |

### PostgreSQL

These fill in what the database URL in the config file leaves out.

| Variable | Default | Description |
| --- | --- | --- |
| `PGHOST` | `localhost` | Host, or directory of the socket. Uses a socket in a standard directory if there is one |
| `PGHOSTADDR` | unset | IP address, used instead of `PGHOST` |
| `PGPORT` | `5432` | Port |
| `PGUSER` | user name in the container, or `unknown` | User |
| `PGPASSWORD` | unset | Password |
| `PGPASSFILE` | `~/.pgpass` | Password file |
| `PGDATABASE` | name of the database user | Database |
| `PGSSLMODE` | `prefer` | `disable`, `allow`, `prefer`, `require`, `verify-ca` or `verify-full` |
| `PGSSLROOTCERT` | unset | CA certificate to trust, as a path or the PEM itself. It adds to the built-in ones and `SSL_CERT_FILE` has no effect here |
| `PGSSLCERT`, `PGSSLKEY` | unset | Client certificate and its key, as paths or the PEM itself |
| `PGAPPNAME` | unset | Application name PostgreSQL shows for the connections |
| `PGOPTIONS` | unset | Command-line options for the PostgreSQL session |

### S3 credentials

Celler uses the first of these that is complete: the keys in the config file or
environment, a web identity, a container role, and then the instance metadata.

| Variable | Default | Description |
| --- | --- | --- |
| `AWS_SESSION_TOKEN` | unset | Session token that belongs to temporary keys |
| `AWS_WEB_IDENTITY_TOKEN_FILE` | unset | Web identity token file. Needs `AWS_ROLE_ARN` |
| `AWS_ROLE_ARN` | unset | Role to assume with the web identity token |
| `AWS_ROLE_SESSION_NAME` | `WebIdentitySession` | Session name for that role |
| `AWS_ENDPOINT_URL_STS` | `https://sts.<region>.amazonaws.com` | STS service that exchanges the web identity token |
| `AWS_CONTAINER_CREDENTIALS_RELATIVE_URI` | unset | Path of the ECS credentials on `169.254.170.2` |
| `AWS_CONTAINER_CREDENTIALS_FULL_URI` | unset | URL of the EKS credentials. Needs `AWS_CONTAINER_AUTHORIZATION_TOKEN_FILE` |
| `AWS_CONTAINER_AUTHORIZATION_TOKEN_FILE` | unset | Token file for that URL |
| `AWS_METADATA_ENDPOINT` | `http://169.254.169.254` | Instance metadata service |
| `AWS_IMDSV1_FALLBACK` | `false` | Fall back to version 1 of the instance metadata service |

### S3 requests

The region and bucket only come from the config file.

| Variable | Default | Description |
| --- | --- | --- |
| `AWS_ENDPOINT_URL_S3` | unset | Overrides `endpoint` in the config file, which has to be set too |
| `AWS_SERVER_SIDE_ENCRYPTION` | unset | Encryption of uploaded files: `AES256`, `aws:kms` or `aws:kms:dsse` |
| `AWS_SSE_KMS_KEY_ID` | unset | KMS key for the `aws:kms` types |
| `AWS_SSE_BUCKET_KEY_ENABLED` | unset | Use an S3 bucket key with KMS |
| `AWS_CHECKSUM_ALGORITHM` | unset | Checksum to send with uploads, `sha256` or `crc64nvme` |
| `AWS_UNSIGNED_PAYLOAD` | `false` | Don't include the content in the signature of an upload |
| `AWS_REQUEST_PAYER` | `false` | Pay for requests to a requester-pays bucket |
| `AWS_DISABLE_BULK_DELETE` | `false` | Delete files one by one, for services without `DeleteObjects` |
| `AWS_DEFAULT_CONTENT_TYPE` | unset | Content type of uploaded files |

### S3 connections

| Variable | Default | Description |
| --- | --- | --- |
| `SSL_CERT_DIR` | unset | Directories with more certificates to trust, separated by colons |
| `HTTP_PROXY`, `HTTPS_PROXY`, `ALL_PROXY` | unset | Proxy for `http://`, `https://` or all requests |
| `NO_PROXY` | unset | Hosts that skip that proxy, separated by commas |
| `AWS_PROXY_URL` | unset | Proxy for S3, used instead of the ones above |
| `AWS_PROXY_EXCLUDES` | unset | Hosts that skip `AWS_PROXY_URL`, separated by commas |
| `AWS_PROXY_CA_CERTIFICATE` | unset | CA certificate of `AWS_PROXY_URL`, as PEM |
| `AWS_ALLOW_INVALID_CERTIFICATES` | `false` | Don't check certificates. This is insecure |
| `AWS_CONNECT_TIMEOUT` | `5s` | Time limit for connecting |
| `AWS_POOL_IDLE_TIMEOUT` | `90s` | Time an unused connection stays open |
| `AWS_POOL_MAX_IDLE_PER_HOST` | unlimited | Unused connections that stay open for each host |
| `AWS_RANDOMIZE_ADDRESSES` | `true` | Connect to a random address of the host |
| `AWS_USER_AGENT` | `object_store/<version>` | User agent of the requests |
| `AWS_HTTP1_ONLY` | `true` | Only use HTTP/1. Set it to `false` for HTTP/2 |
| `AWS_HTTP2_ONLY` | `false` | Only use HTTP/2 |
| `AWS_HTTP2_KEEP_ALIVE_INTERVAL` | unset | Time between HTTP/2 pings |
| `AWS_HTTP2_KEEP_ALIVE_TIMEOUT` | `20s` | Time to wait for an answer to a ping |
| `AWS_HTTP2_KEEP_ALIVE_WHILE_IDLE` | `false` | Also send pings on unused connections |
| `AWS_HTTP2_MAX_FRAME_SIZE` | unset | Largest HTTP/2 frame it accepts, in bytes |

## Updating

[`scripts/update.sh`](../../scripts/update.sh) sets the Celler commit in the
[Containerfile](Containerfile) to the latest one. A
[daily workflow](../../README.md#updates) opens a pull request with it. Celler
has no stable releases yet, only a release candidate, so the image is tagged with
the date of the commit. Database migrations can't always be undone, so back up
the database before you update.
