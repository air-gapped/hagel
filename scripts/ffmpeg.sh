#!/bin/sh
# Makes FFmpeg for the tests only: no image that we publish holds it. See scripts/holds-no-ffmpeg.sh.
# Remove dist/ffmpeg-small and dist/ffmpeg-all to make them again after a change of Containerfile.ffmpeg.
set -eu
cd "$(dirname "$0")/.."
make_ffmpeg() {
    ffmpeg=$1 kinds=$2
    [ ! -e "$ffmpeg" ] || return 0
    folder=$(mktemp -d "$ffmpeg.XXXXXXXX")
    podman build --target decoder --build-arg "KINDS=$kinds" --output "type=local,dest=$folder" -f Containerfile.ffmpeg scripts
    mv "$folder/ffmpeg" "$ffmpeg"
    rm -rf "$folder"
}
mkdir -p dist
make_ffmpeg dist/ffmpeg-small mp4
make_ffmpeg dist/ffmpeg-all all+sound
