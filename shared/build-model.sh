# shellcheck shell=sh
read_blood_constant() {
    constant=$1 source_file=$2
    # shellcheck disable=SC2154 # The caller sets program.
    sed -n "s/^const $constant: str = \"\(.*\)\"$/\1/p" "$program/$source_file"
}

has_sha256() {
    [ -f "$2" ] && printf '%s  %s\n' "$1" "$2" | sha256sum -c --status
}

huggingface_address() {
    printf '%s/%s\n' "$(sed -n 's|^\(https://huggingface.co/.*\)/tree/|\1/resolve/|p' "$program/MODEL" | head -n 1)" "$1"
}

print_size_as_u64_le() {
    size=$(stat -Lc %s "$1")
    for shift in 0 8 16 24 32 40 48 56; do
        printf '%b' "\\0$(printf '%03o' $((size >> shift & 255)))"
    done
}
