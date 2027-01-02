# shellcheck shell=sh
# What scripts/prepare.sh and scripts/publish.sh do alike.
# shellcheck disable=SC2034
registry=ghcr.io/air-gapped/hagel

labels_of() { podman image inspect --format '{{index .Labels "org.opencontainers.image.version"}} {{index .Labels "org.opencontainers.image.revision"}}' "$1"; }

# GitHub does not promise a sum for a file on a draft.
sum_on_page() {
    sum=$(gh release view "v$HAGEL_VERSION" --repo "$GITHUB_REPOSITORY" --json assets --jq ".assets[] | select(.name == \"$1\") | .digest // \"\"")
    [ -n "$sum" ] || sum=$(gh release download "v$HAGEL_VERSION" --repo "$GITHUB_REPOSITORY" --pattern "$1" --output - | sha256sum | cut -d ' ' -f 1)
    echo "${sum#sha256:}"
}
