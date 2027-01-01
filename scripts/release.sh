#!/bin/sh
# Builds and tries the image of every program that we publish, and pushes nothing: scripts/release.sh
# HAGEL_VERSION is their version. The id of each image that answered is then in dist/tried, for scripts/push.sh.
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
        cp dist/image-id "dist/tried/$program"
    )
done
step finished
