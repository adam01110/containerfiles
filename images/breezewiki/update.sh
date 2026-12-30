#!/usr/bin/env bash
# Pin the latest BreezeWiki commit and Racket release in the Containerfile.
set -Eeuo pipefail
shopt -s inherit_errexit
trap 'echo "update.sh: line $LINENO failed" >&2' ERR
cd "$(dirname "${BASH_SOURCE[0]}")"

breezewiki=https://gitdab.com/cadence/breezewiki
racket=https://github.com/racket/racket

# BreezeWiki has no releases, so the version is the date of the last commit.
clone=$(mktemp -d)
trap 'rm -rf "$clone"' EXIT
git clone --quiet --bare --depth 1 "$breezewiki" "$clone"
revision=$(git -C "$clone" rev-parse HEAD)
version=$(git -C "$clone" log -1 --format=%cd --date=format:%Y.%m.%d)
: "${version:?no date found for BreezeWiki $revision}"

# Prereleases have a fourth part or a suffix, so only shorter numeric tags count.
racket_version=$(git ls-remote --tags --refs "$racket" 'v*' |
  sed -nE 's|.*refs/tags/v([0-9]+\.[0-9]+(\.[0-9]+)?)$|\1|p' | sort -V | tail -n 1)
: "${racket_version:?no racket release found}"
racket_sha256=$(curl -fsSL "https://download.racket-lang.org/releases/$racket_version/installers/racket-minimal-$racket_version-src.tgz" |
  sha256sum | cut -d ' ' -f 1)
: "${racket_sha256:?no checksum found for racket $racket_version}"

sed -i -E \
  -e "s/^(ARG VERSION=).+/\1$version/" \
  -e "s/^(ARG REVISION=).+/\1$revision/" \
  -e "s/^(ARG RACKET_VERSION=).+/\1$racket_version/" \
  -e "s/^(ARG RACKET_SHA256=).+/\1$racket_sha256/" \
  Containerfile
echo "breezewiki $version ($revision), racket $racket_version"
