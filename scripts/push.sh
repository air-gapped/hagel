#!/bin/sh
# Pushes the images that image.sh made here from the commit now checked out: scripts/push.sh
# Log in with podman login first.
set -eu
cd "$(dirname "$0")/.."
images=$(podman images --filter "label=org.opencontainers.image.revision=$(git rev-parse HEAD)" --format '{{.Repository}}:{{.Tag}}' | grep -v '^<none>') ||
    { echo "push.sh: no images from this commit" >&2; exit 1; }
for image in $images; do podman push "$image"; done
