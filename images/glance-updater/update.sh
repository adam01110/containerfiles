#!/usr/bin/env bash
# Pin the latest stable webhook and git releases in the Containerfile.
set -Eeuo pipefail
shopt -s inherit_errexit
trap 'echo "update.sh: line $LINENO failed" >&2' ERR
cd "$(dirname "${BASH_SOURCE[0]}")"

webhook=https://github.com/adnanh/webhook
git=https://git.kernel.org/pub/scm/git/git.git
git_sums=https://www.kernel.org/pub/software/scm/git/sha256sums.asc

# Prereleases have a suffix, so only plain numeric tags count.
latest() {
  git ls-remote --tags --refs "$1" |
    sed -nE 's|.*refs/tags/v?([0-9]+(\.[0-9]+)+)$|\1|p' | sort -V | tail -n 1
}

version=$(latest "$webhook")
: "${version:?no webhook release found}"
# An annotated tag also lists the commit it points to, as ^{}, after the tag.
revision=$(git ls-remote "$webhook" "refs/tags/$version" "refs/tags/$version^{}" | tail -n 1 | cut -f 1)
: "${revision:?no commit found for webhook $version}"

git_version=$(latest "$git")
: "${git_version:?no git release found}"
git_sha256=$(curl -fsSL "$git_sums" | awk -v file="git-$git_version.tar.xz" '$2 == file { print $1 }')
: "${git_sha256:?no checksum found for git $git_version}"

sed -i -E \
  -e "s/^(ARG VERSION=).+/\1$version/" \
  -e "s/^(ARG REVISION=).+/\1$revision/" \
  -e "s/^(ARG GIT_VERSION=).+/\1$git_version/" \
  -e "s/^(ARG GIT_SHA256=).+/\1$git_sha256/" \
  Containerfile
echo "webhook $version ($revision), git $git_version"
