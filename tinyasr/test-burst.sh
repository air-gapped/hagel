#!/bin/sh
# Run after ./build.sh tinyasr with HAGEL_FFMPEG pointing at a sound build.
set -eu
: "${HAGEL_FFMPEG:?set the path of a static ffmpeg with sound}"
scratch=$(mktemp -d)
export HAGEL_LISTEN_PORT=${HAGEL_LISTEN_PORT:-18746}
HAGEL_LISTEN=127.0.0.1 BLOOD_THREADS=4 dist/tinyasr >"$scratch/log" 2>&1 &
server=$!
trap 'kill "$server" 2>/dev/null || true; rm -rf "$scratch"' EXIT
ffmpeg -v error -i tinyasr/speech/pt.flac -t 11 -c:a aac "$scratch/clip.m4a"
url=http://127.0.0.1:$HAGEL_LISTEN_PORT
curl -fsS --retry 5 --retry-connrefused "$url/health" >/dev/null
kill -0 "$server"
seq 16 | xargs -P16 -IXXX curl -sS -o "$scratch/XXX" -w '%{http_code}\n' \
    -F language=pt -F "file=@$scratch/clip.m4a" "$url/v1/audio/transcriptions" >"$scratch/status"
sort "$scratch/status" | uniq -c
test "$(grep -c '^200$' "$scratch/status")" = 16
