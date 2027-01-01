# shellcheck shell=sh
# What scripts/ci.sh and scripts/release.sh do alike. They source it from the workspace root.
# shellcheck source=scripts/program.sh
. ./scripts/program.sh

step() { printf '\n== %s %s\n' "$(date -u +%H:%M:%S)" "$*"; }

read_recipe() {
    program=$1
    # shellcheck disable=SC2034 # the scripts read them
    media_binary='' tests_need_ffmpeg=''
    # shellcheck source=/dev/null
    . "./$program/build.sh"
}

fetch_tools_and_models() {
    step tools
    set_up=$(scripts/tools.sh)
    eval "$set_up"
    if grep -q '"tls.awslc"' "$program/package.blood" && [ ! -e dist/awslc-musl ]; then
        step AWS-LC
        scripts/awslc.sh
    fi
    step models
    scripts/models.sh "$program"
}

# make_and_try_image [media] [REGISTRY]
make_and_try_image() {
    mode=
    [ "${1:-}" != media ] || { mode=media; shift; }
    step "image of $program${mode:+, $mode}"
    ./image.sh "$program" ${mode:+"$mode"} "$@"
    scripts/try-image.sh "$program" ${mode:+"$mode"} "$(cat dist/image-id)"
}
