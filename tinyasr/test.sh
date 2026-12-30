#!/bin/sh
# Exercise a built server with the local recordings. Needs curl, jq and ffmpeg.
set -eu
cd "$(dirname "$0")/.."
port=${HAGEL_LISTEN_PORT:-18537}
base=http://127.0.0.1:$port
url=$base/v1/audio/transcriptions
tmp=$(mktemp -d)
HAGEL_LISTEN_PORT=$port dist/tinyasr >"$tmp/log" 2>&1 &
pid=$!
trap 'kill "$pid" 2>/dev/null || :; wait "$pid" || :; rm -rf "$tmp"' EXIT
curl -fs --retry 5 --retry-connrefused "$base/health" >/dev/null
kill -0 "$pid"

check() {
    file=known/recordings/$1/$(head -1 "known/recordings/$1/list.tsv" | cut -f1)
    post() { curl -fsS "$url" -F "file=@$file" -F model=tinyasr -F "language=$lang" "$@"; }
    lang=$2
    text=$(post | jq -er '.text')
    printf '%s\n' "$text" | grep -F "$3"
    post -F response_format=verbose_json -F 'timestamp_granularities[]=word' |
        jq -e --arg text "$text" --arg lang "$1" '
            .text == $text and .language == $lang and (.segments | length > 0) and
            (.words | length > 1) and (.duration as $d |
            all(.words[]; .word != "" and 0 <= .start and .start <= .end and .end <= $d))' >/dev/null
    post -F response_format=srt >"$tmp/cues"
    grep -q '^00:00:.* --> 00:00:' "$tmp/cues"
    grep -Fq "$3" "$tmp/cues"
}

check sv sv-SE stenar
file=known/recordings/sv/10038003841559301831.wav
post | jq -e '.text | startswith("De andra nomineringarna")' >/dev/null
check en EN communication
check zh zh 告别
case $text in *' '*) exit 1 ;; esac
status=$(curl -sS -o "$tmp/error" -w '%{http_code}' "$url" -F "file=@$file")
test "$status" = 400
jq -e '.error.param == "language" and (.error.message | contains("zh-Hant") and contains("sv"))' "$tmp/error" >/dev/null

# Leave while a long recording is being transcribed. The next long call must get the worker back.
ffmpeg -v error -stream_loop -1 -i "$file" -t 600 -threads 1 "$tmp/long.flac"
curl -s --max-time 0.5 "$url" -F "file=@$tmp/long.flac" -F language=zh && exit 1
test "$?" = 28
post --max-time 5 | jq -e --arg text "$text" '.text == $text' >/dev/null
grep -q '"status":499' "$tmp/log"
