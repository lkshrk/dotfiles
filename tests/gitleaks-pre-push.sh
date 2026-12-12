#!/bin/sh
set -eu
# A git hook exports these for the real repository; the fixture repositories must not inherit them.
unset $(git rev-parse --local-env-vars)

repo=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
hook=$repo/scripts/gitleaks-pre-push.sh
tmpdir=$(mktemp -d)
trap 'rm -rf "$tmpdir"' EXIT HUP INT TERM

fail() {
  printf 'gitleaks-pre-push: %s\n' "$1" >&2
  exit 1
}

git init -q --bare "$tmpdir/remote.git"
git init -q -b main "$tmpdir/work"
cd "$tmpdir/work"
git config user.email test@example.invalid
git config user.name test
git config commit.gpgsign false
git remote add origin "$tmpdir/remote.git"
echo clean > clean.txt
git add clean.txt
git commit -qm clean
git push -q origin main
base=$(git rev-parse HEAD)
zero=0000000000000000000000000000000000000000

push() {
  printf '%s\n' "$1" | sh "$hook" origin "$tmpdir/remote.git" >"$tmpdir/out" 2>&1
}

echo more > more.txt
git add more.txt
git commit -qm more
clean=$(git rev-parse HEAD)
push "refs/heads/main $clean refs/heads/main $base" || fail 'a clean push was refused'

git switch -qc leak
printf 'token = "%s%s"\n' ghp_ 8kT3vQ9xL2mN7pR4sW6yZ1bC5dF0gH3jK8aE > config.txt
git add config.txt
git commit -qm leak
leak=$(git rev-parse HEAD)
echo after > after.txt
git add after.txt
git commit -qm after
tip=$(git rev-parse HEAD)

push "refs/heads/main $tip refs/heads/main $clean" && fail 'a secret in an earlier pushed commit was not caught'
push "refs/heads/leak $tip refs/heads/leak $zero" && fail 'a secret on a new branch was not caught'
git switch -q main
push "refs/heads/other $tip refs/heads/other $zero
refs/heads/main $clean refs/heads/main $base" && fail 'a secret in one of several pushed refs was not caught'
push "refs/heads/main $clean refs/heads/main $(printf '%040d' 7)" || fail 'a remote tip missing locally must fall back to unpushed commits'
push "(delete) $zero refs/heads/leak $leak" || fail 'deleting a branch was refused'
push "refs/heads/main $clean refs/heads/main $clean" || fail 'an up-to-date ref was refused'
push '' || fail 'an empty push was refused'

printf '%s\n' 'gitleaks-pre-push: clean, leaking, new-branch, multi-ref, unknown-remote, delete and empty pushes passed'
