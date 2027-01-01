#!/bin/sh
# Pushes the images named below, and no other, that image.sh made here from the commit now checked out: scripts/push.sh TAG
# TAG is the tag of the release, v and the version in package.blood: v0.1.0. Log in with podman login first.
set -eu
cd "$(dirname "$0")/.."
for program in embeddinggemma-2 lupe-multilingual-reranker-small tinyasr; do
    version=$(sed -n 's/^ *version: "\(.*\)".*/\1/p' "$program/package.blood")
    [ "${1:-}" = "v$version" ] || { echo "push.sh: the tag '${1:-}' is not v$version, the version in $program/package.blood" >&2; exit 1; }
done
images=$(podman images --filter "label=org.opencontainers.image.revision=$(git rev-parse HEAD)" --format '{{.Repository}}:{{.Tag}}' |
    grep -E '^ghcr\.io/air-gapped/hagel/(embeddinggemma-2|lupe-multilingual-reranker-small|tinyasr):[0-9a-z]') ||
    { echo "push.sh: no image to send from this commit" >&2; exit 1; }
for image in $images; do scripts/holds-no-ffmpeg.sh "$image"; done
for image in $images; do podman push "$image"; done
