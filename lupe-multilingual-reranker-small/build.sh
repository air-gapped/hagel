# shellcheck shell=sh
# Sourced from the workspace root with program set to this folder's name.
binary=lupe-multilingual-reranker-small
# shellcheck source=shared/build-model.sh
. ./shared/build-model.sh
test_model=models/$(blood_string MODEL_FILE serve.blood)

build_program() {
    [ -z "$1" ] || { echo "usage: build.sh $binary" >&2; exit 2; }
    if [ ! -f "$test_model" ]; then
        echo "build.sh: make $test_model first: see $binary/converter/README.md" >&2
        exit 1
    fi
    printf '%s  %s\n' "$(blood_string MODEL_SHA256 serve.blood)" "$test_model" | sha256sum -c --quiet
    bare=dist/$binary-bare
    out=dist/$binary
    build_bare "$bare"
    cat "$bare" "$test_model" > "$out.new"
    length "$test_model" >> "$out.new"
    chmod 755 "$out.new"
    mv "$out.new" "$out"
    ls -l "$bare" "$out"
}
