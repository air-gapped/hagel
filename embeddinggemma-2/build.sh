# shellcheck shell=sh
# Sourced from the workspace root with program set to this folder's name.
binary=hagel
media_binary=$binary-media

blood_string() {
    # shellcheck disable=SC2154 # The caller sets program.
    sed -n "s/^const $1: str = \"\(.*\)\"$/\1/p" "$program/$2"
}

model_file() {
    file=$(blood_string "$1" serve.blood)
    printf 'models/%s\n' "${file##*/}"
}

test_model=$(model_file MODEL_FILE)

check() {
    printf '%s  %s\n' "$(blood_string "$1" serve.blood)" "$2" | sha256sum -c --quiet
}

# A length in eight bytes, the lowest first.
length() {
    size=$(stat -c %s "$1")
    for shift in 0 8 16 24 32 40 48 56; do
        printf '%b' "\\0$(printf '%03o' $((size >> shift & 255)))"
    done
}

build_program() {
    out=dist/$binary
    media=
    case $1 in
    "") ;;
    media) out=dist/$media_binary; media=$(model_file MEDIA_FILE) ;;
    *) echo "usage: build.sh PROGRAM [media]" >&2; exit 2 ;;
    esac

    check MODEL_SHA256 "$test_model"
    [ -z "$media" ] || check MEDIA_SHA256 "$media"
    bare=dist/$binary-bare
    build_bare "$bare"
    cat "$bare" "$test_model" > "$out.new"
    [ -z "$media" ] || cat "$media" >> "$out.new"
    length "$test_model" >> "$out.new"
    if [ -n "$media" ]; then
        length "$media" >> "$out.new"
        printf '%s' "$(blood_string MEDIA_MARK main.blood)" >> "$out.new"
    fi
    chmod 755 "$out.new"
    mv "$out.new" "$out"
    ls -l "$bare" "$out"
}
