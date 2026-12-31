#!/bin/sh
# Builds a program and its image, and pushes nothing: image.sh PROGRAM [media] [REGISTRY]
set -eu
cd "$(dirname "$0")"
stop() { echo "image.sh: $*" >&2; exit 1; }
# take_texts NAME FILE...: puts the licence texts of one part of the program under /licenses/NAME in the image.
take_texts() {
    part=$licenses/$1
    shift
    mkdir "$part"
    for text in "$@"; do
        [ -s "$text" ] || stop "the image must hold the licence text $text, and it is not there"
        cp "$text" "$part/"
    done
}
take_program_texts() { :; } # A program that links in more than Blood and musl has its own.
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

# The texts come from the toolchain, the C library and the libraries in use, so they fit the versions linked in.
# GCC's start files and libgcc ask for none: see GCC's runtime library exception.
other=$(awk -F'"' '/^ *url:/ && $2 != "https://github.com/anomalyco/blood.git" { print $2 }' package.lock)
[ -z "$other" ] || stop "Blood's licence does not cover these packages in package.lock: $other"
blood=$(blood --version | sed -n 's/^blood \([0-9.]*\).*/\1/p')
blood=$(dirname "$(readlink -f "$(command -v blood)")")/../v$blood
musl=${BLOOD_MUSL_SYSROOT:-}/COPYRIGHT
[ -f "$musl" ] || [ ! -f "${musl%/*}/usr/share/doc/musl-dev/copyright" ] || musl=${musl%/*}/usr/share/doc/musl-dev/copyright
mkdir -p dist
licenses=$(mktemp -d dist/licenses.XXXXXXXX)
trap 'rm -rf "$licenses"' EXIT
take_texts "$program" "$@"
take_texts blood "$blood/LICENSE" "$blood/THIRD-PARTY-NOTICES.md" "$blood/UNICODE-LICENSE.txt"
take_texts musl "$musl"

./build.sh "$program" ${mode:+"$mode"}
take_program_texts
set --
for tag in $tags; do set -- "$@" -t "$name:$tag"; done
podman build "$@" --iidfile "$PWD/dist/image-id" \
    --build-arg "LICENSES=$licenses" \
    --build-arg "BINARY=$binary" \
    --label "org.opencontainers.image.version=$long" \
    --label "org.opencontainers.image.revision=$revision" .
for tag in $tags; do echo "$name:$tag"; done
