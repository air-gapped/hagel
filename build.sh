#!/bin/sh
# Builds one program for Linux x86-64: build.sh PROGRAM [media]
# BLOOD_MUSL_SYSROOT must name a folder with musl's lib/ and include/.
set -eu
cd "$(dirname "$0")"
program=${1:-}
. ./scripts/program.sh
choose_program "$program"
[ "$#" -le 2 ] || { echo "usage: build.sh PROGRAM [media]" >&2; exit 2; }

build_bare() {
    bare_program=$1 workspace=${2:-.}
    entry=$(sed -n 's/^ *entry: "\([^"]*\)".*/\1/p' "$program/package.blood")
    [ -n "$entry" ] || { echo "build.sh: no entry in $program/package.blood" >&2; exit 1; }
    mkdir -p dist
    (cd "$workspace" && blood build "$entry" --release --target x86_64-linux-musl -o "$OLDPWD/$bare_program")
    grep -aq "this CPU lacks one of AVX2" "$bare_program" || {
        echo "build.sh: cpu.c is not in the program; see allow_ffi in $program/package.blood" >&2
        exit 1
    }
}

# shellcheck source=/dev/null
. "./$program/build.sh"
build_program "${2:-}"
