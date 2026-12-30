# BreezeWiki

[BreezeWiki](https://gitdab.com/cadence/breezewiki), an alternative frontend for
Fandom wikis, published as `atcr.io/adam0.dev/breezewiki`.

## Running it

```yaml
services:
  breezewiki:
    image: atcr.io/adam0.dev/breezewiki:latest
    read_only: true
    ports:
      - "10416:10416"
    environment:
      BW_CANONICAL_ORIGIN: https://breezewiki.example.com
    healthcheck:
      test: ["CMD", "healthcheck"]
```

## Configuration

| Variable | Default | Description |
| --- | --- | --- |
| `BW_CANONICAL_ORIGIN` | unset | Public URL of the instance, which BreezeWiki recommends setting |
| `BW_PORT` | `10416` | Port it listens on |
| `HEALTHCHECK_URL` | `http://127.0.0.1:10416/` | Address the health check requests |

Any other [setting](https://docs.breezewiki.com/Configuration.html) can be an
environment variable that starts with `BW_` too, or you can mount a config file
at `/app/config.ini`. If you change the port, change `HEALTHCHECK_URL` too.

## Permissions

It runs without any writable directory. Only `access_log::enabled` needs one, so
if you turn that on, mount something at `/app/storage` that the container's user
can write to.

## Limitations

- The captcha needs Cairo and Pango, which aren't in the image. The container
  exits at startup if `captcha::enabled` is on.
- Offline mode, `feature_offline::enabled`, needs SQLite, which isn't in the
  image either.

## How it's built

[Racket](https://racket-lang.org) normally loads OpenSSL while it runs, which a
static binary can't do. [`dl.c`](dl.c) links it in instead.
[`page-captcha.rkt`](page-captcha.rkt) replaces the captcha page.

## Updating

[`scripts/update.sh`](../../scripts/update.sh) sets the BreezeWiki commit and
Racket version in the [Containerfile](Containerfile) to the latest ones. A
[daily workflow](../../README.md#updates) opens a pull request with them.
BreezeWiki has no releases, so the image is tagged with the date of the commit.
Third-party Racket packages aren't pinned, so each build gets the latest ones.
