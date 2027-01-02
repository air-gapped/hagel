#!/bin/sh
# Says what the tests of each program, and of the release scripts, depend on. What has passed need not be tested again until that changes.
#   scripts/content.sh sum PROGRAM|release    a sum over those files in the commit that is checked out
#   scripts/content.sh changed OLD NEW        the programs, and "release", that have other files in the commit or tree NEW than in OLD
# For a program every file in git counts that is not left out here, so a file that nobody thought of counts too.
set -eu
cd "$(dirname "$0")/.."
. ./scripts/program.sh
release_only='scripts/(may-release|release|prepare|publish|draft|content)\.sh|shared/release_tests\.blood|\.github/.*'
pages='docs/.*|[^/]*\.md|[^/]*/README\.md|scripts/hooks\.sh'
read_by_release_tests="$release_only|scripts/.*|(build|image)\.sh|shared/version\.blood|[^/]*/package\.blood|workspace\.blood"
read_by_all='embeddinggemma-2/tests/(films|sound)/' # shared/sound.blood, tinyasr and scripts/films.sh read them.

sum_of() {
    part=$1 files=$(git ls-tree -r --full-tree "$2")
    if [ "$part" = release ]; then
        files=$(echo "$files" | grep -E "	($read_by_release_tests)$")
    else
        other_programs=$(program_folders | grep -vxF "$part" | paste -sd '|' -)
        files=$(echo "$files" | grep -vE "	($release_only|$pages)$" |
            awk -F '\t' -v others="^($other_programs)/" -v read_by_all="^$read_by_all" '$2 !~ others || $2 ~ read_by_all')
    fi
    [ -n "$files" ] || { echo "content.sh: no files for $part in $2" >&2; return 1; }
    echo "$files" | git hash-object --stdin
}

case $#:${1:-} in
2:sum)
    [ "$2" = release ] || choose_program "$2"
    sum_of "$2" HEAD ;;
3:changed)
    for part in $(program_folders) release; do
        old_sum=$(sum_of "$part" "$2")
        new_sum=$(sum_of "$part" "$3")
        [ "$old_sum" = "$new_sum" ] || echo "$part"
    done ;;
*) echo "usage: content.sh sum PROGRAM|release, or content.sh changed OLD NEW" >&2; exit 2 ;;
esac
