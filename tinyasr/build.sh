# shellcheck shell=sh
binary=tinyasr
tests_need_ffmpeg=yes
# shellcheck source=shared/build-model.sh
. ./shared/build-model.sh
test_model=models/$(read_blood_constant MODEL_FILE serve.blood)
voice_model=models/silero_vad.onnx
language_model=models/tinylid.bin

model_sum() {
    awk -v file="${1##*/}" -v RS='' '$1 == file && $(NF-1) == "SHA-256" { print $NF }' "$program/MODEL"
}

# For scripts/models.sh, a line for each file: SUM FILE ADDRESS
model_sources() {
    echo "$(model_sum "$language_model") $language_model $(huggingface_address models/tinylid.bin.gz)"
    echo "$(model_sum "$voice_model") $voice_model $(sed -n 's|^https://github.com/\(.*\)/blob/|https://raw.githubusercontent.com/\1/|p' "$program/MODEL")"
    has_sha256 "$(model_sum "$test_model")" "$test_model" || while read -r sum name; do
        echo "$sum models/fetched/tinyasr/$name $(huggingface_address "models/$name")"
    done <"$program/recognizers.sha256"
}

convert_model() {
    sum=$(model_sum "$test_model")
    ! has_sha256 "$sum" "$test_model" || return 0
    mkdir -p dist
    blood build tinyasr_converter.main --release -o dist/tinyasr-converter
    gunzip -f models/fetched/tinyasr/*.gz
    dist/tinyasr-converter models/fetched/tinyasr >"$test_model.new"
    has_sha256 "$sum" "$test_model.new" || { echo "models.sh: the converter gave another sum than MODEL says" >&2; exit 1; }
    mv "$test_model.new" "$test_model"
    rm -r models/fetched/tinyasr
}

# For scripts/try-image.sh
answers_a_call() {
    reply=$(curl -fsS "$1/v1/audio/transcriptions" -F file=@tinyasr/speech/sv.wav) || return 1
    case $reply in '{"text":"De andra nomineringarna '*) ;; *) echo "$reply" >&2; return 1 ;; esac
}

build_program() {
    [ -z "$1" ] || { echo "usage: build.sh $binary" >&2; exit 2; }
    if [ ! -f "$test_model" ]; then
        echo "build.sh: no $test_model; run scripts/models.sh tinyasr to make it" >&2
        exit 1
    fi
    printf '%s  %s\n' "$(model_sum "$voice_model")" "$voice_model" | sha256sum -c --quiet
    printf '%s  %s\n' "$(model_sum "$language_model")" "$language_model" | sha256sum -c --quiet
    sum=$(model_sum "$test_model")
    printf '%s  %s\n' "$sum" "$test_model" | sha256sum -c --quiet
    bare=dist/$binary-bare
    out=dist/$binary
    build_bare "$bare"
    {
        cat "$bare"
        printf '%s' "$sum"
        cat "$language_model"
        print_size_as_u64_le "$language_model"
        cat "$voice_model"
        print_size_as_u64_le "$voice_model"
        cat "$test_model"
        print_size_as_u64_le "$test_model"
    } > "$out.new"
    chmod 755 "$out.new"
    mv "$out.new" "$out"
    ls -l "$bare" "$out"
}
