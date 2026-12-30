#!/bin/sh
set -eu

dir=$(cd -- "$(dirname "$0")/.." && pwd)
cli=$dir/bin/base-diff
work=$(mktemp -d)
export WORK=$work
trap 'rm -rf "$work"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
failed=0
check() {
	if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: expected [$3], got [$2]"; failed=1; fi
}

mkdir -p "$work/bin"
cat >"$work/bin/tern" <<'STUB'
#!/bin/sh
case $1 in
open)
	shift
	[ "$1" = --preview ] && shift
	req=$1
	{ echo "open preview=$([ -f "$WORK/state" ] && echo no || echo yes) $(sed -n 5p "$req" | sed 's/^/focus=/')"
	  sed -n 2,4p "$req" | paste -sd'|' -; } >>"$LOG"
	[ -f "$WORK/state" ] && reply=shown || { reply=ready; echo 1 >"$WORK/state"; }
	printf '%s' "$reply" >"$req.reply"
	;;
ctl)
	shift
	echo "ctl $*" >>"$LOG"
	if [ "$*" = "plugins run plugin.base-diff.keep" ] && [ -n "${BASE_DIFF_REQ:-}" ]; then
		printf '%s' "${STUB_KEEP:-shown}" >"$BASE_DIFF_REQ.done"
	fi
	case ${STUB_CTL:-ok} in
	ok) echo '{"ok":true}' ;;
	fail) echo '{"ok":false,"error":"no git block"}'; exit 1 ;;
	esac
	;;
*) exit 2 ;;
esac
STUB
chmod +x "$work/bin/tern"
LOG=$work/log
export LOG
run() {
	: >"$LOG"
	if out=$(PATH=$work/bin:$PATH TERN_WINDOW_SOCKET=x "$cli" ${1+"$@"} 2>&1); then echo 0 ${out:+"$out"}; else echo "$? $out"; fi
}
sym() { git symbolic-ref --quiet refs/remotes/origin/HEAD 2>/dev/null || echo unset; }
oc() { (cd "$1" && pwd -P); }

git init -q --bare -b main "$work/origin.git"
repo="$work/my repo"
git init -q -b main "$repo"
echo one >"$repo/a.txt"
git -C "$repo" add . && git -C "$repo" commit -qm one
git -C "$repo" remote add origin "$work/origin.git"
git -C "$repo" push -q origin main
git -C "$repo" switch -qc develop
echo dev >"$repo/dev.txt"
git -C "$repo" add . && git -C "$repo" commit -qm dev
git -C "$repo" push -q origin develop
git -C "$repo" switch -qc feature
echo two >"$repo/b.txt"
git -C "$repo" add . && git -C "$repo" commit -qm two
cd "$repo"
R=$(oc "$repo")

check "first open points origin/HEAD" "$(run --base develop --name Shop)" "0 origin/HEAD now points at refs/heads/develop. Undo: base-diff --restore"
check "open asked" "$(head -2 "$LOG" | paste -sd'|' -)" "open preview=yes focus=0|$R|feature|Shop"
check "repository waited for first" "$(grep -c '^ctl git wait' "$LOG")" "1"
check "keep asked once" "$(grep -c '^ctl git review branch' "$LOG")" "1"
check "keep command asked" "$(grep -c '^ctl plugins run plugin.base-diff.keep' "$LOG")" "1"
check "origin/HEAD moved" "$(sym)" "refs/heads/develop"

check "again against another base" "$(run --base main --name Again)" "0 origin/HEAD now points at refs/heads/main. Undo: base-diff --restore"
check "open asked, no ctl" "$(sed -n '2,$p' "$LOG" | grep -c '^ctl' || :)" "0"
check "origin/HEAD moved again" "$(sym)" "refs/heads/main"
check "no base leaves origin/HEAD" "$(run)" "0"
check "same base prints nothing" "$(run --base main)" "0"
check "restore" "$(run --restore)" "0 origin/HEAD is back to unset"
check "restored" "$(sym)" "unset"
check "saved file gone" "$(test -f "$repo/.git/base-diff-origin-head" && echo yes || echo no)" "no"
check "restore twice" "$(run --restore)" "1 base-diff: nothing to restore"

check "focus" "$(run --base develop --name Shop --focus)" "0 origin/HEAD now points at refs/heads/develop. Undo: base-diff --restore"
check "open asked with focus" "$(head -1 "$LOG")" "open preview=no focus=1"
check "existing review focuses" "$(run --base develop --focus)" "0"

check "missing base" "$(run --base nope)" "1 base-diff: no branch or tag named nope"
check "base is the branch itself" "$(run --base feature)" "1 base-diff: feature is the branch to review, pick another base"
check "option as base" "$(run --base --all)" "2 base-diff: not a branch: --all"
check "origin/HEAD unchanged on error" "$(sym)" "refs/heads/develop"

git branch -qD develop
check "remote-only base" "$(run --base develop)" "0 origin/HEAD now points at refs/remotes/origin/develop. Undo: base-diff --restore"
run --restore >/dev/null

git tag v1 HEAD~1
check "tag as base" "$(run --base v1)" "0 origin/HEAD now points at refs/tags/v1. Undo: base-diff --restore"
run --restore >/dev/null
sha=$(git rev-parse HEAD)
check "commit as base" "$(run --base "$sha")" "1 base-diff: no branch or tag named $sha"

mkdir "$work/plain"
check "not a repository" "$(run "$work/plain")" "1 base-diff: not a git working tree: $work/plain"
check "missing folder" "$(run "$work/gone")" "1 base-diff: no such directory: $work/gone"
check "folder with a space" "$(run "$work/my repo" --base main | head -c1)" "0"

git worktree add -q "$work/tree" -b other main
check "worktree" "$(run "$work/tree" --base main | head -c1)" "0"
check "worktree branch named" "$(sed -n 2p "$LOG")" "$(oc "$work/tree")|other|"
git -C "$work/tree" switch -q --detach
check "detached HEAD" "$(run "$work/tree" --base main)" "1 base-diff: no branch is checked out in $(oc "$work/tree")"

git init -q -b main "$work/local"
git -C "$work/local" commit -q --allow-empty -m root
git -C "$work/local" switch -q --orphan lone
check "no commits" "$(run "$work/local" --base main)" "1 base-diff: lone has no commits"
git -C "$work/local" commit -q --allow-empty -m y
check "no shared history" "$(run "$work/local" --base main)" "1 base-diff: no shared history with main"

rm -f "$work/state"
check "keep error is reported" "$(STUB_KEEP='error: the review closed before it could move to its tab' run --base main | tail -1)" "1 base-diff: the review closed before it could move to its tab"
check "outside a Tern pane" "$(env -u TERN_WINDOW_SOCKET -u TERN_PANE_SOCKET /usr/bin/env PATH="$work/bin:$PATH" "$cli" --base develop 2>&1 || true)" "base-diff: run this in a Tern pane"
rm -f "$work/state"
check "from a daemon pane without window socket" "$(env -u TERN_WINDOW_SOCKET TERN_PANE_SOCKET=x /usr/bin/env PATH="$work/bin:$PATH" "$cli" >/dev/null 2>&1 && echo open || echo refused)" "open"
rm -f "$work/state"
check "failed open names the error" "$(STUB_CTL=fail run --base main | head -1)" "1 base-diff: Tern could not load the repository: {\"ok\":false,\"error\":\"no git block\"}"
check "origin/HEAD has the base after a failed open" "$(sym)" "refs/heads/main"
check "restore after a failed open" "$(run --restore)" "0 origin/HEAD is back to unset"

exit $failed
