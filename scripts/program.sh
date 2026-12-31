# shellcheck shell=sh

program_folders() {
    for recipe in */build.sh; do
        if [ -f "$recipe" ]; then printf '%s\n' "${recipe%/build.sh}"; fi
    done
}

# Advice and code that only tests use stop it too, though blood lint ends with 0 on both.
lint_strictly() {
    lint_report=$(blood lint --dead --format=compact 2>&1) || :
    case $lint_report in
    "ok: 0 lint findings"*"total: 0 dead "*", 0 only tests use it "*) ;;
    *) printf '%s\n' "$lint_report" >&2; return 1 ;;
    esac
}

choose_program() {
    choices=$(program_folders)
    for choice in $choices; do
        if [ "$1" = "$choice" ]; then return 0; fi
    done
    printf '%s: expected PROGRAM. Available programs: %s\n' "${0##*/}" "$(printf '%s' "${choices:-none}" | tr '\n' ' ')" >&2
    exit 2
}
