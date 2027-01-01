#!/bin/sh
# Puts the pinned Blood and musl in dist/tools, for Linux x86-64: scripts/tools.sh
# Needs curl, make and gcc. Prints the two lines that set them up in a shell.
set -eu
cd "$(dirname "$0")/.."
. ./scripts/program.sh
tools=$PWD/dist/tools
version=$(sed -n 's/^ *toolchain: "\(.*\)"/\1/p' workspace.blood)
blood=$tools/v$version
blood_version_of_sum=0.0.30
blood_sum=634709a5df3dcea0b6922ad6d48c426cfe92987f1457c4a13e678ab4915cf1ab
[ "$version" = "$blood_version_of_sum" ] || { echo "tools.sh: workspace.blood names Blood $version, and the sum here is that of $blood_version_of_sum: put in both from SHA256SUMS.txt of the release" >&2; exit 1; }
musl=$tools/musl
mkdir -p "$tools"

unpack() {
    sum=$1 folder=$2 tar_option=$3
    shift 3
    download "$folder.tar.gz" "$@"
    echo "$sum  $folder.tar.gz" | sha256sum -c --quiet || { echo "tools.sh: $source_address has another sum; see the sums in this script" >&2; exit 1; }
    rm -rf "$folder.new"
    mkdir "$folder.new"
    tar -xzf "$folder.tar.gz" -C "$folder.new" --no-same-owner ${tar_option:+"$tar_option"}
    rm "$folder.tar.gz"
}

if [ ! -d "$blood" ]; then
    unpack "$blood_sum" "$blood" "" \
        "https://github.com/anomalyco/blood/releases/download/v$version/blood-$version-linux-x86_64.tar.gz"
    mv "$blood.new" "$blood"
fi
if [ ! -d "$musl" ]; then
    unpack d585fd3b613c66151fc3249e8ed44f77020cb5e6c1e635a616d3f9f82460512a "$musl" --strip-components=1 \
        https://musl.libc.org/releases/musl-1.2.6.tar.gz https://sources.buildroot.net/musl/musl-1.2.6.tar.gz
    (cd "$musl.new" && ./configure --prefix="$musl.made" --disable-shared && make -j"$(nproc)" && make install) >"$tools/musl.log" 2>&1 ||
        { tail -n 20 "$tools/musl.log" >&2; exit 1; }
    cp "$musl.new/COPYRIGHT" "$musl.made/"
    rm -rf "$musl.new"
    mv "$musl.made" "$musl"
fi
echo "export PATH=$blood:\$PATH"
echo "export BLOOD_MUSL_SYSROOT=$musl"
