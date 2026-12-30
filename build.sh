#!/bin/sh
# Builds hagel for Linux x86-64 and puts the model last in the program file:
#   ./build.sh        text only: dist/hagel
#   ./build.sh media  text and pictures: dist/hagel-media
# BLOOD_MUSL_SYSROOT must name a folder with musl's lib/ and include/.
set -eu
cd "$(dirname "$0")"
case ${1:-} in
"") out=dist/hagel media= ;;
media) out=dist/hagel-media media=models/mmproj-embeddinggemma-2-Q8_0.gguf ;;
*) echo "usage: build.sh [media]" >&2; exit 2 ;;
esac
model=models/embeddinggemma-2-Q8_0.gguf
check() { echo "$(sed -n "s/^const $1: str = \"\(.*\)\"$/\1/p" serve.blood)  $2" | sha256sum -c --quiet; }
# a length in eight bytes, the lowest first
length() {
    size=$(stat -c %s "$1")
    for shift in 0 8 16 24 32 40 48 56; do
        printf "\\$(printf %03o $((size >> shift & 255)))"
    done
}
check MODEL_SHA256 "$model"
[ -z "$media" ] || check MEDIA_SHA256 "$media"
mkdir -p dist
blood build --release --target x86_64-linux-musl -o dist/hagel-bare
cat dist/hagel-bare "$model" > "$out.new"
[ -z "$media" ] || cat "$media" >> "$out.new"
length "$model" >> "$out.new"
if [ -n "$media" ]; then
    length "$media" >> "$out.new"
    sed -n 's/^const MEDIA_MARK: str = "\(.*\)"$/\1/p' main.blood | tr -d '\n' >> "$out.new"
fi
chmod 755 "$out.new"
mv "$out.new" "$out"
ls -l dist/hagel-bare "$out"
