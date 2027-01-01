#!/bin/sh
# Builds a program and its image, and pushes nothing: image.sh PROGRAM [media] [REGISTRY]
# The program and its image say the version in HAGEL_VERSION. Without it the version is made from package.blood and the time.
set -eu
cd "$(dirname "$0")"
stop() { echo "image.sh: $*" >&2; exit 1; }
take_texts() {
    folder=$licenses/$1
    shift
    mkdir "$folder"
    for text in "$@"; do
        [ -s "$text" ] || stop "the image must hold the licence text $text, and it is not there"
        cp "$text" "$folder/"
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
image=$(sed -n 's/^ *image: *\(.*\):[^:/]*$/\1/p' "$manifest")
short_version=$(short_version_of "$program")
[ -n "$image" ] && [ -n "$short_version" ] || stop "no name in $manifest or no version in $package"
case $image in *[!A-Za-z0-9._:/-]*) stop "the image: line of $manifest must be plain NAME:TAG, no quotes and no digest" ;; esac
[ -z "${1:-}" ] || image=${1%/}/${image#"${image%/*/*}"/}
media_binary=
# shellcheck source=/dev/null
. "./$program/build.sh"
if [ "$mode" = media ]; then
    [ -n "$media_binary" ] || stop "$program has no media build"
    binary=$media_binary
elif [ -n "$media_binary" ]; then
    image=$image-text
fi
long_version=${HAGEL_VERSION:-$short_version.$(date -u +%Y%m%d%H%M)}
[ "${long_version#"$short_version".}" != "$long_version" ] || stop "version $long_version does not begin with $short_version, as $package does"
export HAGEL_VERSION="$long_version"
tags="$long_version $short_version latest"

uncommitted=$(git status --porcelain --untracked-files=no)
[ -z "$uncommitted" ] || stop "commit first, so that the image can be traced"
set -- "$program/LICENSE" "$program/MODEL"
for file in "$program/NOTICE" "$program/THIRD-PARTY.md"; do
    if [ -f "$file" ]; then set -- "$@" "$file"; fi
done
not_in_git=$(git ls-files --others -- LICENSE "$@") # Include ignored files too.
[ -z "$not_in_git" ] || stop "not in git, but would go into the image: $not_in_git"
revision=$(git rev-parse HEAD)
! podman image exists "$image:$long_version" || stop "$image:$long_version exists already"

# The texts come from the toolchain, the C library and the libraries in use, so they fit the versions linked in.
# GCC's start files and libgcc ask for none: see GCC's runtime library exception.
foreign_packages=$(awk -F'"' '/^ *url:/ && $2 != "https://github.com/anomalyco/blood.git" { print $2 }' package.lock)
[ -z "$foreign_packages" ] || stop "Blood's licence does not cover these packages in package.lock: $foreign_packages"
blood_version=$(blood --version | sed -n 's/^blood \([0-9.]*\).*/\1/p')
blood_folder=$(dirname "$(readlink -f "$(command -v blood)")")/../v$blood_version
musl_licence=${BLOOD_MUSL_SYSROOT:-}/COPYRIGHT
[ -f "$musl_licence" ] || [ ! -f "${musl_licence%/*}/usr/share/doc/musl-dev/copyright" ] || musl_licence=${musl_licence%/*}/usr/share/doc/musl-dev/copyright
mkdir -p dist
licenses=$(mktemp -d dist/licenses.XXXXXXXX)
trap 'rm -rf "$licenses"' EXIT
take_texts "$program" "$@"
take_texts hagel LICENSE
take_texts blood "$blood_folder/LICENSE" "$blood_folder/THIRD-PARTY-NOTICES.md" "$blood_folder/UNICODE-LICENSE.txt"
take_texts musl "$musl_licence"

./build.sh "$program" ${mode:+"$mode"}
take_program_texts
[ "$binary" != "${media_binary:-$binary}" ] || drop_on_throwaway_machine models # This was the last build that reads them.
set --
for tag in $tags; do set -- "$@" -t "$image:$tag"; done
podman build "$@" --iidfile "$PWD/dist/image-id" \
    --build-arg "LICENSES=$licenses" \
    --build-arg "BINARY=$binary" \
    --label "org.opencontainers.image.source=https://github.com/air-gapped/hagel" \
    --label "org.opencontainers.image.version=$long_version" \
    --label "org.opencontainers.image.revision=$revision" .
drop_on_throwaway_machine "dist/$binary"
for tag in $tags; do echo "$image:$tag"; done
