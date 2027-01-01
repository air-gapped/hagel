# shellcheck shell=sh

program_folders() {
    for recipe in */build.sh; do
        if [ -f "$recipe" ]; then printf '%s\n' "${recipe%/build.sh}"; fi
    done
}

# Only the workflow file says that its machine is thrown away. Everywhere else the files stay.
drop_on_throwaway_machine() { [ "${HAGEL_THROWAWAY_MACHINE:-}" != yes ] || rm -rf "$@"; }

download() {
    downloaded_file=$1
    shift
    for source_address in "$@"; do
        ! curl -fsSL --connect-timeout 20 --retry 5 --retry-all-errors -o "$downloaded_file" "$source_address" || return 0
    done
    return 1
}

# Advice and code that only tests use stop it too, though blood lint ends with 0 on both.
lint_strictly() {
    ! git grep -nE 'Env\.var\(|os\.env\(' -- '*.blood' ':!shared/log.blood' >&2 || { echo "read a setting with hagel.read_setting, which notes it for the start log" >&2; return 1; }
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
