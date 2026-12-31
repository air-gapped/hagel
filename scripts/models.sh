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

fetch_unless_there() {
    sum=$1 file=$2 address=$3
    ! has_sha256 "$sum" "$file" || return 0
    echo "models.sh: fetching $file"
    mkdir -p "${file%/*}"
    curl -fsSL --retry 3 -o "$file.new" "$address"
    case $address in *.gz)
        [ "${file%.gz}" != "$file" ] || { mv "$file.new" "$file.new.gz"; gunzip -f "$file.new.gz"; } ;;
    esac
    has_sha256 "$sum" "$file.new" || { echo "models.sh: $address has another sum than $program says" >&2; exit 1; }
    mv "$file.new" "$file"
}

model_sources | while read -r sum file address; do fetch_unless_there "$sum" "$file" "$address"; done
convert_model
echo "models.sh: the models of $program are there and right"
