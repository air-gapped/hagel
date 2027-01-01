#!/bin/sh
# Stops if an image holds FFmpeg, which is for the tests only: scripts/holds-no-ffmpeg.sh IMAGE
# It reads the file names in every layer, and every file for the names of FFmpeg's libraries.
set -eu
stop() { echo "holds-no-ffmpeg.sh: $*" >&2; exit 1; }
layers=$(podman image inspect --format '{{.GraphDriver.Data.UpperDir}}:{{.GraphDriver.Data.LowerDir}}' "$1" | tr ':' '\n' | grep '^/') || stop "no layers of $1 to look into"
# shellcheck disable=SC2016,SC2086 # the inner shell reads $@, a folder for each layer
found=$(podman unshare sh -euc '
    [ -n "$(find "$@" -name hagel -type f)" ]
    find "$@" -iname "*ffmpeg*" -o -iname "*ffprobe*"
    grep -rlaE "libav(codec|format|util|filter|device)|libsw(scale|resample)" "$@" || [ "$?" -eq 1 ]
' sh $layers) || stop "cannot look into all of $1"
[ -z "$found" ] || stop "$1 holds FFmpeg: $found"
