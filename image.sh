#!/bin/sh
# Builds hagel and its container image, and pushes nothing: image.sh [REGISTRY]
# The image's name stands on the "image:" line of deploy/1-hagel.yaml. REGISTRY goes in front of its last two parts.
set -eu
cd "$(dirname "$0")"
stop() { echo "image.sh: $*" >&2; exit 1; }
name=$(sed -n 's/^ *image: *\(.*\):[^:/]*$/\1/p' deploy/1-hagel.yaml)
version=$(sed -n 's/^ *version: "\([0-9]*\.[0-9]*\)\..*/\1/p' embeddinggemma-2/package.blood)
[ -n "$name" ] && [ -n "$version" ] || stop "no name in deploy/1-hagel.yaml or no version in embeddinggemma-2/package.blood"
case $name in *[!A-Za-z0-9._:/-]*) stop "the image: line of deploy/1-hagel.yaml must be plain NAME:TAG, no quotes and no digest" ;; esac
[ -z "${1:-}" ] || name=${1%/}/${name#"${name%/*/*}"/}
long=$version.$(date -u +%Y%m%d%H%M)
tags="$long $version latest"

changed=$(git status --porcelain --untracked-files=no)
[ -z "$changed" ] || stop "commit first, so that the image can be traced"
extra=$(git ls-files --others licenses) # ignored files too: all of licenses/ goes into the image
[ -z "$extra" ] || stop "not in git, but would go into the image: $extra"
revision=$(git rev-parse HEAD)
! podman image exists "$name:$long" || stop "$name:$long exists already"

./build.sh
set --
for tag in $tags; do set -- "$@" -t "$name:$tag"; done
podman build "$@" \
    --label "org.opencontainers.image.version=$long" \
    --label "org.opencontainers.image.revision=$revision" .
for tag in $tags; do echo "$name:$tag"; done
