# shellcheck shell=sh
blood_string() {
    # shellcheck disable=SC2154 # The caller sets program.
    sed -n "s/^const $1: str = \"\(.*\)\"$/\1/p" "$program/$2"
}

# A length in eight bytes, the lowest first.
length() {
    size=$(stat -Lc %s "$1")
    for shift in 0 8 16 24 32 40 48 56; do
        printf '%b' "\\0$(printf '%03o' $((size >> shift & 255)))"
    done
}
