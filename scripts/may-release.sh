#!/bin/sh
# Stops unless the commit that is checked out may be released. Prints the version, and nothing else, and writes what is new to dist/release-page.md.
# Only reads from GitHub, with gh. Takes GITHUB_REF and GITHUB_REPOSITORY from the workflow, and HAGEL_VERSION once it is made.
set -eu
cd "$(dirname "$0")/.."
. ./scripts/program.sh
stop() { echo "may-release.sh: $*" >&2; exit 1; }
text_of_next_release() { awk '/^## / { headings++; is_next = headings == 1 && $0 == "## Next release"; next } is_next'; }

[ "${GITHUB_REF:-}" = refs/heads/main ] || stop "only main is released, not '${GITHUB_REF:-}'"
commit=$(git rev-parse HEAD)
short_version=
for program in $published_programs; do
    [ "$(short_version_of "$program")" = "${short_version:=$(short_version_of "$program")}" ] || stop "the programs do not have the same version in package.blood"
done
version=${HAGEL_VERSION:-$short_version.$(date -u +%Y%m%d%H%M)}
[ "${version#"$short_version".}" != "$version" ] || stop "version $version does not begin with $short_version, as package.blood does"

from_github=repos/$GITHUB_REPOSITORY
run=$(gh api "$from_github/actions/workflows/images.yml/runs?head_sha=$commit&branch=main&event=push&per_page=1" \
    --jq '.workflow_runs[0] // {} | "\(.head_sha) \(.status) \(.conclusion)"')
case $run in
"$commit completed success") ;;
"$commit completed "*) stop "the tests of this commit on main did not pass: ${run##* }" ;;
"$commit "*) stop "the tests of this commit on main have not ended" ;;
*) stop "a push to main has not started the tests of this commit" ;;
esac
# GitHub lets no workflow tag a commit whose workflow files differ from those on main.
workflows_on_main=$(gh api "$from_github/contents/.github?ref=main" --jq '.[] | select(.name == "workflows") | .sha')
[ "$workflows_on_main" = "$(git rev-parse HEAD:.github/workflows)" ] || stop "main has other workflow files than this commit: release the newest commit"
[ "$(gh api "$from_github/git/matching-refs/tags/v$version" --jq length)" = 0 ] || stop "the tag v$version is there already"

mkdir -p dist
text_of_next_release <CHANGELOG.md >dist/release-page.md
grep -q '[^[:space:]]' dist/release-page.md || stop "CHANGELOG.md does not begin with a part called Next release that says something"
newest_release=$(gh release list --repo "$GITHUB_REPOSITORY" --exclude-drafts --limit 1 --json tagName --jq '.[].tagName')
if [ -n "$newest_release" ]; then
    compared=$(gh api "$from_github/compare/$newest_release...$commit" --jq .status)
    [ "$compared" = ahead ] || stop "this commit is not newer than the release $newest_release: $compared"
    gh api "$from_github/contents/CHANGELOG.md?ref=$newest_release" -H 'Accept: application/vnd.github.raw' >dist/released-changes.md
    ! text_of_next_release <dist/released-changes.md | cmp -s - dist/release-page.md || stop "CHANGELOG.md says the same as at the release $newest_release"
fi
echo "$version"
