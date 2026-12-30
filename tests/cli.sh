#!/bin/sh
set -eu

cli=$(cd -- "$(dirname "$0")/.." && pwd)/bin/base-diff
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
failed=0

check() {
	if [ "$2" = "$3" ]; then
		echo "ok   $1"
	else
		echo "FAIL $1: expected [$3], got [$2]"
		failed=1
	fi
}
header() { "$cli" --print "$@" 2>&1 | head -2 | paste -sd'|' -; }
files() { "$cli" --print "$@" | sed -n 's/^diff --git a\/.* b\///p' | sort | paste -sd, -; }
fails() { if out=$("$cli" --print "$@" 2>&1); then echo "exit 0"; else echo "$? $out"; fi; }

repo="$work/my repo"
git init -q --bare -b main "$work/origin.git"
git init -q -b main "$repo"
cd "$repo"
echo one >a.txt
mkdir sub
git add . && git commit -qm one
git remote add origin "$work/origin.git"
git push -q origin main
git switch -qc develop
echo dev >dev.txt
git add . && git commit -qm dev
git push -q origin develop
git switch -qc feature
echo two >b.txt
git add . && git commit -qm two

check "default base without origin/HEAD" "$(header .)" "feature|main"
git remote set-head origin develop
check "default base is origin/HEAD" "$(header .)" "feature|origin/develop"
check "chosen base" "$(header . --base develop)" "feature|develop"
check "files since chosen base" "$(files . --base develop)" "b.txt"
check "files since main" "$(files . --base main)" "b.txt,dev.txt"
check "folder with a space" "$(files "$repo" --base develop)" "b.txt"
check "origin/HEAD untouched" "$(git symbolic-ref --short refs/remotes/origin/HEAD)" "origin/develop"

git branch -qD develop
check "remote-only base" "$(header . --base develop)" "feature|origin/develop"

echo three >>a.txt
echo staged >c.txt
git add c.txt
echo new >"new file.txt"
echo skip >ignored.txt
echo ignored.txt >.git/info/exclude
before=$(git status --porcelain)
check "staged, unstaged and untracked" "$(files . --base develop)" "a.txt,b.txt,c.txt,new file.txt"
check "index untouched" "$(git status --porcelain)" "$before"
mkdir -p sub
check "from a subfolder" "$(files sub --base develop)" "a.txt,b.txt,c.txt,new file.txt"

git config diff.noprefix true
git config color.ui always
git config diff.external false
check "user diff settings ignored" "$(files . --base develop)" "a.txt,b.txt,c.txt,new file.txt"
git config --unset diff.external

git worktree add -q "$work/tree" -b other main
echo w >"$work/tree/w.txt"
check "worktree" "$(header "$work/tree" --base main) $(files "$work/tree" --base main)" "other|main w.txt"

git -C "$work/tree" switch -q --detach
check "detached HEAD" "$(header "$work/tree" --base main)" "$(git rev-parse --short main)|main"

check "missing base" "$(fails . --base nope)" "1 base-diff: no branch or commit named nope"
check "option as base" "$(fails . --base --all)" "2 base-diff: not a branch: --all"
mkdir "$work/plain"
check "not a repository" "$(fails "$work/plain")" "1 base-diff: not a git working tree: $work/plain"
check "missing folder" "$(fails "$work/gone")" "1 base-diff: no such directory: $work/gone"

git init -q -b topic "$work/local"
check "no commits" "$(fails "$work/local")" "1 base-diff: no default branch found, pass --base"
git -C "$work/local" commit -q --allow-empty -m x
check "no remote, no default" "$(fails "$work/local")" "1 base-diff: no default branch found, pass --base"
git -C "$work/local" branch main
check "no remote" "$(header "$work/local")" "topic|main"
git -C "$work/local" switch -q --orphan lone
git -C "$work/local" commit -q --allow-empty -m y
check "no shared history" "$(fails "$work/local" --base main)" "1 base-diff: no shared history with main"

check "called from a git hook" "$(GIT_DIR=/nowhere GIT_INDEX_FILE=/nowhere files . --base develop)" "a.txt,b.txt,c.txt,new file.txt"

exit $failed
