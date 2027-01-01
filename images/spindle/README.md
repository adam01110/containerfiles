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

There are many more, which are all under [Other settings](#other-settings).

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

## Uploading to Celler

Spindle can't upload to [Celler](../celler/README.md), because Celler doesn't
support uploads over plain HTTP and its API is no longer the one of Attic. The
image also has `celler-upload`, which accepts the uploads and sends them on. Run
it next to spindle:

```yaml
services:
  celler-upload:
    image: atcr.io/adam0.dev/spindle:latest
    entrypoint: ["/usr/bin/celler-upload"]
    environment:
      CELLER_URL: https://celler.example.com
      HEALTHCHECK_URL: http://127.0.0.1:8080/
    healthcheck:
      test: ["CMD", "healthcheck"]
  spindle:
    environment:
      SPINDLE_NIX_CACHE_UPLOAD_URL: http://spindle:${CELLER_TOKEN}@celler-upload:8080/main
```

The path at the end is the name of the cache. The token needs the pull and push
permissions for it, and `celler-upload` passes it on without storing it. Each
file is in `/tmp` until Celler has it, so leave out `read_only` or mount
something there. It only supports uploads compressed with zstd, which is what
spindle sends, or without compression.

Every repository on the spindle uploads to the same cache. Add it to
`SPINDLE_NIX_CACHE_READ_URLS` and its key to
`SPINDLE_NIX_CACHE_TRUSTED_PUBLIC_KEYS` as well, so that jobs can use it.

| Variable | Default | Description |
| --- | --- | --- |
| `CELLER_URL` | required | Address of Celler |
| `TMPDIR` | `/tmp` | Directory for the files |

## Other settings

These are the rest of the variables in the
[Spindle reference](https://tangled.org/docs/reference/spindle-config/), without
deprecated ones, plus two that it leaves out, `SPINDLE_SERVER_LIAR_PDS` and
`SPINDLE_SERVER_FOSTER_KNOT`. Durations look like `5m` or `720h`, lists are
separated by commas, and relative paths start from `/app`.

The libraries it uses read some standard variables too: `DOCKER_HOST`,
`DOCKER_API_VERSION`, `DOCKER_CERT_PATH` and `DOCKER_TLS_VERIFY` for the `nixery`
engine, `AWS_ACCESS_KEY_ID` and the other AWS SDK variables for S3, and
`HTTP_PROXY`, `HTTPS_PROXY` and `NO_PROXY`.

### Role

| Variable | Default | Description |
| --- | --- | --- |
| `SPINDLE_ROLE` | `standalone` | `standalone` ingests events and runs jobs, `mill` ingests events and places jobs on executors, `executor` dials a mill and runs jobs |
| `SPINDLE_LOG_FORMAT` | `text` | Format of logs on stderr: `text` or `json` |

### Server

| Variable | Default | Description |
| --- | --- | --- |
| `SPINDLE_SERVER_ADMINS` | unset | DIDs of additional admins. Each entry must be a valid DID |
| `SPINDLE_SERVER_ADMISSION` | `closed` | `closed` serves admins and the allow-list, `open` serves anyone who is not banned |
| `SPINDLE_SERVER_LISTEN_ADDR` | `0.0.0.0:6555` | HTTP listen address |
| `SPINDLE_SERVER_METRICS_LISTEN_ADDR` | `127.0.0.1:9091` | Prometheus metrics listen address |
| `SPINDLE_SERVER_DB_PATH` | `spindle.db` | SQLite database path. Also the default `--db` of the admin subcommands |
| `SPINDLE_SERVER_REPO_DIR` | `repos` | Directory of per-repo checkouts |
| `SPINDLE_SERVER_JETSTREAM_ENDPOINT` | `wss://jetstream1.us-west.bsky.network/subscribe` | Jetstream endpoint for live events |
| `SPINDLE_SERVER_PLC_URL` | `https://plc.directory` | PLC directory for DID resolution |
| `SPINDLE_SERVER_LIAR_PDS` | unset | Server with the records of accounts that haven't moved them to their own PDS |
| `SPINDLE_SERVER_FOSTER_KNOT` | unset | Knot with the manifests of repos whose own knot doesn't have them |
| `SPINDLE_SERVER_DEV` | `false` | Development mode: allows plain HTTP and private-network addresses for knots, webhooks, clones and backfill |
| `SPINDLE_SERVER_DEV_EXTRA_HOSTS` | unset | Hostnames mapped to `host-gateway` in nixery workflow containers |
| `SPINDLE_SERVER_LOG_DIR` | `/var/log/spindle` | Directory of workflow log files. In standalone, the disk artifact store when `SPINDLE_ARTIFACT_STORES_DISK_DIR` is unset |
| `SPINDLE_SERVER_LOG_MAX_BYTES` | `33554432` | Maximum size of one workflow's stored log, in bytes. Output past it is dropped. `0` means no cap |
| `SPINDLE_SERVER_MAX_JOB_COUNT` | `2` | Pipelines that run at once, not counting those whose workflows all run on Namespace |
| `SPINDLE_SERVER_REPO_JOB_WORKERS` | `256` | Repos refreshed at once, shared between knots. Must be greater than zero |
| `SPINDLE_SERVER_NOTIFY_SLOTS` | `64` | Knot notify events processed at once, shared between knots. Must be greater than zero |
| `SPINDLE_SERVER_PRIORITY_KNOTS` | unset | Knot hosts or `did:web` DIDs that get reserved repo job workers and notify slots |
| `SPINDLE_SERVER_PRIORITY_REPO_JOB_WORKERS` | `0` | Repo job workers reserved for priority knots. `0` means a quarter of `SPINDLE_SERVER_REPO_JOB_WORKERS` |
| `SPINDLE_SERVER_PRIORITY_NOTIFY_SLOTS` | `0` | Notify slots reserved for priority knots. `0` means a quarter of `SPINDLE_SERVER_NOTIFY_SLOTS` |
| `SPINDLE_SERVER_DOCKER_SOCKET` | unset | Docker socket mounted into nixery workflow containers and set as their `DOCKER_HOST`. Gives authors root on the host |
| `SPINDLE_SERVER_CORS_ORIGINS` | `*` | Origins allowed to call XRPC from a browser. Set it empty to disable CORS |
| `SPINDLE_SERVER_LOGS_ADDR` | unset | `host:port` of a [cilogs](../cilogs/README.md) SSH server, returned to a knot whose push scheduled a pipeline |

### Contact and links

| Variable | Default | Description |
| --- | --- | --- |
| `SPINDLE_LINKS_PRIVACY_POLICY` | unset | Privacy policy URL. Absolute |
| `SPINDLE_LINKS_TERMS_OF_SERVICE` | unset | Terms of service URL. Absolute |

### Backfill

| Variable | Default | Description |
| --- | --- | --- |
| `SPINDLE_SERVER_HYDRANT_DIR` | `hydrant` | Directory of the embedded hydrant database, its API socket and the spindle cursor |

### Secrets

| Variable | Default | Description |
| --- | --- | --- |
| `SPINDLE_SERVER_SECRETS_PROVIDER` | `sqlite` | `sqlite` stores secrets in the spindle database, `openbao` uses an OpenBao Proxy |
| `SPINDLE_SERVER_SECRETS_OPENBAO_PROXY_ADDR` | `http://127.0.0.1:8200` | OpenBao Proxy address |
| `SPINDLE_SERVER_SECRETS_OPENBAO_MOUNT` | `spindle` | KV v2 mount |

### Nixery engine

| Variable | Default | Description |
| --- | --- | --- |
| `SPINDLE_NIXERY_PIPELINES_WORKFLOW_TIMEOUT` | `5m` | Default workflow timeout |
| `SPINDLE_NIXERY_PIPELINES_MAX_JOB_MEMORY_MB` | `6144` | Memory limit per workflow container, in MiB |
| `SPINDLE_NIXERY_PIPELINES_MAX_CONCURRENT_WORKFLOWS` | `8` | Workflow containers running at once |

### MicroVM engine

| Variable | Default | Description |
| --- | --- | --- |
| `SPINDLE_MICROVM_PIPELINES_DEFAULT_IMAGE` | `nixos-x86_64` | Image used when a workflow sets no `image` |
| `SPINDLE_MICROVM_PIPELINES_AGENT_PORT` | `10240` | vsock port of the guest agent |
| `SPINDLE_MICROVM_PIPELINES_ENABLE_KVM` | `true` | Use KVM acceleration |
| `SPINDLE_MICROVM_PIPELINES_WORKFLOW_TIMEOUT` | `5m` | Default workflow timeout |
| `SPINDLE_MICROVM_PIPELINES_AGING_THRESHOLD` | `30s` | Queue time after which smaller requests can no longer go ahead of a workflow |
| `SPINDLE_MICROVM_PIPELINES_MAX_TOTAL_MEMORY_MIB` | `0` | Memory across all running microVMs, in MiB. `0` means unlimited |
| `SPINDLE_MICROVM_PIPELINES_MAX_TOTAL_VCPUS` | `0` | vCPUs across all running microVMs. `0` means unlimited |
| `SPINDLE_MICROVM_PIPELINES_MAX_TOTAL_DISK_MIB` | `0` | Disk across all running microVMs, in MiB. `0` means unlimited |
| `SPINDLE_MICROVM_PIPELINES_MAX_WORKFLOW_MEMORY_MIB` | `0` | Memory one workflow may request, in MiB. `0` means unlimited |
| `SPINDLE_MICROVM_PIPELINES_MAX_WORKFLOW_VCPUS` | `0` | vCPUs one workflow may request. `0` means unlimited |
| `SPINDLE_MICROVM_PIPELINES_MAX_WORKFLOW_DISK_MIB` | `0` | Disk one workflow may request, in MiB. `0` means unlimited |

### MicroVM cgroups

| Variable | Default | Description |
| --- | --- | --- |
| `SPINDLE_MICROVM_PIPELINES_ENABLE_CGROUPS` | `false` | Run each workflow's processes in a per-workflow cgroup |
| `SPINDLE_MICROVM_PIPELINES_CGROUP_PARENT` | `self` | Parent cgroup. `self` is the spindle process's own cgroup |
| `SPINDLE_MICROVM_PIPELINES_CGROUP_PIDS_MAX` | `4096` | Process limit per workflow cgroup |
| `SPINDLE_MICROVM_PIPELINES_CGROUP_SWAP_MAX_MIB` | unset | Swap limit per workflow cgroup, in MiB |
| `SPINDLE_MICROVM_PIPELINES_CGROUP_CPU_MAX_PERCENT` | `0` | CPU quota as a percentage of one core. `0` caps each VM at its vCPU count, negative disables the limit |
| `SPINDLE_MICROVM_PIPELINES_CGROUP_IO_WEIGHT` | `0` | IO weight, 1 to 10000. `0` leaves IO unlimited |
| `SPINDLE_MICROVM_PIPELINES_CGROUP_SUPERVISOR_MEMORY_MIN_MIB` | `512` | `memory.min` of the spindle supervisor cgroup, in MiB |

### MicroVM debug SSH

| Variable | Default | Description |
| --- | --- | --- |
| `SPINDLE_MICROVM_PIPELINES_DEBUG_SSH_ENABLED` | `false` | Allow SSH into the VM of a failed workflow |
| `SPINDLE_MICROVM_PIPELINES_DEBUG_SSH_LISTEN_ADDR` | `0.0.0.0:2222` | Debug SSH listen address |
| `SPINDLE_MICROVM_PIPELINES_DEBUG_SSH_HOST` | unset | Host in the printed SSH command |
| `SPINDLE_MICROVM_PIPELINES_DEBUG_SSH_JUMP_HOST` | unset | Jump host in the printed SSH command |
| `SPINDLE_MICROVM_PIPELINES_DEBUG_SSH_HOST_KEY_PATH` | unset | Host private key. Unset generates one next to the database |
| `SPINDLE_MICROVM_PIPELINES_DEBUG_SSH_GRACE_PERIOD` | `5m` | Time a failed workflow's VM stays up after failure |

### Namespace engine

This engine needs `SPINDLE_OIDC_ISSUER`, and Spindle refuses to start with a
`SPINDLE_NAMESPACE_PIPELINES_` variable that isn't listed here.

| Variable | Default | Description |
| --- | --- | --- |
| `SPINDLE_NAMESPACE_PIPELINES_ENABLED` | `false` | Offer `engine: namespace` |
| `SPINDLE_NAMESPACE_PIPELINES_WORKFLOW_TIMEOUT` | `30m` | Default workflow timeout, at most `6h` |
| `SPINDLE_NAMESPACE_PIPELINES_DEFAULT_MACHINE` | `linux/amd64:2x4` | Machine for workflows that set no `namespace.machine` |
| `SPINDLE_NAMESPACE_PIPELINES_DEFAULT_IMAGE` | `docker.io/nixos/nix:latest` | Image for Linux workflows that set no `image`. Needs `bash` and `git`, and `nix` for `dependencies` |
| `SPINDLE_NAMESPACE_PIPELINES_COMPUTE_ENDPOINT` | `https://us.compute.namespaceapis.com` | Namespace compute API |
| `SPINDLE_NAMESPACE_PIPELINES_IAM_ENDPOINT` | `https://iam.namespaceapis.com` | Where a run's OIDC token is exchanged for a workspace token |

### Nix cache

| Variable | Default | Description |
| --- | --- | --- |
| `SPINDLE_NIX_CACHE_READ_URLS` | unset | Binary caches microVM guests read from (http or https). Replaces cache.nixos.org, so list it too or guests build all from source |
| `SPINDLE_NIX_CACHE_TRUSTED_PUBLIC_KEYS` | unset | Trusted public keys for those caches |
| `SPINDLE_NIX_CACHE_UPLOAD_URL` | unset | Shared binary cache that guest builds are uploaded to. Safe only with trusted owners; see [Self-hosting](https://tangled.org/docs/spindles/self-hosting/#caches) |
| `SPINDLE_NIX_CACHE_REQUIRE_SIGNED_UPLOADS` | `false` | Require uploaded narinfos to be signed by a trusted key. The key must reach only repositories you trust |
| `SPINDLE_NIX_CACHE_ATTIC_URL` | unset | atticd URL. Every repository gets its own cache there. Cannot be set with the upload URL. Executors set it too. Reach it over loopback or TLS |
| `SPINDLE_NIX_CACHE_ATTIC_KEY_PATH` | unset | PEM file with the RSA private key that signs attic tokens. Set with the attic URL on a standalone spindle or mill; executors ignore it |
| `SPINDLE_NIX_CACHE_RUN_UPLOAD_MIB` | `32768` | Raw NAR MiB one run may upload to a repository cache without a limit; with one, twice the limit. Zero is no cap |
| `SPINDLE_NIX_CACHE_MAX_MIB` | `0` | MiB all repository caches in attic may hold together, by uncompressed size. Past it, least recently used paths are evicted. Zero is no cap |
| `SPINDLE_NIX_CACHE_RETENTION` | `336h` | Evict repository cache paths unused for this long. Zero turns it off |
| `SPINDLE_NIX_CACHE_MAX_STAGED_MIB` | `5120` | Upload staging limit, in MiB. Must be greater than zero |
| `SPINDLE_NIX_CACHE_MAX_STAGED_OBJECTS` | `1024` | Upload staging object limit. Must be greater than zero |

### CI cache

| Variable | Default | Description |
| --- | --- | --- |
| `SPINDLE_CACHE_BACKEND` | unset | `disk` or `s3`. Unset disables the cache |
| `SPINDLE_CACHE_DISK_DIR` | `cache` next to the database | Directory of the `disk` backend |
| `SPINDLE_CACHE_S3_BUCKET` | unset | Unversioned bucket of the `s3` backend |
| `SPINDLE_CACHE_S3_PREFIX` | `spindle/cache` | Key prefix in the bucket |
| `SPINDLE_CACHE_STORE_ID` | unset | Identity of a shared cache store. A mill places cached workflows only on executors with the same value; unset on a mill disables the cache |
| `SPINDLE_CACHE_RETENTION` | `720h` | Time since last use after which an entry is deleted. `0` keeps entries forever |
| `SPINDLE_CACHE_PRUNE_INTERVAL` | `1h` | Interval between prunes of expired entries, of entries past `SPINDLE_CACHE_MAX_BYTES`, of repository nix caches, and of users and repos over their cache storage quota |
| `SPINDLE_CACHE_MAX_ENTRIES_PER_OWNER` | `1000` | Entries across all repos of one owner. `0` means unlimited |
| `SPINDLE_CACHE_MAX_BYTES` | `0` | Bytes stored across the whole cache. Past it, the least recently used entries not being restored are evicted. `0` means unlimited |

### Artifact stores

| Variable | Default | Description |
| --- | --- | --- |
| `SPINDLE_ARTIFACT_STORES_DISK_DIR` | unset | Directory of the disk store |
| `SPINDLE_ARTIFACT_STORES_S3_BUCKET` | unset | Bucket of the S3 store |
| `SPINDLE_ARTIFACT_STORES_S3_REGION` | `us-east-1` | Region of the S3 store |

### Quotas

| Variable | Default | Description |
| --- | --- | --- |
| `SPINDLE_QUOTA_USER_WORKFLOWS`, `SPINDLE_QUOTA_REPO_WORKFLOWS` | `0` | Concurrent workflows. `0` means unlimited, negative is rejected |
| `SPINDLE_QUOTA_USER_VCPUS`, `SPINDLE_QUOTA_REPO_VCPUS` | `0` | Concurrent vCPUs. `0` means unlimited, negative is rejected |
| `SPINDLE_QUOTA_USER_MEMORY_MIB`, `SPINDLE_QUOTA_REPO_MEMORY_MIB` | `0` | Concurrent memory, in MiB. A microVM workflow counts its image's memory. `0` means unlimited, negative is rejected |
| `SPINDLE_QUOTA_USER_DISK_MIB`, `SPINDLE_QUOTA_REPO_DISK_MIB` | `0` | Concurrent disk, in MiB. `0` means unlimited, negative is rejected |
| `SPINDLE_QUOTA_USER_CACHE_STORAGE_MIB`, `SPINDLE_QUOTA_REPO_CACHE_STORAGE_MIB` | `5120` for users, `0` for repos | Cache storage, in MiB, for repository nix cache paths and `cache:` entries together. Up to twice the limit is accepted, and the prune evicts the least recently used of either back under it. `0` means unlimited, negative is rejected |
| `SPINDLE_QUOTA_USER_WEBHOOKS`, `SPINDLE_QUOTA_REPO_WEBHOOKS` | `0` | Webhooks. `0` means unlimited, negative is rejected |
| `SPINDLE_QUOTA_USER_CI_MINUTES_MONTHLY`, `SPINDLE_QUOTA_REPO_CI_MINUTES_MONTHLY` | `0` | CI minutes per calendar month. `0` means unlimited, negative is rejected |
| `SPINDLE_QUOTA_USER_WORKFLOW_VCPUS`, `SPINDLE_QUOTA_REPO_WORKFLOW_VCPUS` | `0` | vCPUs a single workflow may request. A bigger one is refused rather than queued. `0` means unlimited, negative is rejected |
| `SPINDLE_QUOTA_USER_WORKFLOW_MEMORY_MIB`, `SPINDLE_QUOTA_REPO_WORKFLOW_MEMORY_MIB` | `0` | Memory a single workflow may request, in MiB. A bigger one is refused rather than queued. `0` means unlimited, negative is rejected |
| `SPINDLE_QUOTA_USER_WORKFLOW_DISK_MIB`, `SPINDLE_QUOTA_REPO_WORKFLOW_DISK_MIB` | `0` | Disk a single workflow may request, in MiB. A bigger one is refused rather than queued. `0` means unlimited, negative is rejected |

### OIDC

| Variable | Default | Description |
| --- | --- | --- |
| `SPINDLE_OIDC_ISSUER` | unset | `iss` claim of workflow ID tokens. Must be set with `SPINDLE_OIDC_KEY_PATH` |
| `SPINDLE_OIDC_KEY_PATH` | unset | PEM file with an EC P-256 private key. Must be set with `SPINDLE_OIDC_ISSUER` |
| `SPINDLE_OIDC_KEY_ID` | key thumbprint | `kid` header. Defaults to the RFC 7638 thumbprint of the key |

### Mill and executors

| Variable | Default | Description |
| --- | --- | --- |
| `SPINDLE_MILL_URL` | unset | Mill websocket endpoint. Required in executor, rejected in other roles. Used by: executor |
| `SPINDLE_MILL_SHARED_SECRET` | unset | Executor token for the mill. Required in executor. Used by: executor |
| `SPINDLE_MILL_SEATS` | `4` | Seats advertised to the mill. Used by: executor |
| `SPINDLE_MILL_LABELS` | unset | Capability labels advertised to the mill. Used by: executor |
| `SPINDLE_MILL_ARTIFACT_STORE` | unset | Name of the artifact store shared by the mill and its executors. Optional when exactly one store is configured. Used by: mill, executor |
| `SPINDLE_MILL_MAX_PENDING` | `100` | Pending job queue limit. Used by: mill |
| `SPINDLE_MILL_RECONNECT_GRACE` | `45s` | Reconnect window of an executor before its leases fail. Used by: mill |
| `SPINDLE_MILL_CANCEL_ACK_TIMEOUT` | `10s` | Wait for an executor to acknowledge a cancel. Used by: mill |
| `SPINDLE_MILL_CANCEL_TEARDOWN_TIMEOUT` | `10m` | Wait for a cancelled job to tear down. Used by: mill |
| `SPINDLE_MILL_DRAIN_TIMEOUT` | `20m` | Drain time on shutdown. Must be greater than zero |
| `SPINDLE_MILL_JUMP_LISTEN_ADDR` | unset | SSH jump listen address for debug sessions on executors. Requires `SPINDLE_MILL_JUMP_HOST_KEY_PATH`. Used by: mill |
| `SPINDLE_MILL_JUMP_HOST_KEY_PATH` | unset | Host key of the jump listener. Used by: mill |
| `SPINDLE_MILL_DEBUG_EXECUTOR_PORT` | `2223` | Executor debug SSH port that the jump host forwards to. Used by: mill |
| `SPINDLE_MILL_MAX_JUMP_CONNECTIONS` | `128` | Concurrent jump connections. Must be greater than zero when the jump listener is set. Used by: mill |

### Scheduled workflows

| Variable | Default | Description |
| --- | --- | --- |
| `SPINDLE_SCHEDULE_MINIMUM_INTERVAL` | `5m` | Shortest schedule interval. Must be a positive whole number of minutes |
| `SPINDLE_SCHEDULE_CONCURRENCY` | `4` | Scheduled runs started at once. Must be greater than zero |

### Telemetry

| Variable | Default | Description |
| --- | --- | --- |
| `SPINDLE_TRACING_ENDPOINT` | unset | OTLP/HTTP endpoint for traces. Unset disables tracing |
| `SPINDLE_TRACING_SERVICE_NAME` | `spindle` | Service name on traces |
| `SPINDLE_TRACING_SAMPLE_RATIO` | `1` | Sampling ratio, 0 to 1 |
| `SPINDLE_TRACING_INSECURE` | `false` | Use plain HTTP to the collector |
| `SPINDLE_LOGGING_ENDPOINT` | unset | OTLP/HTTP endpoint for logs. Unset keeps logs on stderr |
| `SPINDLE_LOGGING_SERVICE_NAME` | `spindle` | Service name on logs |
| `SPINDLE_LOGGING_INSECURE` | `false` | Use plain HTTP to the collector |

## Updating

[`scripts/update.sh`](../../scripts/update.sh) sets the Spindle and git
versions in the [Containerfile](Containerfile) to the latest releases. A
[daily workflow](../../README.md#updates) opens a pull request with them. The
image is tagged with the version of Spindle. If you use the `microvm` engine,
update its image to the same version too.
