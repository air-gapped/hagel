#!/bin/sh
# Publishes the images that scripts/release.sh has tried, then the programs in them as files on a release page, and the git tag: scripts/push.sh
# Needs HAGEL_VERSION, what scripts/may-release.sh needs, skopeo and jq. Log in with podman login first.
# REGISTRY_AUTH_FILE names the file with the login. Without it podman and skopeo can look in different places.
# If it breaks, start the whole release again: that makes a new version and moves every tag to it.
set -eu
cd "$(dirname "$0")/.."
. ./scripts/program.sh
stop() { echo "push.sh: $*" >&2; exit 1; }
: "${HAGEL_VERSION:?the version that scripts/release.sh built}" "${REGISTRY_AUTH_FILE:?the file that podman login wrote}"
registry=ghcr.io/air-gapped/hagel
scripts/may-release.sh >/dev/null
commit=$(git rev-parse HEAD)
for program in $published_programs; do
    [ -s "dist/tried/$program" ] || stop "no image of $program has been tried"
    image_id=$(cat "dist/tried/$program")
    labels=$(podman image inspect --format '{{index .Labels "org.opencontainers.image.version"}} {{index .Labels "org.opencontainers.image.revision"}}' "$image_id")
    [ "$labels" = "$HAGEL_VERSION $commit" ] || stop "the image of $program is of $labels, not of $HAGEL_VERSION $commit"
    scripts/holds-no-ffmpeg.sh "$image_id"
done
for tool in podman skopeo; do "$tool" login --get-login "${registry%%/*}" >/dev/null || stop "$tool is not logged in to ${registry%%/*}"; done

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
printf '\n%s\n' "The files below are the same programs without a container, for Linux on x86-64. Make one runnable first, then start it: \`chmod +x tinyasr-linux-x86_64\`, then \`./tinyasr-linux-x86_64\`. It listens on 127.0.0.1:8080." >>dist/release-page.md

# The page is a draft until every file is there. The git tag comes when it is opened.
made_by_a_broken_run=$(gh api --paginate "repos/$GITHUB_REPOSITORY/releases" \
    --jq ".[] | select(.draft and .author.login == \"github-actions[bot]\" and .target_commitish == \"$commit\") | .id")
for draft in $made_by_a_broken_run; do gh api -X DELETE "repos/$GITHUB_REPOSITORY/releases/$draft"; done
gh release create "v$HAGEL_VERSION" --repo "$GITHUB_REPOSITORY" --draft --target "$commit" --title "$HAGEL_VERSION" --notes-file dist/release-page.md

files=dist/release-files
rm -rf "$files"
mkdir -p "$files/licenses"
upload_and_delete() {
    (cd "$files" && sha256sum "$1") >>dist/uploaded
    gh release upload "v$HAGEL_VERSION" "$files/$1" --repo "$GITHUB_REPOSITORY"
    rm "$files/$1"
}
: >dist/uploaded
for program in $published_programs; do
    container=$(podman create "$(cat "dist/tried/$program")")
    podman cp "$container:/licenses" "$files/licenses/$program"
    podman cp "$container:/hagel" "$files/$program-linux-x86_64"
    podman rm "$container" >/dev/null
    upload_and_delete "$program-linux-x86_64"
done
tar -czf "$files/licenses.tar.gz" -C "$files" licenses
upload_and_delete licenses.tar.gz
cp dist/uploaded "$files/SHA256SUMS"
cat dist/uploaded >>dist/published
upload_and_delete SHA256SUMS
for file in $(cut -d ' ' -f 3 dist/uploaded); do
    sum_on_page=$(gh release view "v$HAGEL_VERSION" --repo "$GITHUB_REPOSITORY" --json assets --jq ".assets[] | select(.name == \"$file\") | .digest // \"\"")
    # GitHub does not promise a sum for a file on a draft.
    [ -n "$sum_on_page" ] || sum_on_page=sha256:$(gh release download "v$HAGEL_VERSION" --repo "$GITHUB_REPOSITORY" --pattern "$file" --output - | sha256sum | cut -d ' ' -f 1)
    grep -qxF "${sum_on_page#sha256:}  $file" dist/uploaded || stop "$file on the release page is not the one that was sent"
done
gh release edit "v$HAGEL_VERSION" --repo "$GITHUB_REPOSITORY" --draft=false ||
    [ "$(gh release view "v$HAGEL_VERSION" --repo "$GITHUB_REPOSITORY" --json isDraft --jq .isDraft)" = false ] || stop "the release page is still a draft"
