#!/bin/sh
# Puts what scripts/release.sh has tried on a draft of a release page: scripts/prepare.sh
# The programs go there as tar files for everybody, and the images for scripts/publish.sh. Only those who may write to the repository see a draft.
# Needs HAGEL_VERSION and what scripts/may-release.sh needs. If it breaks, start the whole release again: that makes a new version.
set -eu
cd "$(dirname "$0")/.."
. ./scripts/program.sh
stop() { echo "prepare.sh: $*" >&2; exit 1; }
: "${HAGEL_VERSION:?the version that scripts/release.sh built}"
registry=ghcr.io/air-gapped/hagel
scripts/may-release.sh >/dev/null
commit=$(git rev-parse HEAD)
for program in $published_programs; do
    [ -s "dist/tried/$program" ] || stop "no image of $program has been tried"
    image_id=$(cat "dist/tried/$program")
    labels=$(labels_of "$image_id")
    [ "$labels" = "$HAGEL_VERSION $commit" ] || stop "the image of $program is of $labels, not of $HAGEL_VERSION $commit"
    scripts/holds-no-ffmpeg.sh "$image_id"
done

older_drafts=$(gh api --paginate "repos/$GITHUB_REPOSITORY/releases" \
    --jq ".[] | select(.draft and .author.login == \"github-actions[bot]\" and .target_commitish == \"$commit\") | .id")
for draft in $older_drafts; do gh api -X DELETE "repos/$GITHUB_REPOSITORY/releases/$draft"; done
gh release create "v$HAGEL_VERSION" --repo "$GITHUB_REPOSITORY" --draft --target "$commit" --title "$HAGEL_VERSION" --notes-file dist/release-page.md

files=dist/release-files
rm -rf "$files"
mkdir -p "$files"
upload_and_delete() {
    (cd "$files" && sha256sum "$1") >>dist/uploaded
    gh release upload "v$HAGEL_VERSION" "$files/$1" --repo "$GITHUB_REPOSITORY"
    rm "$files/$1"
}
: >dist/uploaded
# The time of the version and no name of a user, so that the same image gives the same file.
version_time=$(echo "${HAGEL_VERSION##*.}" | sed 's/^\(.\{8\}\)\(..\)\(..\)$/\1 \2:\3 UTC/')
for program in $published_programs; do
    folder=$program-linux-x86_64
    mkdir "$files/$folder"
    container=$(podman create "$(cat "dist/tried/$program")")
    podman cp "$container:/licenses" "$files/$folder/licenses"
    podman cp "$container:/hagel" "$files/$folder/$program"
    podman rm "$container" >/dev/null
    chmod 755 "$files/$folder/$program"
    tar -cf "$files/$folder.tar" --format=ustar --sort=name --owner=0 --group=0 --numeric-owner --mode=u=rwX,go=rX --mtime="$version_time" -C "$files" "$folder"
    rm -r "${files:?}/$folder"
    upload_and_delete "$folder.tar"
done
cp dist/uploaded "$files/SHA256SUMS"
upload_and_delete SHA256SUMS
: >dist/images
for program in $published_programs; do
    podman save -q --format oci-archive -o "$files/$program-image.tar" "$registry/$program:$HAGEL_VERSION"
    upload_and_delete "$program-image.tar"
    echo "$(tail -n 1 dist/uploaded)  $(cat "dist/tried/$program")" >>dist/images
done
cp dist/images "$files/images"
upload_and_delete images
for file in $(cut -d ' ' -f 3 dist/uploaded); do
    grep -qxF "$(sum_on_page "$file")  $file" dist/uploaded || stop "$file on the release page is not the one that was sent"
done
echo "The release page is a draft. Look at it, then publish it: gh workflow run images.yml -f publish=$HAGEL_VERSION"
