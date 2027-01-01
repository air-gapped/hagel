#!/bin/sh
# Makes the images of one program from nothing and tries them, as the workflow does, and pushes nothing: scripts/ci.sh PROGRAM [REGISTRY]
# For Ubuntu 24.04 or newer on x86-64 with git, curl, make, gcc, clang, lld and Podman.
set -eu
cd "$(dirname "$0")/.."
program=${1:-} registry=${2:-}
. ./scripts/program.sh
choose_program "$program"
media_binary='' tests_need_ffmpeg=''
# shellcheck source=/dev/null
. "./$program/build.sh"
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
skip_options='--skip-tag ffmpeg --skip-tag films'
if [ -n "$tests_need_ffmpeg" ]; then
    skip_options=
    step FFmpeg and films, for the tests only
    scripts/ffmpeg.sh
    debian=$(sed -n 's/^FROM \(.*\) AS build$/\1/p' Containerfile.ffmpeg)
    podman run --rm --security-opt label=disable -v "$PWD:/hagel" -w /hagel "$debian" sh -c '
        export DEBIAN_FRONTEND=noninteractive
        apt-get update -qq && apt-get install -y -qq --no-install-recommends ffmpeg >/dev/null
        scripts/films.sh make dist/films'
fi
step tests
# shellcheck disable=SC2086 # two words a tag, or none
BLOOD_JOBS=${BLOOD_JOBS-3} blood test --release $skip_options shared "$program" # The other programs' models are not here.
drop_on_throwaway_machine dist/ffmpeg-small dist/ffmpeg-all dist/films
[ "${HAGEL_THROWAWAY_MACHINE:-}" != yes ] || podman image prune --force >/dev/null # FFmpeg's layers
step image
./image.sh "$program" ${registry:+"$registry"}
scripts/try-image.sh "$program" "$(cat dist/image-id)"
if [ -n "$media_binary" ]; then
    step media image
    ./image.sh "$program" media ${registry:+"$registry"}
    scripts/try-image.sh "$program" media "$(cat dist/image-id)"
fi
step finished
