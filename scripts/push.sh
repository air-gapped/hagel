#!/bin/sh
# Pushes the images named below, and no other, that image.sh made here from the commit now checked out: scripts/push.sh
# Log in with podman login first.
set -eu
cd "$(dirname "$0")/.."
images=$(podman images --filter "label=org.opencontainers.image.revision=$(git rev-parse HEAD)" --format '{{.Repository}}:{{.Tag}}' |
    grep -E '^ghcr\.io/air-gapped/hagel/(embeddinggemma-2|lupe-multilingual-reranker-small|tinyasr):[0-9a-z]') ||
    { echo "push.sh: no image to send from this commit" >&2; exit 1; }
for image in $images; do podman push "$image"; done
