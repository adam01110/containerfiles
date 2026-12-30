# qui-sync

[qui-sync](https://github.com/prophetse7en/qui-sync), which shares and backs up
[Qui](https://github.com/autobrr/qui) automations with git, published as
`atcr.io/adam0.dev/qui-sync`.

## Running it

```yaml
services:
  qui-sync:
    image: atcr.io/adam0.dev/qui-sync:latest
    user: "1000:1000"
    init: true
    read_only: true
    tmpfs:
      - /tmp
    ports:
      - "6070:6070"
    environment:
      TZ: Europe/Amsterdam
    volumes:
      - ./config:/config
      - ./data:/data
    healthcheck:
      test: ["CMD", "healthcheck"]
```

Open port 6070 to create the admin user, and add the URL and an API key of Qui
in the settings. `init` cleans up processes that git leaves behind.

## Configuration

| Variable | Default | Description |
| --- | --- | --- |
| `TRUSTED_NETWORKS` | unset | IP addresses or CIDR ranges that don't have to log in, separated by commas. Unset trusts every private address |
| `TRUSTED_PROXIES` | unset | IP addresses or CIDR ranges of reverse proxies, separated by commas, so qui-sync sees the address of the visitor |
| `TZ` | `UTC` | Time zone of the schedules and timestamps |
| `HEALTHCHECK_URL` | `http://127.0.0.1:6070/api/health` | Address the health check requests |

It also uses `HTTP_PROXY`, `HTTPS_PROXY` and `NO_PROXY` for Qui and git.

Everything else is in the web UI and `/config/config.yml`. Behind a reverse
proxy, set `TRUSTED_PROXIES`. Otherwise every visitor seems to come from the
private address of the proxy and doesn't have to log in.

## Permissions

It runs as any user, who has to be able to write to `/config`, `/data` and
`/tmp`. Create both directories yourself, with that user as the owner.

The upstream image starts as root, changes the owner of the volumes and then
switches to `PUID` and `PGID`. This one ignores those variables and `UMASK`, so
set `user` instead. It doesn't need any capabilities.

## Limitations

Subscriptions with an SSH deploy key don't work, because the image has no `ssh`
or shell. Use a public repository or an access token over HTTPS. Git hooks that
are shell scripts don't run either.

## Updating

[`scripts/update.sh`](../../scripts/update.sh) sets the versions of qui-sync,
[cRonstrue](https://github.com/bradymholt/cRonstrue) and git in the
[Containerfile](Containerfile). A [daily workflow](../../README.md#updates)
opens a pull request with them. qui-sync has no stable releases, so it follows
the last commit, and the image is tagged with the date of it.
