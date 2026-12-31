#!/bin/sh
# Makes the images of one program from nothing and tries them, as the workflow does, and pushes nothing: scripts/ci.sh PROGRAM [REGISTRY]
# For Ubuntu 24.04 or newer on x86-64 with git, curl, make, gcc, clang, lld and Podman.
set -eu
cd "$(dirname "$0")/.."
program=${1:-} registry=${2:-}
. ./scripts/program.sh
choose_program "$program"
step() { printf '\n== %s %s\n' "$(date -u +%H:%M:%S)" "$*"; }

step tools
set_up=$(scripts/tools.sh)
eval "$set_up"
if grep -q '"tls.awslc"' "$program/package.blood" && [ ! -e dist/awslc-musl ]; then
    step AWS-LC
    scripts/awslc.sh
fi
step models
scripts/models.sh "$program"
step check
blood check
lint_strictly
step ffmpeg and films for the tests
scripts/ffmpeg.sh
debian=$(sed -n 's/^FROM \(.*\) AS build$/\1/p' Containerfile.ffmpeg)
podman run --rm --security-opt label=disable -v "$PWD:/hagel" -w /hagel "$debian" sh -c '
    export DEBIAN_FRONTEND=noninteractive
    apt-get update -qq && apt-get install -y -qq --no-install-recommends ffmpeg >/dev/null
    scripts/films.sh make dist/films'
step tests
BLOOD_JOBS=${BLOOD_JOBS-3} blood test --release shared "$program" # The other programs' models are not here.
media_binary=
# shellcheck source=/dev/null
. "./$program/build.sh"
step image
./image.sh "$program" ${registry:+"$registry"}
scripts/try-image.sh "$program" "$(cat dist/image-id)"
if [ -n "$media_binary" ]; then
    step media image
    ./image.sh "$program" media ${registry:+"$registry"}
    scripts/try-image.sh "$program" media "$(cat dist/image-id)"
fi
step finished
