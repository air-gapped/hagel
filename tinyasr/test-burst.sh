#!/bin/sh
# Run after ./build.sh tinyasr with HAGEL_FFMPEG pointing at a sound build.
set -eu
: "${HAGEL_FFMPEG:?set the path of a static ffmpeg with sound}"
dir=$(mktemp -d)
export HAGEL_LISTEN_PORT=${HAGEL_LISTEN_PORT:-18746}
HAGEL_LISTEN=127.0.0.1 BLOOD_THREADS=4 dist/tinyasr >"$dir/log" 2>&1 &
server=$!
trap 'kill "$server" 2>/dev/null || true; rm -rf "$dir"' EXIT
ffmpeg -v error -i known/recordings/en/1043394666292127188.wav -t 11 -c:a aac "$dir/clip.m4a"
url=http://127.0.0.1:$HAGEL_LISTEN_PORT
curl -fsS --retry 5 --retry-connrefused "$url/health" >/dev/null
kill -0 "$server"
seq 16 | xargs -P16 -IXXX curl -sS -o "$dir/XXX" -w '%{http_code}\n' \
    -F language=en -F "file=@$dir/clip.m4a" "$url/v1/audio/transcriptions" >"$dir/status"
sort "$dir/status" | uniq -c
test "$(grep -c '^200$' "$dir/status")" = 16
