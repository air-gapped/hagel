#!/bin/sh
# Looks that an image holds no FFmpeg, starts it, asks it something and looks that it says the image's version: scripts/try-image.sh PROGRAM [media] IMAGE
set -eu
cd "$(dirname "$0")/.."
program=${1:-}
. ./scripts/program.sh
choose_program "$program"
mode=
if [ "${2:-}" = media ]; then
    mode=media
    shift
fi
[ "$#" -eq 2 ] || { echo "usage: try-image.sh PROGRAM [media] IMAGE" >&2; exit 2; }
# shellcheck source=/dev/null
. "./$program/build.sh"
scripts/holds-no-ffmpeg.sh "$2"
version=$(podman image inspect --format '{{index .Labels "org.opencontainers.image.version"}}' "$2")
case "$(podman image inspect --format '{{range .RepoTags}}{{.}} {{end}}' "$2")" in *":$version "*) ;; *) echo "try-image.sh: no tag of $2 is its version, $version" >&2; exit 1 ;; esac
container=$(podman run -d --read-only -p 127.0.0.1::8080 "$2")
trap 'podman rm -f -t 5 "$container" >/dev/null' EXIT
podman cp "$container:/licenses/hagel/LICENSE" - >/dev/null
address=http://$(podman port "$container" 8080)
if curl -fsS -o /dev/null --retry 30 --retry-delay 1 --retry-all-errors "$address/health" && answers_a_call "$address" "$mode" &&
    says_version "$version" "$(curl -fsS "$address/metrics")" "$(podman logs "$container" 2>&1)"; then
    echo "try-image.sh: $2 started, answered and says that it is $version"
else
    podman logs "$container" >&2
    echo "try-image.sh: $2 did not start, gave another answer than it should, or does not say that it is $version" >&2
    exit 1
fi
