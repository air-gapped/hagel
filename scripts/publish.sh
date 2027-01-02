#!/bin/sh
# Publishes the draft that scripts/prepare.sh made of HAGEL_VERSION, and builds nothing: scripts/publish.sh
# It tries the images from the draft again, sends them, and opens the release page. The git tag comes then.
# Needs what scripts/may-release.sh needs, skopeo and jq. Log in with podman login first.
# REGISTRY_AUTH_FILE names the file with the login. Without it podman and skopeo can look in different places.
set -eu
cd "$(dirname "$0")/.."
. ./scripts/make-image.sh
stop() { echo "publish.sh: $*" >&2; exit 1; }
: "${HAGEL_VERSION:?the version of the draft}" "${REGISTRY_AUTH_FILE:?the file that podman login wrote}"
case $HAGEL_VERSION in *[!0-9.]*) stop "not a version of digits and dots: '$HAGEL_VERSION'" ;; esac
registry=ghcr.io/air-gapped/hagel
commit=$(git rev-parse HEAD)
commit_of_draft=$(gh api --paginate "repos/$GITHUB_REPOSITORY/releases" \
    --jq ".[] | select(.draft and .tag_name == \"v$HAGEL_VERSION\" and .author.login == \"github-actions[bot]\" and all(.assets[]; .uploader.login == \"github-actions[bot]\")) | .target_commitish")
[ -n "$commit_of_draft" ] || stop "there is no draft v$HAGEL_VERSION that the workflow alone has made"
# GitHub's signature names the commit that this runs on.
[ "$commit_of_draft" = "$commit" ] || stop "the draft is of $commit_of_draft, and this is $commit: prepare again"
scripts/may-release.sh >/dev/null
for tool in podman skopeo; do "$tool" login --get-login "${registry%%/*}" >/dev/null || stop "$tool is not logged in to ${registry%%/*}"; done

files=dist/release-files
rm -rf "$files"
mkdir -p "$files" dist/tried
fetch() {
    gh release download "v$HAGEL_VERSION" --repo "$GITHUB_REPOSITORY" --pattern "$1" --output "$files/$1" || stop "cannot fetch $1 from the draft. If it is not there, prepare again"
}
fetch images
fetch SHA256SUMS
for program in $published_programs; do
    file=$program-linux-x86_64.tar
    grep -qxF "$(sum_on_page "$file")  $file" "$files/SHA256SUMS" || stop "$file on the release page is not the one that was sent"
done
for program in $published_programs; do
    file=$program-image.tar image=$registry/$program:$HAGEL_VERSION
    fetch "$file"
    sum_and_file=$(cd "$files" && sha256sum "$file")
    grep -qF "$sum_and_file  " "$files/images" || stop "$file on the release page is not the one that was sent"
    podman load -q -i "$files/$file"
    rm "$files/$file"
    image_id=$(podman image inspect --format 'sha256:{{.Id}}' "$image")
    grep -qxF "$sum_and_file  $image_id" "$files/images" || stop "$file holds another image than the one that was tried"
    [ "$(labels_of "$image")" = "$HAGEL_VERSION $commit" ] || stop "the image of $program is not of $HAGEL_VERSION $commit"
    (
        read_recipe "$program"
        scripts/try-image.sh "$program" ${media_binary:+media} "$image"
    )
    echo "$image_id" >"dist/tried/$program"
done

for program in $published_programs; do
    podman push "$(cat "dist/tried/$program")" "docker://$registry/$program:$HAGEL_VERSION"
done
# Copied inside the registry, so that the three tags have one digest.
moving_tags="${HAGEL_VERSION%.*} latest"
for tag in $moving_tags; do
    for program in $published_programs; do
        skopeo copy --preserve-digests "docker://$registry/$program:$HAGEL_VERSION" "docker://$registry/$program:$tag"
    done
done

: >dist/published
gh release view "v$HAGEL_VERSION" --repo "$GITHUB_REPOSITORY" --json body --jq .body >dist/release-page.md
printf '\n| Program | Image | Digest |\n|---|---|---|\n' >>dist/release-page.md
for program in $published_programs; do
    digest=
    for tag in $HAGEL_VERSION $moving_tags; do
        skopeo inspect --raw "docker://$registry/$program:$tag" >dist/manifest.json
        [ "$(jq -r .config.digest dist/manifest.json)" = "$(cat "dist/tried/$program")" ] || stop "$program:$tag in the registry is not the image that was tried"
        digest_of_tag=$(sha256sum <dist/manifest.json | cut -d ' ' -f 1)
        [ "$digest_of_tag" = "${digest:=$digest_of_tag}" ] || stop "$program:$tag has another digest than $program:$HAGEL_VERSION"
    done
    echo "$digest  $registry/$program" >>dist/published
    echo "| $program | \`$registry/$program:$HAGEL_VERSION\` | \`sha256:$digest\` |" >>dist/release-page.md
done
cat "$files/SHA256SUMS" >>dist/published

# After this a new try needs a new draft, so it comes last.
for file in images $(cut -d ' ' -f 3 "$files/images"); do
    gh release delete-asset "v$HAGEL_VERSION" "$file" --repo "$GITHUB_REPOSITORY" --yes
done
files_on_page=$(gh release view "v$HAGEL_VERSION" --repo "$GITHUB_REPOSITORY" --json assets --jq '.assets[].name' | sort)
[ "$files_on_page" = "$({ echo SHA256SUMS; cut -d ' ' -f 3 "$files/SHA256SUMS"; } | sort)" ] || stop "the release page has other files than it should: $files_on_page"
gh release edit "v$HAGEL_VERSION" --repo "$GITHUB_REPOSITORY" --notes-file dist/release-page.md --draft=false ||
    [ "$(gh release view "v$HAGEL_VERSION" --repo "$GITHUB_REPOSITORY" --json isDraft --jq .isDraft)" = false ] || stop "the release page is still a draft"
