#!/bin/sh
# leak-hooks: stop secrets (gitleaks) and listed names in what a commit or a push adds.
#   sh scripts/hooks.sh install [LIST] | uninstall | check
# Before a commit they also run blood check, lint, a dev build of every program and the quick tests; before a merge
# commit, a release build and all tests, also after a conflict. main moves only to what has passed. A rebase runs no
# hook, so after it "check" does what a commit does.
# Only what the change can touch is built and tested: some programs with shared/, all of them, only the release scripts,
# or nothing for pages. scripts/content.sh says which.
# Any remark of lint stops them, also code that nobody calls or only tests use. So do more lines with comments in Blood
# and C than before (for "check": than on main); a first line that names origin and licence is not counted.
# Your own name may stand as author and in LICENSE.
# Every worktree runs them, on any branch. LIST is your own file, never committed (git config hagel.names): one name
# a line, any case, "#" begins a remark. If there is a list shared by several repositories, in
# ~/.config/air-gapped/blocklist, it is read too: one literal a line, any case, only a whole line can be a remark.
# "own rule 2" is line 2 of LIST, "shared rule 2" line 2 of the shared one.
# Not caught: UTF-16, base64, split names, å typed as two signs, a written "gitleaks:allow", core.hooksPath set later.
export LC_ALL=C.UTF-8 GIT_NO_REPLACE_OBJECTS=1
common=$(cd "$(git rev-parse --git-common-dir)" && pwd) || exit 2
hooks="pre-commit pre-merge-commit commit-msg pre-push reference-transaction"
passed=$common/hagel-passed
die() { echo "hooks: $*" >&2; exit 1; }
may_replace() { [ ! -e "$common/hooks/$1" ] || grep -q '^# leak-hooks' "$common/hooks/$1"; }
is_plain_text() { # UTF-8 without a BOM or a NUL
    [ -f "$1" ] && iconv -f UTF-8 -t UTF-8 "$1" >/dev/null 2>&1 && [ "$(tr -d '\000' <"$1" | wc -c)" = "$(wc -c <"$1")" ] &&
        ! head -n1 "$1" | grep -q "^$(printf '\357\273\277')"
}
# These two print "own rule 2:name" or "shared rule 2:name", a line for each rule.
print_own_rules() { # fails if the file $1 has none
    is_plain_text "$1" || return 1
    grep -n '' "$1" | tr -d '\r' | sed 's/^\([0-9]*:\)[[:space:]]*/\1/; s/^\([0-9]*:\)#.*/\1/; s/[[:space:]]#.*//; s/[[:space:]]*$//; s/^/own rule /' |
        grep -v '^own rule [0-9]*:$'
}
print_shared_rules() { # none without a file; fails if something is there that cannot be read
    shared_list=$HOME/.config/air-gapped/blocklist
    why=$(ls -d -- "$shared_list" 2>&1 >/dev/null) || case $why in *"No such file or directory") return 0 ;; *) return 1 ;; esac
    is_plain_text "$shared_list" || return 1
    grep -n '' "$shared_list" | tr -d '\r' | sed 's/^/shared rule /' | grep -vE '^shared rule [0-9]+:[[:space:]]*(#|$)' || [ $? = 1 ]
}
# The pages are left out, for no build or test reads them.
pass_file_of() { echo "$passed/$(git ls-tree -r --full-tree "$1" | grep -v '\.md$' | git hash-object --stdin)"; }
folder_is_index() { git diff --quiet && [ -z "$(git ls-files --others --exclude-standard -- '*.blood' '*.c')" ]; }
comment_pattern='(^|[[:space:]])//|^[[:space:]]*/[*]'
# The first line of a file may say where its code comes from and under which licence. It is not counted.
origin_line='1:// (Changed|Adapted) from ([^.]|\.[^ ])+ \((both )?(Apache-2\.0|MIT|BSD-[23]-Clause)\)(, Copyright [0-9]{4} [^.]+)?\.$'
count_comments() {
    commit_or_cached=$1
    case $commit_or_cached in --cached) set -- --cached -e "$comment_pattern" ;; *) set -- -e "$comment_pattern" "$commit_or_cached" ;; esac
    git grep -hnE "$@" -- '*.blood' '*.c' | grep -cvE "^$origin_line"
}
refuse_more_comments() {
    old_commit=$1 new_commit_or_cached=$2
    before=$(count_comments "$old_commit")
    after=$(count_comments "$new_commit_or_cached")
    [ "$after" -gt "$before" ] || return 0
    case $new_commit_or_cached in --cached) set -- --cached "$old_commit" ;; esac
    git diff -U0 --no-color --no-ext-diff --src-prefix=a/ --dst-prefix=b/ "$@" -- '*.blood' '*.c' | awk '
        /^\+\+\+ b\// { file = substr($0, 7); next }
        /^@@/ { match($0, /\+[0-9]+/); line = substr($0, RSTART + 1, RLENGTH - 1); next }
        /^\+/ { print file ":" line++ ":" substr($0, 2) }' | grep -E '^[^:]+:[0-9]+:(.*[[:space:]])?(//|/[*])' | grep -vE "^[^:]+:$origin_line" >&2
    die "not passed: $after lines with comments, and $before before. Say it in a name, a type or a test, or take another comment away"
}
# Prints programs and "release", or nothing for pages. The rest of the tree counts as passed, so compare only with what has passed.
print_changed_parts() {
    new_commit_or_cached=$1
    for passed_commit in HEAD refs/heads/main ''; do [ ! -f "$(pass_file_of "$passed_commit" 2>/dev/null)" ] || break; done
    [ -n "$passed_commit" ] && [ -x scripts/content.sh ] || { print_all_parts; return; }
    case $new_commit_or_cached in --cached) new_commit_or_cached=$(git write-tree) || return ;; esac
    scripts/content.sh changed "$passed_commit" "$new_commit_or_cached"
}
print_all_parts() { program_folders; echo release; }
choose_quick_tests() {
    left_out=slow
    [ -x dist/ffmpeg-small ] && [ -x dist/ffmpeg-all ] || left_out="$left_out ffmpeg"
    [ -d dist/films ] || left_out="$left_out films"
}
run_checks() {
    build_mode=$1 pass_file=$2 new_commit_or_cached=${3:-}
    checks_what_is_committed=
    ! folder_is_index || checks_what_is_committed=yes
    (
        . ./scripts/program.sh
        changed_parts=$(print_all_parts)
        if [ -n "$new_commit_or_cached" ]; then changed_parts=$(print_changed_parts "$new_commit_or_cached") || die "cannot tell what changed"; fi
        [ -n "$changed_parts" ] || { echo "hooks: only pages changed, so no test ran" >&2; exit 0; }
        changed_programs=$(echo "$changed_parts" | grep -vx release)
        test_folders=
        if [ -z "$changed_programs" ]; then test_folders=shared/release_tests.blood
        elif [ "$changed_programs" != "$(program_folders)" ]; then test_folders="shared $(echo "$changed_programs" | paste -sd ' ' -)"; fi
        case $changed_parts in *release) ;; *) left_out="$left_out release" ;; esac
        # The model and test paths start in the workspace root. The checks read the folder: commit all of a change or stash the rest.
        unset GIT_DIR GIT_INDEX_FILE
        blood check >"$scratch/out" 2>&1 && lint_strictly 2>"$scratch/out" || { cat "$scratch/out" >&2; die "not passed: blood check or lint"; }
        # blood check lets a program call what only test files have. The build does not.
        for program in $changed_programs; do
            entry=$(sed -n 's/^ *entry: "\([^"]*\)".*/\1/p' "$program/package.blood")
            blood build "$entry" "$build_mode" -o "$scratch/built" >"$scratch/out" 2>&1 ||
                { cat "$scratch/out" >&2; die "not passed: $program does not build. Mend it, then try: blood build $entry $build_mode"; }
        done
        for program in $changed_programs; do
            if ! (
                test_model=
                # shellcheck source=/dev/null
                . "./$program/build.sh"
                [ -z "$test_model" ] || [ -f "$test_model" ]
            ); then
                echo "hooks: no model for $program, so the tests did not run" >&2
                exit 3
            fi
        done
        skip_options=
        for tag in $left_out; do skip_options="$skip_options --skip-tag $tag"; done
        # The slow tests of sound and video can starve those of slow readers past their 30 seconds.
        test_jobs=6
        [ -n "$left_out" ] || test_jobs=3
        # shellcheck disable=SC2086 # two words a tag, or none
        BLOOD_JOBS=${BLOOD_JOBS-$test_jobs} blood test --release $skip_options $test_folders >"$scratch/out" 2>&1 || { cat "$scratch/out" >&2; die "not passed: blood test"; }
        [ -z "$left_out$test_folders" ] || echo "hooks: ran $(sed -n 's/.* picked=\([0-9]*\).*/\1/p' "$scratch/out") of $(blood test --list 2>/dev/null | sed -n 's/^ok listed=\([0-9]*\).*/\1/p') tests${test_folders:+, those of $test_folders}${left_out:+, without those tagged: $left_out}" >&2
    )
    case $? in 0) ;; 3) return ;; *) exit 1 ;; esac
    [ -n "$checks_what_is_committed" ] && folder_is_index || return 0
    mkdir -p "$passed" && : >"$pass_file" && find "$passed" -type f -mtime +7 -delete || die "cannot write in $passed"
}

case ${0##*/}:${1:-} in
hooks.sh:install)
    list=$(git config --path hagel.names)
    [ -z "${2:-}" ] || list=$(realpath -- "$2")
    print_own_rules "$list" >/dev/null || die "nothing changed: the list must be a UTF-8 file without a BOM, with a name in it"
    ! git config core.hooksPath >/dev/null || die "nothing changed: core.hooksPath is set, so git would not run these hooks"
    for hook in $hooks; do may_replace $hook || die "nothing changed: $common/hooks/$hook is not from here"; done
    git config hagel.names "$list" && mkdir -p "$common/hooks" || die "could not set up"
    for hook in $hooks; do
        new=$(mktemp "$common/hooks/.$hook.XXXXXXXX") || die "could not prepare $hook"
        trap 'rm -f "$new"' EXIT
        cp "$0" "$new" && chmod +rx "$new" && mv -fT "$new" "$common/hooks/$hook" || die "could not write $hook"
        trap - EXIT
    done
    command -v gitleaks >/dev/null || echo "hooks: gitleaks is not installed, so they stop every commit"
    echo "hooks: installed in $common/hooks"
    exit 0 ;;
hooks.sh:uninstall) for hook in $hooks; do [ ! -e "$common/hooks/$hook" ] || ! may_replace $hook || rm "$common/hooks/$hook"; done; exit ;;
hooks.sh:check)
    cd "$(git rev-parse --show-toplevel)" || exit 2
    git diff --cached --quiet && folder_is_index || die "not checked: commit or stash what is changed, and move .blood and .c files that are not in git out of the folder"
    pass_file=$(pass_file_of HEAD)
    if [ ! -f "$pass_file" ]; then
        scratch=$(mktemp -d) && trap 'rm -rf "$scratch"' EXIT || exit 2
        ! git rev-parse -q --verify refs/heads/main >/dev/null || refuse_more_comments refs/heads/main HEAD
        choose_quick_tests
        run_checks --dev "$pass_file" HEAD
        [ -f "$pass_file" ] || die "not passed: the tests did not run, or a file changed meanwhile"
    fi
    echo "hooks: $(git rev-parse --short HEAD) has passed, so main may move to it"
    exit 0 ;;
hooks.sh:*) die "usage: sh scripts/hooks.sh install [LIST] | uninstall | check" ;;
reference-transaction:prepared)
    while read -r _ new ref; do
        case $ref:$new in refs/heads/main:*[!0]*) ;; *) continue ;; esac
        [ -f "$(pass_file_of "$new")" ] || die "main not moved: $(git rev-parse --short "$new") has not passed. In the folder of its branch, run: sh scripts/hooks.sh check"
    done
    exit 0 ;;
reference-transaction:*) exit 0 ;;
esac

scratch=$(mktemp -d) && trap 'rm -rf "$scratch"' EXIT || exit 2
print_own_rules "$(git config --path hagel.names)" >"$scratch/rules" || die "stopped: no usable list of names. Set: git config hagel.names FILE"
print_shared_rules >>"$scratch/rules" || die "stopped: the shared list of names is there but cannot be read as UTF-8 text without a BOM"
command -v gitleaks >/dev/null || die "stopped: gitleaks is not installed (github.com/gitleaks/gitleaks)"
# All that is read goes into "text", one line each; the same line of "places" says what it is.
: >"$scratch/text"
: >"$scratch/places"
collect_lines_as() {
    awk -v kind="$1" -v text="$scratch/text" -v places="$scratch/places" '{ print >>text; printf "%s\t\t0\t\t%d\n", kind, NR >>places }'
}
# The added lines and the new paths of a diff, and the messages that "git log" puts between \001 and \002.
patch_options="-p -a -U0 -M -l0 --inter-hunk-context=0 --no-color --no-ext-diff --no-textconv --submodule=short --src-prefix=a/ --dst-prefix=b/"
collect_diff() {
    tr -d '\000' <"$scratch/diff" | LC_ALL=C awk -v own_name="$(git config user.name) <$(git config user.email)>" -v text="$scratch/text" -v places="$scratch/places" '
        function put(kind, line, words) { print words >>text; printf "%s\t%s\t%d\t%s\t%d\n", kind, commit, path_number, kind == "file" || kind == "path" ? path : "", line >>places }
        in_message && $0 == "\002" commit { in_message = 0; next }
        in_message { if (++message_line < 3) { if ($0 != own_name) put("author", message_line, $0) } else put("message", message_line - 2, $0); next }
        /^\001/ { commit = substr($0, 2); in_message = 1; message_line = path_number = in_hunk = 0; next }
        /^diff / { in_hunk = 0; path_number++; path = $0
            if (sub(/^diff --git /, "", path)) path = substr(path, 3, (length(path) - 5) / 2); else sub(/^diff --(combined|cc) /, "", path)
            next }
        /^@@/ { in_hunk = 1; match($0, /^@+/); parents = RLENGTH - 1; match($0, / \+[0-9]+/); file_line = substr($0, RSTART + 2, RLENGTH - 2) - 1; next }
        !in_hunk && /^new file / { put("path", 0, path) }
        !in_hunk && /^(rename|copy) to / { path = $0; sub(/^[a-z]+ to /, "", path); put("path", 0, path) }
        !in_hunk && /^\+\+\+ b\// { path = substr($0, 7); sub(/\t$/, "", path) }
        in_hunk { signs = substr($0, 1, parents); if (signs ~ /[-\\]/) next
            file_line++; words = substr($0, parents + 1); if (path == "LICENSE" && words ~ /^Copyright \(c\) /) next
            if (gsub(/\+/, "", signs) == parents) put("file", file_line, words) }'
}

# Ask gitleaks and the lists about the text, and say where without showing a listed word.
refuse_secrets_and_listed_names() {
    : >"$scratch/hits"
    # the first line is ours: gitleaks skips input that begins like a program or an archive
    { echo "added lines"; cat "$scratch/text"; } | gitleaks stdin --redact --no-banner --log-level=error --exit-code=3 -f json -r "$scratch/json" >"$scratch/err" 2>&1
    case $? in
    0) ;;
    3) awk -F'"' '$2 == "RuleID" { id = $4 } $2 == "StartLine" { sub(/[^0-9]*/, "", $3); print $3 - 1 " gitleaks " id }' "$scratch/json" >"$scratch/hits" ;;
    *) cat "$scratch/err" >&2; die "stopped: gitleaks failed" ;;
    esac
    iconv -c -f UTF-8 -t UTF-8 "$scratch/text" >"$scratch/plain" # awk complains of bytes that are not UTF-8
    awk -F'\t' '
        function hit(line, rule,  place) { hit_line[++hits] = line; hit_rule[hits] = rule; split(places[line], place, "\t"); if (place[1] == "path") listed_path[place[4]] = 1 }
        function listed(words,  i) { words = tolower(words); for (i = 1; i <= names; i++) if (index(words, name[i])) return i }
        FILENAME == ARGV[1] { name[++names] = tolower(substr($0, index($0, ":") + 1)); label[names] = substr($0, 1, index($0, ":") - 1); next }
        FILENAME == ARGV[2] { places[FNR] = $0; next }
        FILENAME == ARGV[3] { words = tolower($0); for (i = 1; i <= names; i++) if (index(words, name[i])) hit(FNR, label[i]); next }
        { line = $0 + 0; sub(/^[0-9]+ /, ""); hit(line, $0) }
        END { for (h = 1; h <= hits; h++) {
            split(places[hit_line[h]], place, "\t")
            kind = place[1]; commit = place[2]; path = place[4]
            shown_path = path != "" && (path in listed_path || listed(path)) ? "path " place[3] " of the commit" : "path " path
            shown_place = kind == "file" ? "file, " shown_path ", line " place[5] : kind == "path" ? shown_path : kind ", line " place[5]
            print hit_rule[h] ": " shown_place (commit == "" ? "" : " (commit " commit ")") }
            exit (hits > 0) }' "$scratch/rules" "$scratch/places" "$scratch/plain" "$scratch/hits" >&2 ||
        die "refused: take that out (a commit already made must be rewritten), or mend that line of the list if the word is harmless"
}

case ${0##*/} in
pre-commit | pre-merge-commit)
    { git var GIT_AUTHOR_IDENT; git var GIT_COMMITTER_IDENT; } | sed 's/>[^>]*$/>/' | grep -vxF "$(git config user.name) <$(git config user.email)>" | collect_lines_as author
    # In a merge only what is new against every side counts. git names the other sides in one of these two ways.
    other_sides=$(cat "$(git rev-parse --git-path MERGE_HEAD)" 2>/dev/null || env | sed -n 's/^GITHEAD_\([0-9a-f]*\)=.*/\1/p')
    if [ -n "$other_sides" ]; then
        parents="-p HEAD"
        for side in $other_sides; do parents="$parents -p $side"; done
        merge_commit=$(git commit-tree $parents -m merge "$(git write-tree)") &&
            git -c core.quotePath=false diff-tree --no-commit-id -r -c $patch_options "$merge_commit" >"$scratch/diff"
    else
        git -c core.quotePath=false diff --cached $patch_options >"$scratch/diff"
    fi || die "git failed, so nothing is let through"
    collect_diff
    ;;
commit-msg)
    # git says ":" when no editor is used. After an editor its own comment lines, and all under the scissors, are not read.
    comment_mark=$(git config core.commentString || git config core.commentChar || echo '#')
    [ "$comment_mark" != auto ] || comment_mark='#'
    if [ "${GIT_EDITOR:-}" = : ]; then cat "$1"; else
        awk -v mark="$comment_mark" 'index($0, mark " ------------------------ >8") == 1 { exit } { print index($0, mark) == 1 ? "" : $0 }' "$1"
    fi | collect_lines_as message
    ;;
pre-push)
    pushed_commits='' commits_there=''
    while read -r _ sha remote_ref remote_sha; do
        case $sha in *[!0]*) ;; *) continue ;; esac # a deletion sends nothing
        printf '%s\n' "$remote_ref" | collect_lines_as "branch or tag name"
        while [ "$(git cat-file -t "$sha")" = tag ]; do
            git cat-file tag "$sha" >"$scratch/tag" && collect_lines_as tag <"$scratch/tag"
            sha=$(sed -n '1s/^object //p' "$scratch/tag")
        done
        [ "$(git cat-file -t "$sha")" = commit ] || die "not pushed: what is pushed is not a commit, so it cannot be checked"
        pushed_commits="$pushed_commits $sha"
        ! git cat-file -e "$remote_sha^{commit}" 2>/dev/null || commits_there="$commits_there $remote_sha"
    done
    if [ -n "$pushed_commits" ]; then
        git -c core.quotePath=false log --root --no-show-signature --diff-merges=combined $patch_options \
            --format='%x01%h%n%an <%ae>%n%cn <%ce>%n%B%n%x02%h' $pushed_commits --not $commits_there --remotes="$1" -- >"$scratch/diff" ||
            die "not pushed: cannot list what would go out"
        collect_diff
    fi
    ;;
*) die "run as a git hook, or: sh scripts/hooks.sh install [LIST] | uninstall | check" ;;
esac
refuse_secrets_and_listed_names
case ${0##*/} in
pre-commit | pre-merge-commit) ;;
*) exit 0 ;;
esac
refuse_more_comments HEAD --cached
pass_file=$(pass_file_of "$(git write-tree)")
if [ "${0##*/}" = pre-merge-commit ] || [ -n "$other_sides" ]; then
    left_out=
    run_checks --release "$pass_file"
elif [ -f "$pass_file" ]; then
    echo "hooks: all but the pages has passed before, so nothing was built or tested" >&2
else
    choose_quick_tests
    run_checks --dev "$pass_file" --cached
fi
