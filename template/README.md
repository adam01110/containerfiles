<!--
Copy to images/<name>/README.md, replace the example values and remove the comments.
Keep these headings in this order, because nix flake check fails otherwise.
-->

# App

[App](https://example.com/app), what it is in a few words, published as
`atcr.io/adam0.dev/app`.

## Running it

<!-- Start with anything that has to exist first, such as a generated secret. -->

```yaml
services:
  app:
    image: atcr.io/adam0.dev/app:latest
    read_only: true
    ports:
      - "8080:8080"
    environment:
      APP_URL: https://app.example.com
    healthcheck:
      test: ["CMD", "healthcheck"]
```

## Configuration

<!--
List every variable the programs read, except ones users shouldn't set, with the required
ones first and the defaults the image sets. Use "required" or "unset" when there's no
default. If there are too many for one table, put the rest in an "Other settings" section
after Permissions. Remove HEALTHCHECK_URL if the image has no health check.
-->

| Variable | Default | Description |
| --- | --- | --- |
| `APP_URL` | required | Public URL of the instance |
| `HEALTHCHECK_URL` | `http://127.0.0.1:8080/` | Address the health check requests |

## Permissions

<!-- Which user it can run as, what it has to be able to write to, and any other access. -->

It runs as any user, without any writable directory.

<!-- Sections only this image needs, such as Limitations or How it's built, go here. -->

## Updating

<!-- Say what the script updates and what the tag is. Add anything to update by hand. -->

[`scripts/update.sh`](../../scripts/update.sh) sets the App version in the
[Containerfile](Containerfile) to the latest release. A
[daily workflow](../../README.md#updates) opens a pull request with it. The image
is tagged with the version of App.
