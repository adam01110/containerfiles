#!/usr/bin/env bash
# Pin every base image to its current digest and run each image's own update.sh.
set -Eeuo pipefail
shopt -s inherit_errexit nullglob
trap 'echo "update.sh: line $LINENO failed" >&2' ERR
cd "$(dirname "${BASH_SOURCE[0]}")/.."

files=(healthcheck/Containerfile images/*/Containerfile)

# Only registry images have a dot in the host, which skips localhost and stages.
bases=$(sed -nE 's/^FROM ([a-z0-9-]+\.[^ @]+).*/\1/p' "${files[@]}" | sort -u)
for base in $bases; do
  digest=$(skopeo inspect --no-tags --format '{{.Digest}}' "docker://$base")
  : "${digest:?no digest found for $base}"
  sed -i -E "s|^FROM ${base//./\\.}(@[^ ]+)?( .*)?$|FROM $base@$digest\2|" "${files[@]}"
  echo "$base $digest"
done

for script in images/*/update.sh; do
  "$script"
done
