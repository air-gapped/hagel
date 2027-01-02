#!/bin/sh
# Builds and tries the image of every program that we publish, and pushes nothing: scripts/release.sh
# HAGEL_VERSION is their version. The id of each image that answered is then in dist/tried, for scripts/prepare.sh.
# GitHub takes no file of 2 GB on a release page, so a program that comes near that stops it here.
# It runs no tests. scripts/may-release.sh asks GitHub whether this commit has passed them.
set -eu
cd "$(dirname "$0")/.."
. ./scripts/make-image.sh
: "${HAGEL_VERSION:?scripts/may-release.sh prints one}"
rm -rf dist/tried
mkdir -p dist/tried
for program in $published_programs; do
    (
        read_recipe "$program"
        fetch_tools_and_models
        make_and_try_image ${media_binary:+media}
        image_bytes=$(podman image inspect --format '{{.Size}}' "$(cat dist/image-id)")
        [ "$image_bytes" -lt 1950000000 ] || { echo "release.sh: $program has $image_bytes bytes, too many for a file on a release page" >&2; exit 1; }
        cp dist/image-id "dist/tried/$program"
    )
done
step finished
