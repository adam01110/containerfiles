# Celler

[Celler](https://github.com/celler-cache/celler), a Nix binary cache server
forked from [Attic](https://github.com/zhaofengli/attic), published as
`atcr.io/adam0.dev/celler`.

## Running it

Celler signs and checks access tokens with a secret. Generate it in `.env`,
where Compose finds it:

```console
mkdir data
echo "CELLER_JWT_HS256_SECRET_KEY=$(openssl rand -hex 32)" > .env
```

This one uses SQLite and keeps the cached files in a local directory:

```yaml
services:
  celler:
    image: atcr.io/adam0.dev/celler:latest
    user: "1000:1000"
    init: true
    read_only: true
    ports:
      - "8080:8080"
    environment:
      CELLER_API_ENDPOINT: https://cache.example.com/
      # The health check uses the second one.
      CELLER_ALLOWED_HOSTS: cache.example.com,127.0.0.1:8080
      CELLER_DATABASE_URL: sqlite:///data/server.db?mode=rwc
      CELLER_STORAGE_TYPE: local
      CELLER_STORAGE_PATH: /data/storage
      CELLER_JWT_HS256_SECRET_KEY: ${CELLER_JWT_HS256_SECRET_KEY}
    volumes:
      - ./data:/data
    healthcheck:
      test: ["CMD", "healthcheck"]
```

Celler doesn't handle the stop signal itself. Without `init`, stopping the
container takes 10 seconds.

Make a token with the `celler` client in the image, which reads the secret from
standard input here:

```console
. ./.env
printf %s "$CELLER_JWT_HS256_SECRET_KEY" |
  podman run --rm -i --entrypoint celler atcr.io/adam0.dev/celler:latest \
  admin make-token --signing-algorithm hs256 --signing-key /dev/stdin \
  --sub admin --validity "1 year" \
  --pull "*" --push "*" --delete "*" --create-cache "*" --configure-cache "*" \
  --configure-cache-retention "*" --destroy-cache "*"
```

On a machine with Nix, install the client, log in with that token and create a
cache:

```console
celler login example https://cache.example.com/ <token>
celler cache create main
celler push main ./result
```

## Configuration

| Variable | Default | Description |
| --- | --- | --- |
| `CELLER_DATABASE_URL` | required | `sqlite://` or `postgres://` address of the database |
| `CELLER_STORAGE_TYPE` | required | `local` or `s3` |
| `CELLER_STORAGE_PATH` | required for `local` | Directory for the cached files |
| `CELLER_STORAGE_REGION` | required for `s3` | Region of the bucket |
| `CELLER_STORAGE_BUCKET` | required for `s3` | Name of the bucket |
| `CELLER_STORAGE_ENDPOINT` | unset | Address of an S3 service other than AWS |
| `CELLER_STORAGE_ACCESS_KEY_ID` | unset | Access key for S3. Needs the secret key too |
| `CELLER_STORAGE_SECRET_ACCESS_KEY` | unset | Secret key for S3 |
| `CELLER_JWT_HS256_SECRET_KEY` | required | Secret for tokens. Use this or one of the [other keys](#token-keys) |
| `CELLER_API_ENDPOINT` | unset | Public URL, with a slash at the end |
| `CELLER_ALLOWED_HOSTS` | unset | Hosts it answers to, separated by commas |
| `CELLER_LISTEN` | `[::]:8080` | Address it listens on |
| `CELLER_CONFIG` | `/config/server.toml` | Path of a [config file](#config-file) to use instead |
| `RUST_LOG` | `error` | What to log, such as `info` or `celler_server=debug` |
| `AWS_ALLOW_HTTP` | `false` | Allow an S3 endpoint that starts with `http://` |
| `SSL_CERT_FILE` | `/etc/ssl/certs/ca-certificates.crt` | Certificates it trusts for S3 |
| `HEALTHCHECK_URL` | `http://127.0.0.1:8080/` | Address the health check requests |

The rest are under [Other settings](#other-settings). Without
`CELLER_ALLOWED_HOSTS` and `CELLER_API_ENDPOINT`, Celler trusts the `Host`
header of every request. If you set `CELLER_ALLOWED_HOSTS`, include the host and
port of `HEALTHCHECK_URL`. If you change the port, change `HEALTHCHECK_URL` too.

The container exits if a variable that starts with `CELLER_` doesn't exist or
has a bad value. To check them without starting the server, run the image with
the same variables and `--mode check-config`. It also exits if one of the old
`ATTIC_SERVER_` or `CELLER_SERVER_` variables with keys or configuration is set.
The [migration guide](https://celler.x86.lol/admin-guide/attic-migration.html)
explains what replaces them.

## Permissions

It runs as any user, who has to be able to write to `/data`, and to read
`/config` if you use a config file. Create the directories yourself, with that
user as the owner. With PostgreSQL
and S3 it doesn't need `/data`.

## Token keys

Celler supports two kinds of key for tokens, and you can only use one:

- HS256 uses one secret, which isn't known to be breakable by a quantum computer
  if it's long and random. Anyone who can read the configuration of the server
  can make tokens.
- RS256 uses an RSA key pair, which a quantum computer could break. The server
  only has the public key, so it can't make tokens.

There are no post-quantum key pairs such as ML-DSA. The signatures on the paths
in a cache are always Ed25519, which a quantum computer could break as well.
Celler makes those keys itself.

| Variable | Default | Description |
| --- | --- | --- |
| `CELLER_JWT_HS256_SECRET_KEY_FILE` | unset | Path of a file with the secret. A newline at the end counts as part of it |
| `CELLER_JWT_RS256_PUBLIC_KEY` | unset | Public key in the PEM format |
| `CELLER_JWT_RS256_PUBLIC_KEY_FILE` | unset | Path of a file with the public key |
| `CELLER_JWT_TOKEN_BOUND_ISSUER` | unset | Only accept tokens with this issuer |
| `CELLER_JWT_TOKEN_BOUND_AUDIENCES` | unset | Only accept tokens for one of these audiences, separated by commas |

## Config file

Celler itself only reads a config file. The image turns the variables that start
with `CELLER_` into one in memory. You can also mount your own at
`/config/server.toml`, which the
[reference](https://celler.x86.lol/reference/server-config.html) describes, and
then you can't set any of those variables except `CELLER_CONFIG`.

## Modes

By default one container does everything. Arguments after the image name, or
`command` in Compose, go to `cellerd`, so `--mode` can split it up:

| Mode | Description |
| --- | --- |
| `monolithic` | Migrate the database, then run the server and the garbage collector. This is the default |
| `api-server` | Only run the server. It doesn't migrate the database |
| `garbage-collector` | Only run the garbage collector, every 12 hours unless you change it |
| `garbage-collector-once` | Collect garbage once and exit |
| `db-migrations` | Migrate the database and exit |
| `check-config` | Check the config file and exit |

Several servers need PostgreSQL and S3. Nothing is deleted by age until you set
a retention period, either for a cache with the client or for all of them with
`CELLER_GARBAGE_COLLECTION_DEFAULT_RETENTION_PERIOD`.

## Limitations

- Only use the `celler` in the image for `admin make-token`. Commands such as
  `push` and `use` need the Nix store and configuration of your machine.
- The Attic client can't push to Celler. Use the client from the same version as
  the server.

## Other settings

Durations look like `30s`, `12h` or `30d`.

### Server

| Variable | Default | Description |
| --- | --- | --- |
| `CELLER_SUBSTITUTER_ENDPOINT` | `CELLER_API_ENDPOINT` | Public URL Nix downloads from, if it's a different one |
| `CELLER_SOFT_DELETE_CACHES` | `false` | Keep deleted caches in the database. Their names can't be used again |
| `CELLER_REQUIRE_PROOF_OF_POSSESSION` | `true` | Clients have to upload a file even if another cache has it. Otherwise knowing its hash is enough to get it |
| `CELLER_MAX_NAR_INFO_SIZE` | `1048576` | Largest description of an upload, in bytes |
| `CELLER_DATABASE_HEARTBEAT` | `false` | Send a query every minute to keep the connection open |
| `CELLER_COMPRESSION_TYPE` | `zstd` | `zstd`, `brotli`, `xz` or `none` |
| `CELLER_COMPRESSION_LEVEL` | depends on the type | Compression level. Needs the type too |
| `CELLER_GARBAGE_COLLECTION_INTERVAL` | `12h` | Time between garbage collections. `0s` turns them off |
| `CELLER_GARBAGE_COLLECTION_DEFAULT_RETENTION_PERIOD` | `0s` | Delete files nobody used for this long. `0s` keeps them |

Chunking stores the parts that files have in common once. It's off by default,
and needs all four of these. Changing them later makes it less effective for a
while.

| Variable | Default | Description |
| --- | --- | --- |
| `CELLER_CHUNKING_NAR_SIZE_THRESHOLD` | unset | Split files from this size, in bytes. `0` turns it off |
| `CELLER_CHUNKING_MIN_SIZE` | unset | Smallest part, in bytes |
| `CELLER_CHUNKING_AVG_SIZE` | unset | Average part, in bytes |
| `CELLER_CHUNKING_MAX_SIZE` | unset | Largest part, in bytes |

### Libraries

| Variable | Default | Description |
| --- | --- | --- |
| `TOKIO_WORKER_THREADS` | number of CPUs | Threads that handle requests |
| `NO_COLOR` | unset | Set it to anything to turn off colors in the logs |
| `RUST_BACKTRACE` | `0` | `1` adds a backtrace to crashes |

### PostgreSQL

These fill in what `CELLER_DATABASE_URL` leaves out.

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

Celler uses the first of these that is complete: `CELLER_STORAGE_ACCESS_KEY_ID`
and its secret key, the access key below, a web identity, a container role, and
then the instance metadata.

| Variable | Default | Description |
| --- | --- | --- |
| `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY` | unset | Access key and its secret key |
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

The region and bucket only come from the `CELLER_STORAGE_` variables.

| Variable | Default | Description |
| --- | --- | --- |
| `AWS_ENDPOINT_URL_S3` | unset | Overrides `CELLER_STORAGE_ENDPOINT`, which has to be set too |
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
