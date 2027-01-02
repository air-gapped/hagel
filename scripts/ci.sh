#!/bin/sh
# Makes the images of one program from nothing and tries them, as the workflow does, and pushes nothing: scripts/ci.sh PROGRAM [REGISTRY]
# For Ubuntu 24.04 or newer on x86-64 with git, curl, make, gcc, clang, lld and Podman.
set -eu
cd "$(dirname "$0")/.."
program=${1:-} registry=${2:-}
. ./scripts/make-image.sh
choose_program "$program"
read_recipe "$program"

fetch_tools_and_models
step check
blood check
lint_strictly
skip_options='--skip-tag release --skip-tag ffmpeg --skip-tag films' # The tests of the release scripts have a job of their own.
if [ -n "$tests_need_ffmpeg" ]; then
    skip_options='--skip-tag release'
    step FFmpeg and films, for the tests only
    scripts/ffmpeg.sh
    if [ ! -e dist/films ]; then
        debian=$(sed -n 's/^FROM \(.*\) AS build$/\1/p' Containerfile.ffmpeg)
        rm -rf dist/films.new
        podman run --rm --security-opt label=disable -v "$PWD:/hagel" -w /hagel "$debian" sh -c '
            export DEBIAN_FRONTEND=noninteractive
            apt-get update -qq && apt-get install -y -qq --no-install-recommends ffmpeg >/dev/null
            scripts/films.sh make dist/films.new'
        mv dist/films.new dist/films
    fi
fi
step tests
# shellcheck disable=SC2086 # two words a tag, or none
BLOOD_JOBS=${BLOOD_JOBS-3} blood test --release $skip_options shared "$program" # The other programs' models are not here.
[ "${HAGEL_THROWAWAY_MACHINE:-}" != yes ] || podman image prune --force >/dev/null # FFmpeg's layers
make_and_try_image ${registry:+"$registry"}
[ -z "$media_binary" ] || make_and_try_image media ${registry:+"$registry"}
step finished
