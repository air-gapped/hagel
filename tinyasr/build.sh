# shellcheck shell=sh
binary=tinyasr
# shellcheck source=shared/build-model.sh
. ./shared/build-model.sh
test_model=models/$(blood_string MODEL_FILE serve.blood)
voice=models/silero_vad.onnx
finder=models/tinylid.bin

model_sum() {
    awk -v file="${1##*/}" -v RS='' '$1 == file && $(NF-1) == "SHA-256" { print $NF }' "$program/MODEL"
}

build_program() {
    [ -z "$1" ] || { echo "usage: build.sh $binary" >&2; exit 2; }
    if [ ! -f "$test_model" ]; then
        echo "build.sh: make $test_model first with the converter in tinyasr/converter (see tinyasr/converter/README.md)" >&2
        exit 1
    fi
    printf '%s  %s\n' "$(model_sum "$voice")" "$voice" | sha256sum -c --quiet
    printf '%s  %s\n' "$(model_sum "$finder")" "$finder" | sha256sum -c --quiet
    sum=$(model_sum "$test_model")
    printf '%s  %s\n' "$sum" "$test_model" | sha256sum -c --quiet
    bare=dist/$binary-bare
    out=dist/$binary
    build_bare "$bare"
    {
        cat "$bare"
        printf '%s' "$sum"
        cat "$finder"
        length "$finder"
        cat "$voice"
        length "$voice"
        cat "$test_model"
        length "$test_model"
    } > "$out.new"
    chmod 755 "$out.new"
    mv "$out.new" "$out"
    ls -l "$bare" "$out"
}
