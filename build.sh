#!/bin/sh
# Builds hagel for Linux x86-64 and puts the model last in the program file: dist/hagel-embeddinggemma2
# BLOOD_MUSL_SYSROOT must name a folder with musl's lib/ and include/.
set -eu
cd "$(dirname "$0")"
model=models/embeddinggemma-2-Q8_0.gguf
sum=$(sed -n 's/^const MODEL_SHA256: str = "\(.*\)"$/\1/p' serve.blood)
echo "$sum  $model" | sha256sum -c --quiet
mkdir -p dist
blood build --release --target x86_64-linux-musl -o dist/hagel
out=dist/hagel-embeddinggemma2
size=$(stat -c %s "$model")
cat dist/hagel "$model" > "$out.new"
# the length in eight bytes, the lowest first
for shift in 0 8 16 24 32 40 48 56; do
    printf "\\$(printf %03o $((size >> shift & 255)))"
done >> "$out.new"
chmod 755 "$out.new"
mv "$out.new" "$out"
ls -l dist/hagel "$out"
