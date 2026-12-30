# AnonymousOverflow

[AnonymousOverflow](https://github.com/httpjamesm/AnonymousOverflow), an alternative
frontend for Stack Overflow, published as `atcr.io/adam0.dev/anonymous-overflow`.

## Running it

```yaml
services:
  anonymous-overflow:
    image: atcr.io/adam0.dev/anonymous-overflow:latest
    read_only: true
    ports:
      - "8080:8080"
    environment:
      APP_URL: https://anonymous-overflow.example.com
      JWT_SIGNING_SECRET: ${JWT_SIGNING_SECRET}
      FLARESOLVER: http://flaresolverr:8191
    healthcheck:
      test: ["CMD", "healthcheck"]
```

## Configuration

| Variable | Default | Description |
| --- | --- | --- |
| `APP_URL` | required | Public URL of the instance |
| `JWT_SIGNING_SECRET` | required | Secret that signs the image proxy links |
| `FLARESOLVER` | unset | Address of a [FlareSolverr](https://github.com/FlareSolverr/FlareSolverr) instance, used when Stack Overflow returns a 403 |
| `TIMEOUT` | `120` | How long FlareSolverr can take, in seconds |
| `THEME` | `auto` | `light`, `dark` or `auto`, which follows the browser |
| `DISABLE_RATELIMIT` | unset | `true` turns off the limit of about 30 requests per minute for each IP address |
| `HOST` | `0.0.0.0` | Address it listens on |
| `PORT` | `8080` | Port it listens on |
| `DEV` | unset | `true` turns on the debug mode of the web framework |
| `HEALTHCHECK_URL` | `http://127.0.0.1:8080/` | Address the health check requests |

If you change `PORT`, change `HEALTHCHECK_URL` too.

## Permissions

It runs as any user, without any writable directory.

## Updating

[`scripts/update.sh`](../../scripts/update.sh) sets the AnonymousOverflow commit in
the [Containerfile](Containerfile) to the latest one. A
[daily workflow](../../README.md#updates) opens a pull request with it.
AnonymousOverflow has no releases, so the image is tagged with the date of the
commit.
