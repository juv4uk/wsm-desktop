#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Регресія межі push guard: опублікований main не є новим комітом PR.
set -eu

root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
hook="$root/.githooks/pre-push"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
repo="$tmp/repo"
mkdir -p "$repo"
git -C "$repo" init -q
git -C "$repo" config user.name AHAPXICT
git -C "$repo" config user.email 85576956+juv4uk@users.noreply.github.com
git -C "$repo" config init.defaultBranch main
git -C "$repo" branch -M main

printf '%s\n' base > "$repo/base.txt"
git -C "$repo" add base.txt
git -C "$repo" commit -qm base
base=$(git -C "$repo" rev-parse HEAD)
git -C "$repo" branch feature

# Simulate an already-published main commit whose historical metadata is bad.
printf '%s\n' published > "$repo/main.txt"
git -C "$repo" add main.txt
git -C "$repo" -c user.name=AHAPXICT \
  -c user.email=85576956+juv4uk@github.com \
  commit -qm 'already published main commit'
main_tip=$(git -C "$repo" rev-parse HEAD)
git -C "$repo" update-ref refs/remotes/origin/main "$main_tip"

git -C "$repo" switch -q feature
git -C "$repo" merge --no-ff -qm 'merge main into feature' main
printf '%s\n' valid > "$repo/feature.txt"
git -C "$repo" add feature.txt
git -C "$repo" commit -qm 'valid PR commit'
good_head=$(git -C "$repo" rev-parse HEAD)

# This succeeds because the invalid historical commit is already on origin/main.
printf '%s %s %s %s\n' refs/heads/feature "$good_head" \
  refs/heads/feature "$base" |
  (cd "$repo" && "$hook" origin https://example.invalid/repo.git)
printf '%s\n' 'PASS published main history is excluded; new PR commits are checked'

# A newly introduced bad author email must still fail.
printf '%s\n' bad > "$repo/new-bad-author.txt"
git -C "$repo" add new-bad-author.txt
git -C "$repo" -c user.name=AHAPXICT \
  -c user.email=85576956+juv4uk@github.com \
  commit -qm 'new invalid author'
bad_head=$(git -C "$repo" rev-parse HEAD)
if printf '%s %s %s %s\n' refs/heads/feature "$bad_head" \
  refs/heads/feature "$base" |
  (cd "$repo" && "$hook" origin https://example.invalid/repo.git) \
  >"$tmp/author.out" 2>&1; then
  echo 'FAIL new invalid author was accepted' >&2
  exit 1
fi
grep -q 'invalid AHAPXICT author email' "$tmp/author.out"
printf '%s\n' 'PASS new invalid author is rejected'

# A new co-author trailer must still fail independently.
git -C "$repo" reset -q --hard "$good_head"
printf '%s\n' trailer > "$repo/trailer.txt"
git -C "$repo" add trailer.txt
git -C "$repo" commit -qm 'new co-author trailer' \
  -m 'Co-authored-by: Another Person <other@example.invalid>'
trailer_head=$(git -C "$repo" rev-parse HEAD)
if printf '%s %s %s %s\n' refs/heads/feature "$trailer_head" \
  refs/heads/feature "$base" |
  (cd "$repo" && "$hook" origin https://example.invalid/repo.git) \
  >"$tmp/trailer.out" 2>&1; then
  echo 'FAIL new co-author trailer was accepted' >&2
  exit 1
fi
grep -q 'contains a co-author trailer' "$tmp/trailer.out"
printf '%s\n' 'PASS new co-author trailer is rejected'
