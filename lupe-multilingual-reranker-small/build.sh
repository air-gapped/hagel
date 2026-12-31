# shellcheck shell=sh
# Sourced from the workspace root with program set to this folder's name.
binary=lupe-multilingual-reranker-small
# shellcheck source=shared/build-model.sh
. ./shared/build-model.sh
test_model=models/$(blood_string MODEL_FILE serve.blood)

# For scripts/models.sh, a line for each file: SUM FILE ADDRESS
model_sources() {
    ! has_sum "$(blood_string MODEL_SHA256 serve.blood)" "$test_model" || return 0
    echo "$(blood_string SOURCE_MODEL_SHA256 converter/main.blood) models/fetched/lupe/model.safetensors $(at_revision model.safetensors)"
    echo "$(blood_string SOURCE_TOKENIZER_SHA256 converter/main.blood) models/fetched/lupe/tokenizer.json $(at_revision tokenizer.json)"
}

convert_model() {
    sum=$(blood_string MODEL_SHA256 serve.blood)
    ! has_sum "$sum" "$test_model" || return 0
    mkdir -p dist
    (out=$PWD/dist/lupe-converter && cd "$program/converter" && blood build --release -o "$out")
    dist/lupe-converter models/fetched/lupe "$test_model.new"
    has_sum "$sum" "$test_model.new" || { echo "models.sh: the converter gave another sum than serve.blood says" >&2; exit 1; }
    mv "$test_model.new" "$test_model"
    rm -r models/fetched/lupe
}

build_program() {
    [ -z "$1" ] || { echo "usage: build.sh $binary" >&2; exit 2; }
    if [ ! -f "$test_model" ]; then
        echo "build.sh: no $test_model; run scripts/models.sh $binary to make it" >&2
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
