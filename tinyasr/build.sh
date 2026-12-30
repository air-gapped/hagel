# shellcheck shell=sh
binary=tinyasr
# shellcheck source=shared/build-model.sh
. ./shared/build-model.sh
test_model=models/$(blood_string MODEL_FILE serve.blood)
voice=models/silero_vad.onnx

build_program() {
    [ -z "$1" ] || { echo "usage: build.sh $binary" >&2; exit 2; }
    if [ ! -f "$test_model" ]; then
        echo "build.sh: make $test_model first with the converter in tinyasr/converter (see tinyasr/converter/README.md)" >&2
        exit 1
    fi
    printf '%s  %s\n' f6f4407b41e05e277e7f5cfd9b9ae957b1dfe763c6076a934734c0b448e09b31 "$voice" | sha256sum -c --quiet
    sum=$(sha256sum "$test_model")
    bare=dist/$binary-bare
    out=dist/$binary
    build_bare "$bare"
    {
        cat "$bare"
        printf '%s' "${sum%% *}"
        cat "$voice"
        length "$voice"
        cat "$test_model"
        length "$test_model"
    } > "$out.new"
    chmod 755 "$out.new"
    mv "$out.new" "$out"
    ls -l "$bare" "$out"
}
