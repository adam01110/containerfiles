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
| `BW_BIND_HOST` | `auto` | Address it listens on. `auto` is every interface, or only `127.0.0.1` with `BW_DEBUG` |
| `BW_PORT` | `10416` | Port it listens on |
| `BW_APPLICATION_NAME` | `BreezeWiki` | Name shown on the pages |
| `BW_FEATURE_SEARCH_SUGGESTIONS` | `true` | Suggest pages while typing, which sends the text to Fandom |
| `BW_FEATURE_JSONP::ENABLED` | `true` | Let the browser load wiki pages from Fandom with JSONP |
| `BW_STRICT_PROXY` | `false` | Also proxy stylesheets and links to image files. The BreezeWiki docs say it no longer works because of JSONP |
| `BW_PROMOTIONS::INDIE_WIKI_BUDDY` | `banner home` | Where to promote the Indie Wiki Buddy extension, any of `banner`, `home` and `footer` |
| `BW_LOG_OUTGOING` | `true` | Log the requests to Fandom |
| `BW_ACCESS_LOG::ENABLED` | `false` | Write an access log to `/app/storage/logs` |
| `BW_DEBUG` | `false` | Debug mode, with more output and less browser caching |
| `BW_INSTANCE_IS_OFFICIAL` | `false` | Say that the BreezeWiki developer runs the instance, so leave it off |
| `BW_CAPTCHA::ENABLED` | `false` | Not supported by this image, see [Limitations](#limitations) |
| `BW_CAPTCHA::LOG` | `false` | Only used by the captcha |
| `BW_CAPTCHA::IP_HEADER` | unset | Only used by the captcha |
| `BW_FEATURE_OFFLINE::ENABLED` | `false` | Serve archived wiki pages from `/app/storage`, see [Offline mode](#offline-mode) |
| `BW_FEATURE_OFFLINE::ONLY` | `false` | With offline mode, don't get pages missing from the archive from Fandom |
| `BW_FEATURE_OFFLINE::FORMAT` | `json.gz` | Format of the archived pages, `json` or `json.gz`. The archiver writes `json` |
| `BW_FEATURE_OFFLINE::SEARCH` | `fandom` | Where to search, `fandom` or `solr`. Solr has to be at `localhost:8983` inside the container |
| `SSL_CERT_FILE` | `/etc/ssl/certs/ca-certificates.crt` | Certificates it trusts |
| `HEALTHCHECK_URL` | `http://127.0.0.1:10416/` | Address the health check requests |

The names can be uppercase or lowercase. Shells can't set the ones with `::`, but
Compose can. You can also mount a
[config file](https://docs.breezewiki.com/Configuration.html) at
`/app/config.ini`, which the variables override. If you change the port, change
`HEALTHCHECK_URL` too.

## Permissions

It runs without any writable directory. Only `access_log::enabled` and offline
mode need one, so if you turn either on, mount something at `/app/storage` that
the container's user can write to.

## Offline mode

Offline mode serves wikis from an archive made with BreezeWiki's
[archiver](https://gitdab.com/cadence/breezewiki/src/branch/main/archiver), which
isn't in the image. Run it from a checkout of BreezeWiki, then mount the
`storage` directory it fills at `/app/storage`:

```yaml
services:
  breezewiki:
    environment:
      BW_FEATURE_OFFLINE::ENABLED: "true"
      BW_FEATURE_OFFLINE::FORMAT: json
    volumes:
      - ./storage:/app/storage
```

The mount has to be writable because BreezeWiki opens the archive's SQLite
database, `archiver.db`, for writing.

## Limitations

- The captcha needs Cairo and Pango, which aren't in the image. The container
  exits at startup if `captcha::enabled` is on.

## How it's built

[Racket](https://racket-lang.org) normally loads OpenSSL and SQLite while it runs,
which a static binary can't do. [`dl.c`](dl.c) links them in instead.
[`page-captcha.rkt`](page-captcha.rkt) replaces the captcha page.

## Updating

[`scripts/update.sh`](../../scripts/update.sh) sets the BreezeWiki commit and
Racket version in the [Containerfile](Containerfile) to the latest ones. A
[daily workflow](../../README.md#updates) opens a pull request with them.
BreezeWiki has no releases, so the image is tagged with the date of the commit.
Third-party Racket packages aren't pinned, so each build gets the latest ones.
