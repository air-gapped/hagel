# shellcheck shell=sh

program_folders() {
    for recipe in */build.sh; do
        if [ -f "$recipe" ]; then printf '%s\n' "${recipe%/build.sh}"; fi
    done
}

choose_program() {
    choices=$(program_folders)
    for choice in $choices; do
        if [ "$1" = "$choice" ]; then return 0; fi
    done
    printf '%s: expected PROGRAM. Available programs: %s\n' "${0##*/}" "$(printf '%s' "${choices:-none}" | tr '\n' ' ')" >&2
    exit 2
}
