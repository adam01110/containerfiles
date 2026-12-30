# soundcloak

[soundcloak](https://git.maid.zone/stuff/soundcloak), an alternative frontend for
SoundCloud, published as `atcr.io/adam0.dev/soundcloak`.

## Running it

```yaml
services:
  soundcloak:
    image: atcr.io/adam0.dev/soundcloak:latest
    read_only: true
    ports:
      - "4664:4664"
    environment:
      PROXY_IMAGES: "true"
      PROXY_STREAMS: "true"
      RESTREAM: "true"
    healthcheck:
      test: ["CMD", "healthcheck"]
```

Without the first two variables, the browser loads images and audio directly from
SoundCloud. Without `RESTREAM`, songs can't be downloaded and most only play with
JavaScript.

## Configuration

| Variable | Default | Description |
| --- | --- | --- |
| `PROXY_IMAGES` | `false` | Load avatars and covers through the instance |
| `PROXY_STREAMS` | `false` | Load audio through the instance |
| `RESTREAM` | `false` | Turn on the player that works without JavaScript, and downloads |
| `RESTREAM_CACHE_CONTROL` | `max-age=252460800` | `Cache-Control` header of restreamed songs |
| `GET_WEB_PROFILES` | `true` | Show the links on user profiles |
| `DEFAULT_PREFERENCES` | unset | Default [preferences](https://git.maid.zone/stuff/soundcloak/src/branch/main/docs/PREFERENCES.md) of visitors, as a JSON object like `{"ShowAudio": true}` |
| `TRUSTED_PROXIES` | `[]` | JSON list of the addresses or ranges of reverse proxies whose `X-Forwarded-*` headers it uses |
| `TRUSTED_PROXY_CHECK` | `true` | `false` uses those headers from anyone |
| `INSTANCE_INFO` | `true` | Show the instance's settings at `/_/info` |
| `ENABLE_API` | `false` | Turn on the [API](https://git.maid.zone/stuff/soundcloak/src/branch/main/docs/API.md), which passes requests on to SoundCloud's |
| `HEALTHCHECK_URL` | `http://127.0.0.1:4664/` | Address the health check requests |

Lists are JSON, such as `["10.0.0.0/8"]`, and times are in seconds. If any value
can't be parsed, soundcloak logs a warning and ignores the variables after it, so
check the log after a change. [Other settings](#other-settings) lists the rest.

You can also use a
[JSON file](https://git.maid.zone/stuff/soundcloak/src/branch/main/docs/INSTANCE_GUIDE.md#configuration-guide)
instead of variables. Mount it and set `SOUNDCLOAK_CONFIG` to its path. It then
ignores every other variable except `HEALTHCHECK_URL`.

## Permissions

It runs as any user, without any writable directory. It has to be able to reach
SoundCloud when it starts, because it gets a client ID from there and exits if
that fails. Setting `CLIENT_ID` skips this.

## Other settings

| Variable | Default | Description |
| --- | --- | --- |
| `SOUNDCLOAK_CONFIG` | `FROM_ENV` | `FROM_ENV` reads the variables, and anything else is the path of a JSON file |
| `NETWORK` | `tcp4` | `tcp4`, `tcp6` or `unix`. The health check can't use a Unix socket |
| `ADDR` | `:4664` | Address and port it listens on, or the path of the socket |
| `UNIX_SOCKET_PERMS` | `0775` | Permissions of the socket |
| `PREFORK` | `false` | Run a process for each CPU, each with its own cache |
| `CLIENT_ID` | unset | SoundCloud client ID to use instead of getting one |
| `CLIENT_ID_TTL` | `14400` | How often to get a new client ID |
| `ACCOUNT_TOKENS` | `[]` | JSON list of SoundCloud account tokens, used in turn. A Go+ account gives 256 kbps audio |
| `USE_TOKENS_IN_API` | `false` | Also use the tokens for requests to the instance's API |
| `SOUNDCLOUD_API_PROXY` | unset | HTTP or SOCKS5 proxy for requests to SoundCloud's API and website, but not for images and audio |
| `USER_AGENT` | Firefox 150 on Linux | User agent for requests to SoundCloud |
| `SPOOF_TLS` | `true` | Make TLS connections to SoundCloud look like a browser's |
| `DIAL_DUAL_STACK` | `false` | Also connect over IPv6 |
| `USER_TTL` | `1200` | How long to cache users |
| `USER_CACHE_CLEAN_DELAY` | `300` | How often to remove expired users |
| `TRACK_TTL` | `1200` | How long to cache tracks |
| `TRACK_CACHE_CLEAN_DELAY` | `300` | How often to remove expired tracks |
| `PLAYLIST_TTL` | `1200` | How long to cache playlists |
| `PLAYLIST_CACHE_CLEAN_DELAY` | `300` | How often to remove expired playlists |
| `RECOMMENDED_INSTANCES` | `[]` | JSON list of the hosts of other instances to suggest on error pages |
| `FETCH_INSTANCES` | `false` | Also suggest instances from a public list |
| `FETCH_INSTANCES_FROM` | `https://maid.zone/soundcloak/instances.json` | Address of that list |
| `IGNORE_INSTANCES` | `[]` | JSON list of hosts to leave out of it |
| `INSTANCES_TTL` | `28800` | How often to get the list again |

If you change `ADDR`, change `HEALTHCHECK_URL` too.

## Limitations

- The stylesheets and scripts are built into the binary, so `EMBED_FILES` and
  custom files in `static/instance` don't work.
- `CODEGEN_CONFIG` does nothing, because it only applies while building.

## Updating

[`scripts/update.sh`](../../scripts/update.sh) sets the soundcloak commit and
[hls.js](https://github.com/video-dev/hls.js) version in the
[Containerfile](Containerfile) to the latest ones. A
[daily workflow](../../README.md#updates) opens a pull request with them.
soundcloak has no releases, so the image is tagged with the date of the commit.
