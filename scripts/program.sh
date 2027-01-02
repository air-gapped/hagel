# shellcheck shell=sh

program_folders() {
    for recipe in */build.sh; do
        if [ -f "$recipe" ]; then printf '%s\n' "${recipe%/build.sh}"; fi
    done
}

# These go out in a release, in this order. The first needs the most disk while it is built.
# shellcheck disable=SC2034
published_programs="tinyasr lupe-multilingual-reranker-small embeddinggemma-2"

labels_of() { podman image inspect --format '{{index .Labels "org.opencontainers.image.version"}} {{index .Labels "org.opencontainers.image.revision"}}' "$1"; }

# GitHub does not promise a sum for a file on a draft.
sum_on_page() {
    sum=$(gh release view "v$HAGEL_VERSION" --repo "$GITHUB_REPOSITORY" --json assets --jq ".assets[] | select(.name == \"$1\") | .digest // \"\"")
    [ -n "$sum" ] || sum=$(gh release download "v$HAGEL_VERSION" --repo "$GITHUB_REPOSITORY" --pattern "$1" --output - | sha256sum | cut -d ' ' -f 1)
    echo "${sum#sha256:}"
}

# The first two parts of the version in package.blood. A release adds the date and the time: 0.1.202701312359
short_version_of() { sed -n 's/^ *version: "\([0-9]*\.[0-9]*\)\..*/\1/p' "$1/package.blood"; }

write_version() {
    version_file=$1/shared/version.blood version_of_build=$2
    version_in_git=$(sed -n 's/^pub const PROGRAM_VERSION: str = "\(.*\)"$/\1/p' "$version_file")
    case $version_of_build in *[!0-9.]* | '') echo "not a version of digits and dots: '$version_of_build'" >&2; return 1 ;; esac
    [ "${version_in_git%not-released}" != "$version_in_git" ] && [ "$(grep -cF "$version_in_git" "$version_file")" = 1 ] ||
        { echo "$version_file does not hold the text of an unreleased program once" >&2; return 1; }
    [ "${#version_of_build}" = "${#version_in_git}" ] || { echo "$version_of_build is not as long as $version_in_git" >&2; return 1; }
    sed -i "s/$version_in_git/$version_of_build/" "$version_file"
}

says_version() {
    asked_version=$1 metrics=$2 program_log=$3
    printf '%s\n' "$metrics" | grep '^hagel_info{' | grep -qF "version=\"$asked_version\"" &&
        printf '%s\n' "$program_log" | grep -F '"msg":"start"' | grep -qF "\"version\":\"$asked_version\""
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
