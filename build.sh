#!/bin/sh
# Builds hagel for Linux x86-64 and puts the model last in the program file:
#   ./build.sh        text only: dist/hagel
#   ./build.sh media  text, pictures, sound and video: dist/hagel-media
# BLOOD_MUSL_SYSROOT must name a folder with musl's lib/ and include/.
set -eu
cd "$(dirname "$0")"
case ${1:-} in
"") out=dist/hagel media= ;;
media) out=dist/hagel-media media=models/mmproj-embeddinggemma-2-Q8_0.gguf ;;
*) echo "usage: build.sh [media]" >&2; exit 2 ;;
esac
model=models/embeddinggemma-2-Q8_0.gguf
check() { echo "$(sed -n "s/^const $1: str = \"\(.*\)\"$/\1/p" embeddinggemma-2/serve.blood)  $2" | sha256sum -c --quiet; }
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
blood build embeddinggemma_2.main --release --target x86_64-linux-musl -o dist/hagel-bare
grep -aq "this CPU lacks AVX2" dist/hagel-bare || { echo "build.sh: cpu.c is not in the program; see allow_ffi in embeddinggemma-2/package.blood" >&2; exit 1; }
cat dist/hagel-bare "$model" > "$out.new"
[ -z "$media" ] || cat "$media" >> "$out.new"
length "$model" >> "$out.new"
if [ -n "$media" ]; then
    length "$media" >> "$out.new"
    sed -n 's/^const MEDIA_MARK: str = "\(.*\)"$/\1/p' embeddinggemma-2/main.blood | tr -d '\n' >> "$out.new"
fi
chmod 755 "$out.new"
mv "$out.new" "$out"
ls -l dist/hagel-bare "$out"
