#!/usr/bin/env bash
# Print a commit message for the uncommitted changes that update.sh made.
set -Eeuo pipefail
shopt -s inherit_errexit
trap 'echo "describe-update.sh: line $LINENO failed" >&2' ERR
cd "$(dirname "${BASH_SOURCE[0]}")/.."

git diff --unified=0 -- healthcheck env-config images | awk '
  /^--- / { next }
  /^\+\+\+ / { n = split($2, path, "/"); image = path[n - 1]; next }

  # VERSION is the image itself, and GIT_VERSION is git.
  /^[-+]ARG ([A-Z0-9]+_)*VERSION=/ {
    split($2, arg, "=")
    name = arg[1] == "VERSION" ? image : tolower(arg[1])
    sub(/_version$/, "", name)
    if (/^-/) { old[name] = arg[2]; next }
    if (seen[name, arg[2]]++) next
    programs = programs "- " name ": " old[name] " → " arg[2] "\n"
  }

  /^[-+]FROM / {
    split($2, base, "@sha256:")
    digest = substr(base[2], 1, 12)
    if (/^-/) { old[base[1]] = digest; next }
    if (seen[base[1]]++) next
    bases = bases "- `" base[1] "`: " (old[base[1]] ? "`" old[base[1]] "`" : "unpinned") " → `" digest "`\n"
  }

  END {
    print "Update images"
    if (programs) printf "\nPrograms:\n\n%s", programs
    if (bases) printf "\nBase images:\n\n%s", bases
  }
'
