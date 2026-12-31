# shellcheck shell=sh
# Sourced from the workspace root with program set to this folder's name.
binary=hagel
media_binary=$binary-media
library=dist/awslc-musl

take_program_texts() { take_texts aws-lc "$library/licenses/NOTICE.aws-lc" "$library/licenses/LICENSE.aws-lc"; }

# shellcheck source=shared/build-model.sh
. ./shared/build-model.sh
model_file() {
    file=$(read_blood_constant "$1" serve.blood)
    printf 'models/%s\n' "${file##*/}"
}

test_model=$(model_file MODEL_FILE)

# For scripts/models.sh, a line for each file: SUM FILE ADDRESS
model_sources() {
    for name in MODEL MEDIA_MODEL; do
        file=$(model_file "${name}_FILE")
        echo "$(read_blood_constant "${name}_SHA256" serve.blood) $file $(huggingface_address "${file##*/}")"
    done
}

check() {
    printf '%s  %s\n' "$(read_blood_constant "$1" serve.blood)" "$2" | sha256sum -c --quiet
}

# Blood's tls.awslc has no library for musl, refuses to build without one, and may not be replaced under its own name.
# So lay out a workspace where a copy of the locked package, called tls_awslc, uses the one from scripts/awslc.sh.
# The rest is the code the tests run.
lay_out() {
    [ -f "$library/lib/libanomaly_awslc_ssl.a" ] || {
        echo "build.sh: no AWS-LC in $library; run scripts/awslc.sh once to make it" >&2
        exit 1
    }
    hash=$(awk -F'"' '/name:/ { found = $2 == "tls.awslc" } found && /hash:/ { sub("blake3:", "", $2); print $2; exit }' package.lock)
    package=${BLOOD_PKG_CACHE:-$HOME/.cache/blood/v1/pkgs}/$hash
    [ -n "$hash" ] && { [ -d "$package" ] || blood pkg fetch; } && [ -d "$package" ] || {
        echo "build.sh: tls.awslc of package.lock is not in Blood's package cache" >&2
        exit 1
    }
    rm -rf "$1"
    mkdir -p "$1/tls_awslc/vendor"
    cp -R shared "$program" workspace.blood package.lock "$1/"
    cp "$package"/*.blood "$package"/*.c "$1/tls_awslc/"
    cp -R "$library/include" "$library/lib" "$1/tls_awslc/vendor/"
    chmod -R u+w "$1"
    rm -rf "$1/$program/tests" "$1"/shared/*_tests.blood "$1"/tls_awslc/*_tests.blood
    sed -i "s/members: .*/members: [\"shared\", \"$program\", \"tls_awslc\"]/" "$1/workspace.blood"
    sed -i '/test_deps:/d; s/name: "tls.awslc", source: .Blood/name: "tls_awslc", source: .Path { path: "..\/tls_awslc" }/' \
        "$1/shared/package.blood" "$1/$program/package.blood"
    sed -i 's/tls\.awslc/tls_awslc/g' "$1/$program/main.blood" "$1"/tls_awslc/*.blood
    sed -i -e '/^        archives: \[/,/^        \]/d' -e 's/name: "tls",/name: "tls", source: .Blood,/' \
        -e '/common: Link {/a\            include_dirs: ["vendor/include"]\n            lib_dirs: ["vendor/lib"]' \
        "$1/tls_awslc/package.blood"
    (cd "$1" && blood pkg lock --offline)
}

build_program() {
    out=dist/$binary
    media=
    case $1 in
    "") ;;
    media) out=dist/$media_binary; media=$(model_file MEDIA_MODEL_FILE) ;;
    *) echo "usage: build.sh PROGRAM [media]" >&2; exit 2 ;;
    esac

    check MODEL_SHA256 "$test_model"
    [ -z "$media" ] || check MEDIA_MODEL_SHA256 "$media"
    bare=dist/$binary-bare
    lay_out dist/musl
    build_bare "$bare" dist/musl
    cat "$bare" "$test_model" > "$out.new"
    [ -z "$media" ] || cat "$media" >> "$out.new"
    print_size_as_u64_le "$test_model" >> "$out.new"
    if [ -n "$media" ]; then
        print_size_as_u64_le "$media" >> "$out.new"
        printf '%s' "$(read_blood_constant MEDIA_MARK main.blood)" >> "$out.new"
    fi
    chmod 755 "$out.new"
    mv "$out.new" "$out"
    ls -l "$bare" "$out"
}
