#!/bin/sh
# Builds a program and its image, and pushes nothing: image.sh PROGRAM [media] [REGISTRY]
set -eu
cd "$(dirname "$0")"
stop() { echo "image.sh: $*" >&2; exit 1; }
program=${1:-}
. ./scripts/program.sh
choose_program "$program"
shift
mode=
if [ "${1:-}" = media ]; then
    mode=media
    shift
fi
[ "$#" -le 1 ] || { echo "usage: image.sh PROGRAM [media] [REGISTRY]" >&2; exit 2; }
case ${1:-} in
""|localhost|*.*|*:*|*/*) ;;
*) stop "expected 'media' or a registry (localhost or a name with '.', ':' or '/')" ;;
esac
manifest=$program/deploy.yaml
package=$program/package.blood
name=$(sed -n 's/^ *image: *\(.*\):[^:/]*$/\1/p' "$manifest")
version=$(sed -n 's/^ *version: "\([0-9]*\.[0-9]*\)\..*/\1/p' "$package")
[ -n "$name" ] && [ -n "$version" ] || stop "no name in $manifest or no version in $package"
case $name in *[!A-Za-z0-9._:/-]*) stop "the image: line of $manifest must be plain NAME:TAG, no quotes and no digest" ;; esac
[ -z "${1:-}" ] || name=${1%/}/${name#"${name%/*/*}"/}
media_binary=
# shellcheck source=/dev/null
. "./$program/build.sh"
if [ "$mode" = media ]; then
    [ -n "$media_binary" ] || stop "$program has no media build"
    binary=$media_binary
elif [ -n "$media_binary" ]; then
    name=$name-text
fi
long=$version.$(date -u +%Y%m%d%H%M)
tags="$long $version latest"

changed=$(git status --porcelain --untracked-files=no)
[ -z "$changed" ] || stop "commit first, so that the image can be traced"
set -- "$program/LICENSE" "$program/MODEL"
for file in "$program/NOTICE" "$program/THIRD-PARTY.md"; do
    if [ -f "$file" ]; then set -- "$@" "$file"; fi
done
extra=$(git ls-files --others -- "$@") # Include ignored files too.
[ -z "$extra" ] || stop "not in git, but would go into the image: $extra"
revision=$(git rev-parse HEAD)
! podman image exists "$name:$long" || stop "$name:$long exists already"

./build.sh "$program" ${mode:+"$mode"}
licenses=$(mktemp -d dist/licenses.XXXXXXXX)
trap 'rm -rf "$licenses"' EXIT
cp "$@" "$licenses/"
set --
for tag in $tags; do set -- "$@" -t "$name:$tag"; done
podman build "$@" \
    --build-arg "PROGRAM=$program" \
    --build-arg "LICENSES=$licenses" \
    --build-arg "BINARY=$binary" \
    --label "org.opencontainers.image.version=$long" \
    --label "org.opencontainers.image.revision=$revision" .
for tag in $tags; do echo "$name:$tag"; done
