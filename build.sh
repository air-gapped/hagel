#!/bin/sh
# Builds one program for Linux x86-64: build.sh PROGRAM [media]
# BLOOD_MUSL_SYSROOT must name a folder with musl's lib/ and include/.
# HAGEL_VERSION is what the program says that it is, such as 0.1.202701312359. Without it the program says that it is not released.
set -eu
cd "$(dirname "$0")"
program=${1:-}
. ./scripts/program.sh
choose_program "$program"
[ "$#" -le 2 ] || { echo "usage: build.sh PROGRAM [media]" >&2; exit 2; }

lay_out_source() {
    rm -rf "$1"
    mkdir -p "$1"
    git ls-files -- '*.blood' '*.c' package.lock >"$1/files"
    tar -cf "$1/source.tar" -T "$1/files"
    tar -xf "$1/source.tar" -C "$1"
}

build_bare() {
    bare_program=$1 workspace=${2:-}
    entry=$(sed -n 's/^ *entry: "\([^"]*\)".*/\1/p' "$program/package.blood")
    [ -n "$entry" ] || { echo "build.sh: no entry in $program/package.blood" >&2; exit 1; }
    mkdir -p dist
    if [ -n "${HAGEL_VERSION:-}" ]; then
        [ -n "$workspace" ] || { workspace=dist/source; lay_out_source "$workspace"; }
        write_version "$workspace" "$HAGEL_VERSION"
    fi
    (cd "${workspace:-.}" && blood build "$entry" --release --target x86_64-linux-musl -o "$OLDPWD/$bare_program")
    grep -aq "this CPU lacks one of AVX2" "$bare_program" || {
        echo "build.sh: cpu.c is not in the program; see allow_ffi in $program/package.blood" >&2
        exit 1
    }
}

# shellcheck source=/dev/null
. "./$program/build.sh"
build_program "${2:-}"
