#!/usr/bin/env bash
# Build, check and optionally push one image: ./scripts/build.sh <image> [--push]
# CONTAINER_ENGINE=docker uses Docker instead of Podman.
# BUILD_CACHE=<directory> keeps Docker's layers there between builds.
set -Eeuo pipefail
shopt -s inherit_errexit
trap 'echo "build.sh: line $LINENO failed" >&2' ERR
cd "$(dirname "${BASH_SOURCE[0]}")/.."

usage() {
  echo "usage: ./scripts/build.sh <image> [--push]" >&2
  exit 2
}
(($# == 1 || $# == 2)) || usage
[[ $# == 1 || $2 == --push ]] || usage
name=$1
[[ -f images/$name/Containerfile ]] || usage
engine=${CONTAINER_ENGINE:-podman}
for tool in "$engine" readelf; do
  command -v "$tool" >/dev/null || {
    echo "build.sh: $tool is not installed" >&2
    exit 1
  }
done
if [[ -n ${BUILD_CACHE:-} && $engine != docker ]]; then
  echo "build.sh: BUILD_CACHE needs CONTAINER_ENGINE=docker" >&2
  exit 1
fi
registry=${REGISTRY:-atcr.io/adam0.dev}
image=localhost/containerfiles/$name
version=$(sed -n '/^ARG VERSION=/{s///p;q}' "images/$name/Containerfile")
: "${version:?images/$name/Containerfile has no ARG VERSION}"

# Usage: build <cache name> <build arguments>...
build() {
  local cache=${BUILD_CACHE:-}/$1 flags=()
  shift
  if [[ -z ${BUILD_CACHE:-} ]]; then
    "$engine" build "$@"
    return
  fi
  [[ ! -f $cache/index.json ]] || flags+=(--cache-from "type=local,src=$cache")
  # Docker never removes old layers from a cache, so write a new one each time.
  rm -rf "$cache.new"
  "$engine" build "${flags[@]}" --cache-to "type=local,dest=$cache.new,mode=max" "$@"
  rm -rf "$cache"
  mv "$cache.new" "$cache"
}

# Docker does not look for a Containerfile by itself.
for shared in healthcheck env-config; do
  build "$shared" --file "$shared/Containerfile" \
    --tag "localhost/containerfiles/$shared:1" "$shared"
done
build "$name" --file "images/$name/Containerfile" \
  --tag "$image:$version" "images/$name"

# Every image has to be static, shell-free and non-root.
root=$(mktemp -d)
container=
cleanup() {
  [[ -z $container ]] || "$engine" rm "$container" >/dev/null
  rm -rf "$root"
}
trap cleanup EXIT
container=$("$engine" create "$image:$version")
"$engine" export "$container" | tar -x -C "$root"

failed=0
# The wait below checks find's exit status.
# shellcheck disable=SC2312
while IFS= read -r -d '' file; do
  if headers=$(readelf --program-headers "$file" 2>/dev/null) && grep -q INTERP <<<"$headers"; then
    echo "dynamic binary: ${file#"$root"}" >&2
    failed=1
  fi
done < <(find "$root" -type f -perm /111 -print0)
wait "$!" # Fails if find did.
for shell in "$root"/{bin,usr/bin}/{sh,bash,ash,busybox}; do
  if [[ -e $shell || -L $shell ]]; then
    echo "shell present: ${shell#"$root"}" >&2
    failed=1
  fi
done
user=$("$engine" image inspect --format '{{.Config.User}}' "$image:$version")
if [[ -z $user || $user =~ ^(0|root)(:|$) ]]; then
  echo "image runs as root" >&2
  failed=1
fi
((failed == 0)) || exit 1
echo "$image:$version is static, shell-free and non-root"

if [[ ${2:-} == --push ]]; then
  for tag in "$version" latest; do
    "$engine" tag "$image:$version" "$registry/$name:$tag"
    # ATCR can reject a push because the service token it cached has just expired. A new
    # push gets a new token.
    for attempt in 1 2 3; do
      "$engine" push "$registry/$name:$tag" && break
      ((attempt < 3)) || exit 1
      echo "build.sh: push of $name:$tag failed, retrying" >&2
      sleep 15
    done
  done
fi
