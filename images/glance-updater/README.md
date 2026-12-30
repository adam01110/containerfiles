# Glance updater

[webhook](https://github.com/adnanh/webhook), set up to update the Git checkout of
a [Glance](https://github.com/glanceapp/glance) config when
[Tangled](https://tangled.org) sends a signed push event for `main`, published as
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

## Configuration

| Variable | Default | Description |
| --- | --- | --- |
| `WEBHOOK_SECRET` | required | Secret that Tangled signs the push events with |
| `HOME` | `/` | Directory where git looks for its config |
| `HEALTHCHECK_URL` | `http://127.0.0.1:9000/` | Address the health check requests |

Webhook passes its environment on to git, so git's
[own variables](https://git-scm.com/docs/git#_environment_variables) work too, and
so do proxy variables such as `HTTPS_PROXY`.

In the settings of the Tangled repository, add a push webhook for
`https://<your-domain>/hooks/glance` with the same secret. Requests for
another event or branch get a 401, and ones with a wrong signature get a 500.

The `origin` of the checkout has to be an HTTPS remote, because the image has no
SSH client.

## Permissions

The checkout you mount at `/repo` has to belong to the user you run the container
as. It doesn't need any other writable directory.

## How it updates the checkout

Every update fetches `main` from `origin` and resets the checkout to it. That
overwrites changes to tracked files and local commits, but keeps untracked
files. The response is sent before the update finishes, so look in the container
logs if one fails.

## Updating

[`scripts/update.sh`](../../scripts/update.sh) sets the webhook and git
versions in the [Containerfile](Containerfile) to the latest releases. A
[daily workflow](../../README.md#updates) opens a pull request with them. The
image is tagged with the version of webhook.
