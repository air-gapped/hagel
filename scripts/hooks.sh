#!/bin/sh
# leak-hooks: stop secrets (gitleaks) and listed names in what a commit or a push adds.
#   sh scripts/hooks.sh install [LIST] | uninstall
# Before a commit they also run blood check, lint and the quick tests; before a merge commit, all tests, also after a conflict.
# Your own name may stand as author and in LICENSE.
# Every worktree runs them, on any branch. LIST is your own file, never committed (git config hagel.names): one name
# a line, any case, "#" begins a remark. A rule is a line of it.
# Not caught: UTF-16, base64, split names, å typed as two signs, a written "gitleaks:allow", core.hooksPath set later.
export LC_ALL=C.UTF-8 GIT_NO_REPLACE_OBJECTS=1
common=$(cd "$(git rev-parse --git-common-dir)" && pwd) || exit 2
hooks="pre-commit pre-merge-commit commit-msg pre-push"
die() { echo "hooks: $*" >&2; exit 1; }
ours() { [ ! -e "$common/hooks/$1" ] || grep -q '^# leak-hooks' "$common/hooks/$1"; }
# "number:name" for each rule in the file $1; fails if it has none or is not plain UTF-8 without a BOM
rules() {
    [ -f "$1" ] && iconv -f UTF-8 -t UTF-8 "$1" >/dev/null 2>&1 && [ "$(tr -d '\000' <"$1" | wc -c)" = "$(wc -c <"$1")" ] &&
        ! head -n1 "$1" | grep -q "^$(printf '\357\273\277')" || return 1
    grep -n '' "$1" | tr -d '\r' | sed 's/^\([0-9]*:\)[[:space:]]*/\1/; s/^\([0-9]*:\)#.*/\1/; s/[[:space:]]#.*//; s/[[:space:]]*$//' |
        grep -v '^[0-9]*:$'
}

case ${0##*/}:${1:-} in
hooks.sh:install)
    list=$(git config --path hagel.names)
    [ -z "${2:-}" ] || list=$(realpath -- "$2")
    rules "$list" >/dev/null || die "nothing changed: the list must be a UTF-8 file without a BOM, with a name in it"
    ! git config core.hooksPath >/dev/null || die "nothing changed: core.hooksPath is set, so git would not run these hooks"
    for h in $hooks; do ours $h || die "nothing changed: $common/hooks/$h is not from here"; done
    git config hagel.names "$list" && mkdir -p "$common/hooks" || die "could not set up"
    for h in $hooks; do cp "$0" "$common/hooks/$h" && chmod +x "$common/hooks/$h" || die "could not write $h"; done
    command -v gitleaks >/dev/null || echo "hooks: gitleaks is not installed, so they stop every commit"
    echo "hooks: installed in $common/hooks"
    exit 0 ;;
hooks.sh:uninstall) for h in $hooks; do [ ! -e "$common/hooks/$h" ] || ! ours $h || rm "$common/hooks/$h"; done; exit ;;
hooks.sh:*) die "usage: sh scripts/hooks.sh install [LIST] | uninstall" ;;
esac

t=$(mktemp -d) && trap 'rm -rf "$t"' EXIT || exit 2
rules "$(git config --path hagel.names)" >"$t/rules" || die "stopped: no usable list of names. Set: git config hagel.names FILE"
command -v gitleaks >/dev/null || die "stopped: gitleaks is not installed (github.com/gitleaks/gitleaks)"
# All that is read goes into "text", one line each; the same line of "where" says what it is.
: >"$t/text" >"$t/where"
add() { # KIND, the lines on stdin
    awk -v k="$1" -v t="$t/text" -v w="$t/where" '{ print >>t; printf "%s\t\t0\t\t%d\n", k, NR >>w }'
}
# The added lines and the new paths of a diff, and the messages that "git log" puts between \001 and \002.
patch="-p -a -U0 -M -l0 --inter-hunk-context=0 --no-color --no-ext-diff --no-textconv --submodule=short --src-prefix=a/ --dst-prefix=b/"
added() {
    tr -d '\000' <"$t/diff" | LC_ALL=C awk -v me="$(git config user.name) <$(git config user.email)>" -v t="$t/text" -v w="$t/where" '
        function put(kind, line, s) { print s >>t; printf "%s\t%s\t%d\t%s\t%d\n", kind, c, n, kind == "file" || kind == "path" ? p : "", line >>w }
        msg && $0 == "\002" c { msg = 0; next }
        msg { if (++m < 3) { if ($0 != me) put("author", m, $0) } else put("message", m - 2, $0); next }
        /^\001/ { c = substr($0, 2); msg = 1; m = n = hunk = 0; next }
        /^diff / { hunk = 0; n++; p = $0
            if (sub(/^diff --git /, "", p)) p = substr(p, 3, (length(p) - 5) / 2); else sub(/^diff --(combined|cc) /, "", p)
            next }
        /^@@/ { hunk = 1; match($0, /^@+/); parents = RLENGTH - 1; match($0, / \+[0-9]+/); l = substr($0, RSTART + 2, RLENGTH - 2) - 1; next }
        !hunk && /^new file / { put("path", 0, p) }
        !hunk && /^(rename|copy) to / { p = $0; sub(/^[a-z]+ to /, "", p); put("path", 0, p) }
        !hunk && /^\+\+\+ b\// { p = substr($0, 7); sub(/\t$/, "", p) }
        hunk { mark = substr($0, 1, parents); if (mark ~ /[-\\]/) next
            l++; s = substr($0, parents + 1); if (p == "LICENSE" && s ~ /^Copyright \(c\) /) next
            if (gsub(/\+/, "", mark) == parents) put("file", l, substr($0, parents + 1)) }'
}

# Ask gitleaks and the list about the text, and say where without showing a listed word.
judge() {
    : >"$t/hits"
    # the first line is ours: gitleaks skips input that begins like a program or an archive
    { echo "added lines"; cat "$t/text"; } | gitleaks stdin --redact --no-banner --log-level=error --exit-code=3 -f json -r "$t/json" >"$t/err" 2>&1
    case $? in
    0) ;;
    3) awk -F'"' '$2 == "RuleID" { id = $4 } $2 == "StartLine" { sub(/[^0-9]*/, "", $3); print $3 - 1 " gitleaks " id }' "$t/json" >"$t/hits" ;;
    *) cat "$t/err" >&2; die "stopped: gitleaks failed" ;;
    esac
    iconv -c -f UTF-8 -t UTF-8 "$t/text" >"$t/plain" # awk complains of bytes that are not UTF-8
    awk -F'\t' '
        function hit(line, rule,  f) { at[++hits] = line; why[hits] = rule; split(where[line], f, "\t"); if (f[1] == "path") bad[f[4]] = 1 }
        function listed(s,  k) { s = tolower(s); for (k = 1; k <= rules; k++) if (index(s, name[k])) return k }
        FILENAME == ARGV[1] { name[++rules] = tolower(substr($0, index($0, ":") + 1)); number[rules] = $0 + 0; next }
        FILENAME == ARGV[2] { where[FNR] = $0; next }
        FILENAME == ARGV[3] { s = tolower($0); for (k = 1; k <= rules; k++) if (index(s, name[k])) hit(FNR, "rule " number[k]); next }
        { line = $0 + 0; sub(/^[0-9]+ /, ""); hit(line, $0) }
        END { for (h = 1; h <= hits; h++) {
            split(where[at[h]], f, "\t")
            path = f[4] != "" && (f[4] in bad || listed(f[4])) ? "path " f[3] " of the commit" : "path " f[4]
            what = f[1] == "file" ? "file, " path ", line " f[5] : f[1] == "path" ? path : f[1] ", line " f[5]
            print why[h] ": " what (f[2] == "" ? "" : " (commit " f[2] ")") }
            exit (hits > 0) }' "$t/rules" "$t/where" "$t/plain" "$t/hits" >&2 ||
        die "refused: take that out (a commit already made must be rewritten), or mend that line of the list if the word is harmless"
}

case ${0##*/} in
pre-commit | pre-merge-commit)
    { git var GIT_AUTHOR_IDENT; git var GIT_COMMITTER_IDENT; } | sed 's/>[^>]*$/>/' | grep -vxF "$(git config user.name) <$(git config user.email)>" | add author
    # In a merge only what is new against every side counts. git names the other sides in one of these two ways.
    merged=$(cat "$(git rev-parse --git-path MERGE_HEAD)" 2>/dev/null || env | sed -n 's/^GITHEAD_\([0-9a-f]*\)=.*/\1/p')
    if [ -n "$merged" ]; then
        sides="-p HEAD"
        for m in $merged; do sides="$sides -p $m"; done
        made=$(git commit-tree $sides -m merge "$(git write-tree)") &&
            git -c core.quotePath=false diff-tree --no-commit-id -r -c $patch "$made" >"$t/diff"
    else
        git -c core.quotePath=false diff --cached $patch >"$t/diff"
    fi || die "git failed, so nothing is let through"
    added
    ;;
commit-msg)
    # git says ":" when no editor is used. After an editor its own comment lines, and all under the scissors, are not read.
    mark=$(git config core.commentString || git config core.commentChar || echo '#')
    [ "$mark" != auto ] || mark='#'
    if [ "${GIT_EDITOR:-}" = : ]; then cat "$1"; else
        awk -v c="$mark" 'index($0, c " ------------------------ >8") == 1 { exit } { print index($0, c) == 1 ? "" : $0 }' "$1"
    fi | add message
    ;;
pre-push)
    tips= known=
    while read -r ref sha remote_ref remote_sha; do
        case $sha in *[!0]*) ;; *) continue ;; esac # a deletion sends nothing
        printf '%s\n' "$remote_ref" | add "branch or tag name"
        while [ "$(git cat-file -t "$sha")" = tag ]; do
            git cat-file tag "$sha" >"$t/tag" && add tag <"$t/tag"
            sha=$(sed -n '1s/^object //p' "$t/tag")
        done
        [ "$(git cat-file -t "$sha")" = commit ] || die "not pushed: what is pushed is not a commit, so it cannot be checked"
        tips="$tips $sha"
        ! git cat-file -e "$remote_sha^{commit}" 2>/dev/null || known="$known $remote_sha"
    done
    if [ -n "$tips" ]; then
        git -c core.quotePath=false log --root --no-show-signature --diff-merges=combined $patch \
            --format='%x01%h%n%an <%ae>%n%cn <%ce>%n%B%n%x02%h' $tips --not $known --remotes="$1" -- >"$t/diff" ||
            die "not pushed: cannot list what would go out"
        added
    fi
    ;;
*) die "run as a git hook, or: sh scripts/hooks.sh install [LIST] | uninstall" ;;
esac
judge
case ${0##*/} in
pre-commit)
    left_out=slow
    [ -x dist/ffmpeg-small ] && [ -x dist/ffmpeg-all ] || left_out="$left_out ffmpeg"
    [ -d dist/films ] || left_out="$left_out films" ;;
pre-merge-commit) left_out= ;;
*) exit 0 ;;
esac
[ -z "$merged" ] || left_out=
tests=
for tag in $left_out; do tests="$tests --skip-tag $tag"; done
# Git starts these hooks in the workspace root, where the model and test paths start.
# Commit all of a change or stash the rest.
unset GIT_DIR GIT_INDEX_FILE
blood check >"$t/out" 2>&1 && blood lint >"$t/out" 2>&1 || { cat "$t/out" >&2; die "not committed: blood check or lint"; }
. ./scripts/program.sh
for program in $(program_folders); do
    if ! (
        test_model=
        # shellcheck source=/dev/null
        . "./$program/build.sh"
        [ -z "$test_model" ] || [ -f "$test_model" ]
    ); then
        echo "hooks: no model for $program, so the tests did not run" >&2
        exit 0
    fi
done
# Sound and video tests can starve the slow-reader tests past their 30 seconds.
# shellcheck disable=SC2086 # two words a tag, or none
BLOOD_JOBS=${BLOOD_JOBS-3} blood test --release $tests >"$t/out" 2>&1 || { cat "$t/out" >&2; die "not committed: blood test"; }
[ -z "$left_out" ] || echo "hooks: ran $(sed -n 's/.* picked=\([0-9]*\).*/\1/p' "$t/out") of $(blood test --list 2>/dev/null | sed -n 's/^ok listed=\([0-9]*\).*/\1/p') tests, without those tagged: $left_out" >&2
