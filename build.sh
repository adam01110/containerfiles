#!/usr/bin/env bash
# Build, check and optionally push one image: ./build.sh <image> [--push]
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

name=${1:?usage: ./build.sh <image> [--push]}
registry=${REGISTRY:-atcr.io/adam0.dev}
image=localhost/containerfiles/$name
version=$(sed -n 's/^ARG VERSION=//p' "images/$name/Containerfile" | head -n1)
: "${version:?images/$name/Containerfile has no ARG VERSION}"

podman build --tag "$image:$version" "images/$name"

# Every image has to be static, shell-free and non-root.
root=$(mktemp -d)
container=$(podman create "$image:$version")
trap 'podman rm "$container" >/dev/null; rm -rf "$root"' EXIT
podman export "$container" | tar -x -C "$root"

failed=0
while IFS= read -r -d '' file; do
	if headers=$(readelf --program-headers "$file" 2>/dev/null) && grep -q INTERP <<<"$headers"; then
		echo "dynamic binary: ${file#"$root"}" >&2
		failed=1
	fi
done < <(find "$root" -type f -perm /111 -print0)
for shell in "$root"/{bin,usr/bin}/{sh,bash,ash,busybox}; do
	if [[ -e $shell || -L $shell ]]; then
		echo "shell present: ${shell#"$root"}" >&2
		failed=1
	fi
done
user=$(podman image inspect --format '{{.Config.User}}' "$image:$version")
if [[ -z $user || $user =~ ^(0|root)(:|$) ]]; then
	echo "image runs as root" >&2
	failed=1
fi
((failed == 0)) || exit 1
echo "$image:$version is static, shell-free and non-root"

if [[ ${2:-} == --push ]]; then
	podman push "$image:$version" "docker://$registry/$name:$version"
	podman push "$image:$version" "docker://$registry/$name:latest"
fi
