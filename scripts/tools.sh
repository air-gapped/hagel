#!/bin/sh
# Puts the pinned Blood and musl in dist/tools, for Linux x86-64: scripts/tools.sh
# Needs curl, make and gcc. Prints the two lines that set them up in a shell.
set -eu
cd "$(dirname "$0")/.."
tools=$PWD/dist/tools
version=$(sed -n 's/^ *toolchain: "\(.*\)"/\1/p' workspace.blood)
blood=$tools/v$version
musl=$tools/musl
mkdir -p "$tools"

unpack() {
    sum=$1 address=$2 folder=$3 tar_option=${4:-}
    curl -fsSL --retry 3 -o "$folder.tar.gz" "$address"
    echo "$sum  $folder.tar.gz" | sha256sum -c --quiet || { echo "tools.sh: $address has another sum; see the sums in this script" >&2; exit 1; }
    rm -rf "$folder.new"
    mkdir "$folder.new"
    tar -xzf "$folder.tar.gz" -C "$folder.new" --no-same-owner ${tar_option:+"$tar_option"}
    rm "$folder.tar.gz"
}

if [ ! -d "$blood" ]; then
    unpack 6722f48ec0407017595c0539682077132385607710f1657e3766884a6483365b \
        "https://github.com/anomalyco/blood/releases/download/v$version/blood-$version-linux-x86_64.tar.gz" "$blood"
    mv "$blood.new" "$blood"
fi
if [ ! -d "$musl" ]; then
    unpack d585fd3b613c66151fc3249e8ed44f77020cb5e6c1e635a616d3f9f82460512a \
        https://musl.libc.org/releases/musl-1.2.6.tar.gz "$musl" --strip-components=1
    (cd "$musl.new" && ./configure --prefix="$musl.made" --disable-shared && make -j"$(nproc)" && make install) >"$tools/musl.log" 2>&1 ||
        { tail -n 20 "$tools/musl.log" >&2; exit 1; }
    cp "$musl.new/COPYRIGHT" "$musl.made/"
    rm -rf "$musl.new"
    mv "$musl.made" "$musl"
fi
echo "export PATH=$blood:\$PATH"
echo "export BLOOD_MUSL_SYSROOT=$musl"
