#!/bin/sh
# Publishes the images that scripts/release.sh has tried, then the git tag and the release page: scripts/push.sh
# Needs HAGEL_VERSION, what scripts/may-release.sh needs, skopeo and jq. Log in with podman login first.
# If it breaks, start the whole release again: that makes a new version and moves every tag to it.
set -eu
cd "$(dirname "$0")/.."
. ./scripts/program.sh
stop() { echo "push.sh: $*" >&2; exit 1; }
: "${HAGEL_VERSION:?the version that scripts/release.sh built}"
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
gh release create "v$HAGEL_VERSION" --repo "$GITHUB_REPOSITORY" --target "$commit" --title "$HAGEL_VERSION" --notes-file dist/release-page.md
