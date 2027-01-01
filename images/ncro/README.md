# ncro

[ncro](https://github.com/manic-systems/ncro), a proxy that sends every Nix
request to the fastest binary cache that has the path, published as
`atcr.io/adam0.dev/ncro`.

## Running it

```yaml
services:
  ncro:
    image: atcr.io/adam0.dev/ncro:latest
    read_only: true
    ports:
      - "8080:8080"
    environment:
      NCRO_UPSTREAM_1_URL: https://cache.nixos.org
      NCRO_UPSTREAM_1_PUBLIC_KEY: cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY=
      NCRO_UPSTREAM_1_PRIORITY: 10
      NCRO_UPSTREAM_2_URL: https://nix-community.cachix.org
      NCRO_UPSTREAM_2_PUBLIC_KEY: nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs=
      NCRO_UPSTREAM_2_PRIORITY: 20
    volumes:
      - ncro:/var/lib/ncro
    healthcheck:
      test: ["CMD", "healthcheck"]

volumes:
  ncro:
```

Then make it the only substituter in the `nix.conf` of your machines, and add
the public keys of the caches to `trusted-public-keys`, because Nix still checks
the signatures itself:

```ini
substituters = http://ncro.example.com:8080
```

## Configuration

Each cache has its own number, and the numbers can have gaps. Without any, the
only cache is `https://cache.nixos.org`, without a signature check.

| Variable | Default | Description |
| --- | --- | --- |
| `NCRO_UPSTREAM_<n>_URL` | required | Address of the cache: `http://`, `https://` or `s3://` |
| `NCRO_UPSTREAM_<n>_PUBLIC_KEY` | unset | Key that has to have signed its paths. Without one, ncro doesn't check signatures |
| `NCRO_UPSTREAM_<n>_PUBLIC_KEYS` | unset | More keys it accepts, separated by commas |
| `NCRO_UPSTREAM_<n>_PRIORITY` | `0` | The lowest wins between caches that are about as fast |
| `NCRO_UPSTREAM_<n>_USERNAME` | unset | User name for the cache |
| `NCRO_UPSTREAM_<n>_PASSWORD` | unset | Password for the cache |
| `NCRO_UPSTREAM_<n>_PASSWORD_FILE` | unset | Path of a file with the password |
| `NCRO_LISTEN` | `:8080` | Address it listens on: `:PORT`, `IP:PORT` or `localhost:PORT` |
| `NCRO_DB_PATH` | `/var/lib/ncro/routes.db` | Path of the SQLite database, or `:memory:` |
| `NCRO_LOG_LEVEL` | `info` | Log level, or a filter like `ncro=debug,tower_http=warn` |
| `NCRO_LOG_FORMAT` | `json` | `json` or `text` |
| `NCRO_LOG_TIMESTAMPS` | `true` | Put the time in the logs |
| `NETRC` | `.netrc` in `HOME` | Path of a netrc file with logins for the caches |
| `NCRO_CONFIG` | unset | Path of a [config file](#config-file) to use instead |
| `HEALTHCHECK_URL` | `http://127.0.0.1:8080/health` | Address the health check requests |

The rest are under [Other settings](#other-settings). If you change the port,
change `HEALTHCHECK_URL` too. The container exits if a variable that starts with
`NCRO_` doesn't exist or has a bad value. To check them without starting the
server, run the image with the same variables and `--check`.

## Permissions

The user you run it as has to be able to write to `/var/lib/ncro`, and to read
the config file if you use one. The default user, `65532`, can write to a new
named volume. A directory you mount there instead has to belong to the user. The
database only remembers which cache has which path, so you can delete it.

Anyone who can reach the port can use the caches through it, including ones that
need a login, since there's no authentication. `/status` and `/metrics` are
public too.

## Config file

ncro itself only reads a few of these variables. The image turns the others into
a config file in memory. You can also mount your own `config.toml`, which the
[configuration
reference](https://github.com/manic-systems/ncro/blob/v2.5.0/docs/configuration.md)
describes, and set `NCRO_CONFIG` to its path.

With a config file, you can only set `NCRO_LISTEN`, `NCRO_DB_PATH` and
`NCRO_LOG_LEVEL` as variables, and they override it. The image always sets
`NCRO_LISTEN`, so `server.listen` in the file does nothing.

## Health check

`/health` returns a 503 when every cache has failed 10 times in a row, so the
container is also unhealthy while the caches are unreachable.

## Limitations

- Discovery uses multicast DNS, which doesn't reach a container on a bridge
  network. It needs `network_mode: host`.
- The mesh listens on UDP port 7946, which you have to publish as well. Put
  `NCRO_MESH_PRIVATE_KEY` in `/var/lib/ncro`, where ncro creates it if it's missing.
- `credential_process` in an AWS config file doesn't work, because the image has
  no shell.
- SOCKS proxies don't work, because ncro is built without support for them.

## Other settings

Durations look like `30s`, `10m` or `1h`.

### Caches

These are for one cache, like the ones above.

| Variable | Default | Description |
| --- | --- | --- |
| `NCRO_UPSTREAM_<n>_NARINFO_TIMEOUT` | `5s` | Time limit for looking up a path |
| `NCRO_UPSTREAM_<n>_NAR_TIMEOUT` | `NCRO_SERVER_READ_TIMEOUT` | Time limit for a download to start |
| `NCRO_UPSTREAM_<n>_ON_UNAVAILABLE` | `fail` | When the cache is down and no other has the path, `fail` answers with an error and `skip` says it doesn't exist |
| `NCRO_UPSTREAM_<n>_NAR_URL_MODE` | `to_self` | Where Nix downloads from: `to_self` is ncro, `to_upstream` is the cache, and `keep` leaves the address as it is |
| `NCRO_UPSTREAM_<n>_ALLOW_HEDGING` | `true` | Also try this cache when a download from another is slow to start |
| `NCRO_UPSTREAM_<n>_REALISATIONS` | `true` | Ask this cache for realisations of content-addressed derivations |
| `NCRO_UPSTREAM_<n>_FILTER_<m>_ACTION` | `allow` | `allow` or `deny` paths that match. With any `allow`, a path has to match one |
| `NCRO_UPSTREAM_<n>_FILTER_<m>_FIELD` | `name` | What to match: `name`, `store_path`, `reference` or `deriver` |
| `NCRO_UPSTREAM_<n>_FILTER_<m>_PATTERN` | required | Pattern to match, in which `*` stands for anything |

The fallback cache is only for paths the others can't serve. It has the
settings of a cache with `NCRO_FALLBACK_CACHE_` instead of `NCRO_UPSTREAM_<n>_`,
except `PRIORITY`, `ALLOW_HEDGING`, `ON_UNAVAILABLE` and the filters.

| Variable | Default | Description |
| --- | --- | --- |
| `NCRO_FALLBACK_CACHE_ENABLED` | `false` | Use a fallback cache |
| `NCRO_FALLBACK_CACHE_URL` | `https://cache.nixos.org` | Address of the fallback cache. The default comes with its public key |

### Server and routes

| Variable | Default | Description |
| --- | --- | --- |
| `NCRO_SERVER_CACHE_PRIORITY` | `30` | Priority ncro tells Nix it has |
| `NCRO_SERVER_WANT_MASS_QUERY` | `true` | Tell Nix it can look up many paths at once |
| `NCRO_SERVER_READ_TIMEOUT` | `30s` | Time limit for reading a request |
| `NCRO_SERVER_WRITE_TIMEOUT` | `30s` | Time limit for writing a response |
| `NCRO_CACHE_MAX_ENTRIES` | `100000` | Number of routes to remember |
| `NCRO_CACHE_TTL` | `1h` | How long to remember which cache has a path |
| `NCRO_CACHE_NEGATIVE_TTL` | `10m` | How long to remember that no cache has a path |
| `NCRO_CACHE_LATENCY_ALPHA` | `0.3` | Weight of the newest measurement in the average latency of a cache |
| `NCRO_CACHE_SLOW_STATEMENT_THRESHOLD` | `1s` | Log database queries that take longer |
| `NCRO_CACHE_MASS_QUERY_MAX_CONCURRENT_RACES` | `64` | Paths to look up at the same time |
| `NCRO_CACHE_MASS_QUERY_PER_UPSTREAM_MAX_INFLIGHT` | `8` | Lookups at the same time for each cache |
| `NCRO_CACHE_MASS_QUERY_IN_MEMORY_NEGATIVE_TTL` | `5s` | How long to remember in memory that no cache has a path |
| `NCRO_CACHE_MASS_QUERY_UPSTREAM_COOLDOWN` | `15s` | How long to leave a cache alone after it fails |
| `NCRO_CACHE_NAR_HEDGING_ENABLED` | `true` | Try another cache when a download is slow to start |
| `NCRO_CACHE_NAR_HEDGING_DELAY` | `1s` | How long to wait before that |
| `NCRO_CACHE_NAR_HEDGING_MAX_INFLIGHT` | `2` | Caches to try at the same time for one download |

### Discovery and mesh

| Variable | Default | Description |
| --- | --- | --- |
| `NCRO_DISCOVERY_ENABLED` | `false` | Find caches on the local network |
| `NCRO_DISCOVERY_SERVICE_NAME` | `_nix-serve._tcp` | Service to look for |
| `NCRO_DISCOVERY_DOMAIN` | `local` | Domain to look in |
| `NCRO_DISCOVERY_DISCOVERY_TIME` | `5s` | How long to wait for answers |
| `NCRO_DISCOVERY_PRIORITY` | `20` | Priority of the caches it finds |
| `NCRO_DISCOVERY_ADDRESS_FAMILY` | `any` | `any`, `ipv4` or `ipv6` |
| `NCRO_MESH_ENABLED` | `false` | Share routes with other ncro servers |
| `NCRO_MESH_BIND_ADDR` | `[::]:7946` | UDP address the mesh listens on |
| `NCRO_MESH_PRIVATE_KEY` | unset | Path of the private key of this server. Without one, it gets a new key every start |
| `NCRO_MESH_GOSSIP_INTERVAL` | `30s` | Time between updates to the others |
| `NCRO_MESH_PEER_<n>_ADDR` | unset | Address of another server |
| `NCRO_MESH_PEER_<n>_PUBLIC_KEY` | unset | Public key of that server |

### Libraries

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
