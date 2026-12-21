#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Регресія межі push guard: автор і комітер розділені; опублікований main не є новим комітом PR.
set -eu

root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
hook="$root/.githooks/pre-push"
pre_commit="$root/.githooks/pre-commit"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
repo="$tmp/repo"
owner_email=85576956+juv4uk@users.noreply.github.com
mkdir -p "$repo"
git -C "$repo" init -q
git -C "$repo" config user.name juv4uk
git -C "$repo" config user.email "$owner_email"
git -C "$repo" config init.defaultBranch main
git -C "$repo" branch -M main

# The pre-commit guard accepts AHAPXICT as author and juv4uk as committer.
(
  cd "$repo"
  GIT_AUTHOR_NAME=AHAPXICT GIT_AUTHOR_EMAIL="$owner_email" \
  GIT_COMMITTER_NAME=juv4uk GIT_COMMITTER_EMAIL="$owner_email" \
    sh "$pre_commit"
)
if (
  cd "$repo"
  GIT_AUTHOR_NAME=wrong-author GIT_AUTHOR_EMAIL="$owner_email" \
  GIT_COMMITTER_NAME=juv4uk GIT_COMMITTER_EMAIL="$owner_email" \
    sh "$pre_commit"
) >"$tmp/pre-commit-author.out" 2>&1; then
  echo 'FAIL pre-commit accepted a non-AHAPXICT author' >&2
  exit 1
fi
grep -q 'author must be AHAPXICT' "$tmp/pre-commit-author.out"
if (
  cd "$repo"
  GIT_AUTHOR_NAME=AHAPXICT GIT_AUTHOR_EMAIL="$owner_email" \
  GIT_COMMITTER_NAME=wrong-committer GIT_COMMITTER_EMAIL="$owner_email" \
    sh "$pre_commit"
) >"$tmp/pre-commit-committer.out" 2>&1; then
  echo 'FAIL pre-commit accepted a non-owner committer' >&2
  exit 1
fi
grep -q 'committer must be juv4uk' "$tmp/pre-commit-committer.out"
printf '%s\n' 'PASS pre-commit keeps AHAPXICT author separate from juv4uk committer'

owner_commit() {
  GIT_AUTHOR_NAME=AHAPXICT GIT_AUTHOR_EMAIL="$owner_email" git -C "$repo" "$@"
}

printf '%s\n' base > "$repo/base.txt"
git -C "$repo" add base.txt
owner_commit commit -qm base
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
GIT_AUTHOR_NAME=AHAPXICT GIT_AUTHOR_EMAIL="$owner_email" \
  git -C "$repo" merge --no-ff -qm 'merge main into feature' main
printf '%s\n' valid > "$repo/feature.txt"
git -C "$repo" add feature.txt
owner_commit commit -qm 'valid PR commit'
good_head=$(git -C "$repo" rev-parse HEAD)

# This succeeds because the invalid historical commit is already on origin/main.
printf '%s %s %s %s\n' refs/heads/feature "$good_head" \
  refs/heads/feature "$base" |
  (cd "$repo" && "$hook" origin https://example.invalid/repo.git)
printf '%s\n' 'PASS published main history is excluded; new owner commits use split identity'

# A new invalid author email must still fail.
printf '%s\n' bad > "$repo/new-bad-author.txt"
git -C "$repo" add new-bad-author.txt
GIT_AUTHOR_NAME=AHAPXICT GIT_AUTHOR_EMAIL=85576956+juv4uk@github.com \
  git -C "$repo" commit -qm 'new invalid author'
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

# A wrong committer identity must fail even when the author identity is valid.
git -C "$repo" reset -q --hard "$good_head"
printf '%s\n' bad > "$repo/new-bad-committer.txt"
git -C "$repo" add new-bad-committer.txt
GIT_AUTHOR_NAME=AHAPXICT GIT_AUTHOR_EMAIL="$owner_email" \
  git -C "$repo" -c user.name=wrong-committer -c user.email="$owner_email" \
  commit -qm 'new invalid committer'
bad_committer_head=$(git -C "$repo" rev-parse HEAD)
if printf '%s %s %s %s\n' refs/heads/feature "$bad_committer_head" \
  refs/heads/feature "$base" |
  (cd "$repo" && "$hook" origin https://example.invalid/repo.git) \
  >"$tmp/committer.out" 2>&1; then
  echo 'FAIL new invalid committer was accepted' >&2
  exit 1
fi
grep -q 'unknown committer name' "$tmp/committer.out"
printf '%s\n' 'PASS new invalid committer is rejected'

# A new co-author trailer must still fail independently.
git -C "$repo" reset -q --hard "$good_head"
printf '%s\n' trailer > "$repo/trailer.txt"
git -C "$repo" add trailer.txt
owner_commit commit -qm 'new co-author trailer' \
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
