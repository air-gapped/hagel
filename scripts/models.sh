#!/bin/sh
# Fetches the model files of a program into models/, checks their sums and converts them if needed: scripts/models.sh PROGRAM
# Files that are there already and right are left alone. Converting needs Blood.
set -eu
cd "$(dirname "$0")/.."
program=${1:-}
. ./scripts/program.sh
choose_program "$program"
convert_model() { :; }
# shellcheck source=/dev/null
. "./$program/build.sh"

# fetch SUM FILE ADDRESS: an address in .gz is unpacked, unless the file is to be one too.
fetch() {
    ! has_sha256 "$1" "$2" || return 0
    echo "models.sh: fetching $2"
    mkdir -p "${2%/*}"
    curl -fsSL --retry 3 -o "$2.new" "$3"
    case $3 in *.gz)
        [ "${2%.gz}" != "$2" ] || { mv "$2.new" "$2.new.gz"; gunzip -f "$2.new.gz"; } ;;
    esac
    has_sha256 "$1" "$2.new" || { echo "models.sh: $3 has another sum than $program says" >&2; exit 1; }
    mv "$2.new" "$2"
}

model_sources | while read -r sum file address; do fetch "$sum" "$file" "$address"; done
convert_model
echo "models.sh: the models of $program are there and right"
