# Glance updater

Updates the Git checkout of a [Glance](https://github.com/glanceapp/glance)
config when [Tangled](https://tangled.org) sends a signed push event for `main`.
It runs [webhook](https://github.com/adnanh/webhook) and is published as
`atcr.io/adam0.dev/glance-updater`.

## Running it

Generate a secret with `openssl rand -hex 32`, then add the service:

```yaml
services:
  updater:
    image: atcr.io/adam0.dev/glance-updater:latest
    user: "1000:1000"
    read_only: true
    ports:
      - "9000:9000"
    environment:
      WEBHOOK_SECRET: ${GLANCE_WEBHOOK_SECRET}
    volumes:
      - /var/lib/glance:/repo
    healthcheck:
      test: ["CMD", "healthcheck"]
```

In the settings of the Tangled repository, add a push webhook for
`https://<your-domain>/hooks/glance` with the same secret. Requests for
another event or branch get a 401, and ones with a wrong signature get a 500.

The checkout has to belong to the user you run the container as, and its
`origin` has to be an HTTPS remote, because the image has no SSH client.

Every update fetches `main` from `origin` and resets the checkout to it. That
overwrites changes to tracked files and local commits, but keeps untracked
files. The response is sent before the update finishes, so look in the container
logs if one fails.

## Updating

[`scripts/update.sh`](../../scripts/update.sh) sets the webhook and git
versions in the [Containerfile](Containerfile) to the latest releases. A
[daily workflow](../../README.md#updates) opens a pull request with them. The
image is tagged with the version of webhook.
