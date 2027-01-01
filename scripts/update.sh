#!/usr/bin/env bash
# Pin every base image to its current digest and every program to its latest version.
set -Eeuo pipefail
shopt -s inherit_errexit nullglob
trap 'echo "update.sh: line $LINENO failed" >&2' ERR
cd "$(dirname "${BASH_SOURCE[0]}")/.."

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

files=(healthcheck/Containerfile env-config/Containerfile images/*/Containerfile)

# Only registry images have a dot in the host, which skips localhost and stages.
bases=$(sed -nE 's/^FROM ([a-z0-9-]+\.[^ @]+).*/\1/p' "${files[@]}" | sort -u)
for base in $bases; do
  digest=$(skopeo inspect --no-tags --format '{{.Digest}}' "docker://$base")
  : "${digest:?no digest found for $base}"
  sed -i -E "s|^FROM ${base//./\\.}(@[^ ]+)?( .*)?$|FROM $base@$digest\2|" "${files[@]}"
  echo "$base $digest"
done

# Prereleases have a suffix or a fourth part, so only shorter numeric tags count.
latest() {
  git ls-remote --tags --refs "$1" |
    sed -nE 's|.*refs/tags/v?([0-9]+\.[0-9]+(\.[0-9]+)?)$|\1|p' | sort -V | tail -n 1
}

set_arg() {
  grep -q "^ARG $2=" "$1" || {
    echo "no ARG $2 in $1" >&2
    return 1
  }
  sed -i -E "s|^(ARG $2=).*|\1$3|" "$1"
}

for file in images/*/Containerfile; do
  image=$(basename "$(dirname "$file")")
  source=$(sed -nE 's/.*org\.opencontainers\.image\.source=([^ ]+).*/\1/p' "$file")
  : "${source:?no source label in $file}"

  if grep -qE -- '--branch "?v?[$]VERSION' "$file"; then
    version=$(latest "$source")
    : "${version:?no release found for $image}"
    # An annotated tag also lists the commit it points to, as ^{}, after the tag.
    revision=$(git ls-remote "$source" "refs/tags/$version" "refs/tags/$version^{}" \
      "refs/tags/v$version" "refs/tags/v$version^{}" | tail -n 1 | cut -f 1)
  else
    # Without a release to build, the version is the date of the last commit.
    git clone --quiet --bare --depth 1 "$source" "$tmp/$image"
    revision=$(git -C "$tmp/$image" rev-parse HEAD)
    version=$(git -C "$tmp/$image" log -1 --format=%cd --date=format:%Y.%m.%d)
  fi
  : "${version:?no version found for $image}"
  : "${revision:?no commit found for $image $version}"
  set_arg "$file" VERSION "$version"
  set_arg "$file" REVISION "$revision"
  echo "$image $version ($revision)"

  # Other programs name their repository in a "# releases:" comment above the version.
  names=$(sed -nE 's/^ARG ([A-Z0-9_]+)_VERSION=.*/\1/p' "$file")
  for name in $names; do
    repo=$(grep -B 1 "^ARG ${name}_VERSION=" "$file" | sed -nE 's/^# releases: ([^ ]+)$/\1/p')
    : "${repo:?no releases comment above ${name}_VERSION in $file}"
    url=$(sed -nE "s/^ADD --checksum=sha256:\\\$${name}_SHA256 ([^ ]+) .*/\1/p" "$file")
    : "${url:?no ADD with ${name}_SHA256 in $file}"
    version=$(latest "$repo")
    : "${version:?no release found for $name}"
    sha256=$(curl -fsSL "${url//"\$${name}_VERSION"/$version}" | sha256sum | cut -d ' ' -f 1)
    set_arg "$file" "${name}_VERSION" "$version"
    set_arg "$file" "${name}_SHA256" "$sha256"
    echo "$image: ${name,,} $version"
  done
done
