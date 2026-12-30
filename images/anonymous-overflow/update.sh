#!/usr/bin/env bash
# Pin the latest AnonymousOverflow commit in the Containerfile.
set -Eeuo pipefail
shopt -s inherit_errexit
trap 'echo "update.sh: line $LINENO failed" >&2' ERR
cd "$(dirname "${BASH_SOURCE[0]}")"

# The fork has no releases, so the version is the date of the last commit.
clone=$(mktemp -d)
trap 'rm -rf "$clone"' EXIT
git clone --quiet --bare --depth 1 https://git.canine.tools/canine.tools/anonymous_overflow "$clone"
revision=$(git -C "$clone" rev-parse HEAD)
version=$(git -C "$clone" log -1 --format=%cd --date=format:%Y.%m.%d)
: "${version:?no date found for AnonymousOverflow $revision}"

sed -i -E \
  -e "s/^(ARG VERSION=).+/\1$version/" \
  -e "s/^(ARG REVISION=).+/\1$revision/" \
  Containerfile
echo "anonymous-overflow $version ($revision)"
