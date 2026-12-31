# shellcheck shell=sh
blood_string() {
    # shellcheck disable=SC2154 # The caller sets program.
    sed -n "s/^const $1: str = \"\(.*\)\"$/\1/p" "$program/$2"
}

# has_sum SUM FILE
has_sum() {
    [ -f "$2" ] && printf '%s  %s\n' "$1" "$2" | sha256sum -c --status
}

# The address of a file at the first Hugging Face revision that the program's MODEL names.
at_revision() {
    printf '%s/%s\n' "$(sed -n 's|^\(https://huggingface.co/.*\)/tree/|\1/resolve/|p' "$program/MODEL" | head -n 1)" "$1"
}

# A length in eight bytes, the lowest first.
length() {
    size=$(stat -Lc %s "$1")
    for shift in 0 8 16 24 32 40 48 56; do
        printf '%b' "\\0$(printf '%03o' $((size >> shift & 255)))"
    done
}
