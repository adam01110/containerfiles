# AnonymousOverflow

The [canine.tools fork](https://git.canine.tools/canine.tools/anonymous_overflow)
of AnonymousOverflow, an alternative frontend for Stack Overflow, published as
`atcr.io/adam0.dev/anonymous-overflow`.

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

`APP_URL` and `JWT_SIGNING_SECRET` are required. `FLARESOLVER` is the address of
a [FlareSolverr](https://github.com/FlareSolverr/FlareSolverr) instance. If you
change `PORT`, change `HEALTHCHECK_URL` too.

It runs without any writable directory, as any user.

## Updating

[`update.sh`](update.sh) sets the commit in the [Containerfile](Containerfile) to
the latest one. A [daily workflow](../../README.md#updates) opens a pull request
with it. The fork has no releases, so the image is tagged with the date of the
commit.
