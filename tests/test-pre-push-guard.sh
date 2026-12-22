#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Регресія: власницькі Author і Committer збігаються; опублікована історія main не перевіряється повторно.
set -eu

root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
hook="$root/.githooks/pre-push"
commit_msg="$root/.githooks/commit-msg"
pre_commit="$root/.githooks/pre-commit"
installer="$root/scripts/install-git-hooks.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM

# A fresh clone needs one explicit, repeatable hook-installation step.
install_repo="$tmp/install-repo"
mkdir -p "$install_repo/.githooks" "$install_repo/scripts"
cp -p "$pre_commit" "$install_repo/.githooks/pre-commit"
cp -p "$commit_msg" "$install_repo/.githooks/commit-msg"
cp -p "$hook" "$install_repo/.githooks/pre-push"
cp "$root/scripts/clean-commit-message.sh" "$install_repo/scripts/clean-commit-message.sh"
git -C "$install_repo" init -q
(cd "$install_repo" && sh "$installer")
[ "$(git -C "$install_repo" config --local --get core.hooksPath)" = ".githooks" ]
(cd "$install_repo" && sh "$installer" >/dev/null)
git -C "$install_repo" config user.name juv4uk
git -C "$install_repo" config user.email 85576956+juv4uk@users.noreply.github.com
printf '%s\n' payload > "$install_repo/payload.txt"
git -C "$install_repo" add payload.txt
cat > "$tmp/installed-message" <<'EOF'
fix: verify installed hooks

Keep this sentence.
Co-authored-by: Agent <agent@example.invalid>
Generated with Cursor
Powered by Gemini
EOF
git -C "$install_repo" -c core.editor=true commit -F "$tmp/installed-message" >/dev/null
git -C "$install_repo" show -s --format=%B HEAD > "$tmp/installed-result"
if grep -Eiq 'co-authored-by|generated with|powered by|cursor|gemini' "$tmp/installed-result"; then
  echo 'FAIL installed commit-msg hook left automated attribution' >&2
  exit 1
fi
grep -Fq 'Keep this sentence.' "$tmp/installed-result"
git init --bare -q "$tmp/hooks-remote.git"
git -C "$install_repo" remote add origin "$tmp/hooks-remote.git"
git -C "$install_repo" push -q origin HEAD:refs/heads/main
[ -n "$(git --git-dir="$tmp/hooks-remote.git" rev-parse refs/heads/main)" ]
printf '%s\n' 'PASS installed hooks clean a real commit and permit a clean push'

repo="$tmp/repo"
# The code-only identifier is rejected in the commit message before commit creation.
printf '%s\n' 'fix: ordinary owner change' > "$tmp/valid-message"
sh "$commit_msg" "$tmp/valid-message"
printf '%s\n' 'fix: AHAPXICT' > "$tmp/invalid-message"
if sh "$commit_msg" "$tmp/invalid-message" >"$tmp/commit-msg.out" 2>&1; then
  echo 'FAIL commit-msg accepted the code-only identifier' >&2
  exit 1
fi
grep -Fq 'code-only identifier is not permitted' "$tmp/commit-msg.out"
printf '%s\n' 'PASS commit-msg rejects code-only identifier in messages'

# Automated co-author and promotional lines are removed before a new commit is stored.
cat > "$tmp/automated-message" <<'EOF'
fix: ordinary owner change

Keep this useful explanation.
Co-Authored-By: Junie <junie@jetbrains.com>
Generated with Junie
Powered by JetBrains AI
https://junie.jetbrains.com/session/example
juv4uk commented — with [ChatGPT Codex Connector](https://github.com/apps/chatgpt-codex-connector)
Generated with Gemini
Powered by Cursor
Documentation: [Cursor session](https://cursor.com/session/example)
The Codex parser remains a project component.
EOF
sh "$commit_msg" "$tmp/automated-message"
if grep -Eiq '^[[:space:]]*co-authored-by[[:space:]]*:|^[[:space:]]*(generated with|powered by)|chatgpt[[:space:]-]+codex[[:space:]-]+connector|github\.com/apps/chatgpt-codex-connector|gemini|cursor\.com|^[[:space:]]*https?://' "$tmp/automated-message"; then
  echo 'FAIL commit-msg left an automated trailer or promotional link' >&2
  exit 1
fi
grep -Fq 'Keep this useful explanation.' "$tmp/automated-message"
grep -Fq 'The Codex parser remains a project component.' "$tmp/automated-message"
printf '%s\n' 'PASS commit-msg removes co-author and connector promotion; normal text remains'

owner_email=85576956+juv4uk@users.noreply.github.com
mkdir -p "$repo/scripts"
cp "$root/scripts/clean-commit-message.sh" "$repo/scripts/clean-commit-message.sh"
git -C "$repo" init -q
git -C "$repo" config user.name juv4uk
git -C "$repo" config user.email "$owner_email"
git -C "$repo" config init.defaultBranch main
git -C "$repo" branch -M main

# The pre-commit guard accepts only the owner's account for both fields.
(
  cd "$repo"
  GIT_AUTHOR_NAME=juv4uk GIT_AUTHOR_EMAIL="$owner_email" \
  GIT_COMMITTER_NAME=juv4uk GIT_COMMITTER_EMAIL="$owner_email" \
    sh "$pre_commit"
)
if (
  cd "$repo"
  GIT_AUTHOR_NAME=wrong-author GIT_AUTHOR_EMAIL="$owner_email" \
  GIT_COMMITTER_NAME=juv4uk GIT_COMMITTER_EMAIL="$owner_email" \
    sh "$pre_commit"
) >"$tmp/pre-commit-author.out" 2>&1; then
  echo 'FAIL pre-commit accepted a non-owner author' >&2
  exit 1
fi
grep -Fq 'author must be juv4uk' "$tmp/pre-commit-author.out"

if (
  cd "$repo"
  GIT_AUTHOR_NAME=juv4uk GIT_AUTHOR_EMAIL=wrong@example.invalid \
  GIT_COMMITTER_NAME=juv4uk GIT_COMMITTER_EMAIL="$owner_email" \
    sh "$pre_commit"
) >"$tmp/pre-commit-author-email.out" 2>&1; then
  echo 'FAIL pre-commit accepted a non-owner author email' >&2
  exit 1
fi
grep -Fq 'author must be juv4uk' "$tmp/pre-commit-author-email.out"

if (
  cd "$repo"
  GIT_AUTHOR_NAME=juv4uk GIT_AUTHOR_EMAIL="$owner_email" \
  GIT_COMMITTER_NAME=wrong-committer GIT_COMMITTER_EMAIL="$owner_email" \
    sh "$pre_commit"
) >"$tmp/pre-commit-committer.out" 2>&1; then
  echo 'FAIL pre-commit accepted a non-owner committer' >&2
  exit 1
fi
grep -Fq 'committer must be juv4uk' "$tmp/pre-commit-committer.out"
printf '%s\n' 'PASS pre-commit requires juv4uk as both author and committer'

owner_commit() {
  git -C "$repo" "$@"
}

printf '%s\n' base > "$repo/base.txt"
git -C "$repo" add base.txt
owner_commit commit -qm base
base=$(git -C "$repo" rev-parse HEAD)
git -C "$repo" branch feature

# A historical upstream commit already published on main keeps its real identity.
printf '%s\n' published > "$repo/main.txt"
git -C "$repo" add main.txt
GIT_AUTHOR_NAME=upstream-author GIT_AUTHOR_EMAIL=upstream@example.invalid \
GIT_COMMITTER_NAME=upstream-committer GIT_COMMITTER_EMAIL=upstream@example.invalid \
  git -C "$repo" commit -qm 'already published upstream commit'
main_tip=$(git -C "$repo" rev-parse HEAD)
git -C "$repo" update-ref refs/remotes/origin/main "$main_tip"

git -C "$repo" switch -q feature
git -C "$repo" merge --no-ff -qm 'merge main into feature' main
printf '%s\n' valid > "$repo/feature.txt"
git -C "$repo" add feature.txt
owner_commit commit -qm 'valid owner commit'
good_head=$(git -C "$repo" rev-parse HEAD)

# Published main history is not revalidated; the new owner commit is checked.
printf '%s %s %s %s\n' refs/heads/feature "$good_head" \
  refs/heads/feature "$base" |
  (cd "$repo" && "$hook" origin https://example.invalid/repo.git)
printf '%s\n' 'PASS published main history is excluded; new owner commit passes'

expect_push_rejected() {
  label=$1
  expected=$2
  head=$(git -C "$repo" rev-parse HEAD)
  if printf '%s %s %s %s\n' refs/heads/feature "$head" \
    refs/heads/feature "$base" |
    (cd "$repo" && "$hook" origin https://example.invalid/repo.git) \
    >"$tmp/$label.out" 2>&1; then
    echo "FAIL push guard accepted $label" >&2
    exit 1
  fi
  grep -Fq "$expected" "$tmp/$label.out"
  printf 'PASS push guard rejects %s\n' "$label"
}

# Owner name with a foreign email is invalid.
git -C "$repo" reset -q --hard "$good_head"
printf '%s\n' bad > "$repo/bad-author-email.txt"
git -C "$repo" add bad-author-email.txt
GIT_AUTHOR_NAME=juv4uk GIT_AUTHOR_EMAIL=wrong@example.invalid \
  git -C "$repo" commit -qm 'new invalid author email'
expect_push_rejected bad-author-email 'invalid juv4uk author email'

# Owner email with a different name is invalid.
git -C "$repo" reset -q --hard "$good_head"
printf '%s\n' bad > "$repo/bad-author-name.txt"
git -C "$repo" add bad-author-name.txt
GIT_AUTHOR_NAME=wrong-author GIT_AUTHOR_EMAIL="$owner_email" \
  git -C "$repo" commit -qm 'new invalid author name'
expect_push_rejected bad-author-name "unknown author name for the owner's account"

# Owner committer name with a foreign email is invalid.
git -C "$repo" reset -q --hard "$good_head"
printf '%s\n' bad > "$repo/bad-committer-email.txt"
git -C "$repo" add bad-committer-email.txt
GIT_AUTHOR_NAME=juv4uk GIT_AUTHOR_EMAIL="$owner_email" \
GIT_COMMITTER_NAME=juv4uk GIT_COMMITTER_EMAIL=wrong@example.invalid \
  git -C "$repo" commit -qm 'new invalid committer email'
expect_push_rejected bad-committer-email 'invalid juv4uk committer email'

# Owner committer email with a different name is invalid.
git -C "$repo" reset -q --hard "$good_head"
printf '%s\n' bad > "$repo/bad-committer-name.txt"
git -C "$repo" add bad-committer-name.txt
GIT_AUTHOR_NAME=juv4uk GIT_AUTHOR_EMAIL="$owner_email" \
  git -C "$repo" -c user.name=wrong-committer -c user.email="$owner_email" \
    commit -qm 'new invalid committer name'
expect_push_rejected bad-committer-name "unknown committer name for the owner's account"

# A code-only identifier cannot become Git author or committer metadata.
git -C "$repo" reset -q --hard "$good_head"
printf '%s\n' bad > "$repo/code-label-author.txt"
git -C "$repo" add code-label-author.txt
GIT_AUTHOR_NAME=AHAPXICT GIT_AUTHOR_EMAIL="$owner_email" \
  git -C "$repo" commit -qm 'new invalid code-label author'
expect_push_rejected code-label-author 'uses a code-only identifier as Git identity'

# The same identifier must not appear in a commit message.
git -C "$repo" reset -q --hard "$good_head"
printf '%s\n' bad > "$repo/code-label-message.txt"
git -C "$repo" add code-label-message.txt
owner_commit commit -qm 'message contains AHAPXICT'
expect_push_rejected code-label-message 'contains a code-only identifier in its message'

# A real push automatically cleans every outgoing message, preserves file data,
# author/committer metadata, and succeeds on the next push attempt.
git -C "$repo" reset -q --hard "$good_head"
git clone --bare -q "$repo" "$tmp/push-remote.git"
printf '%s\n' trailer > "$repo/trailer.txt"
git -C "$repo" add trailer.txt
GIT_AUTHOR_NAME=juv4uk GIT_AUTHOR_EMAIL="$owner_email" \
GIT_COMMITTER_NAME=juv4uk GIT_COMMITTER_EMAIL="$owner_email" \
  git -C "$repo" -c core.hooksPath=/dev/null commit -qm 'legacy message with automated attribution' \
  -m 'Keep this project explanation.' \
  -m 'Co-authored-by: Another Person <other@example.invalid>' \
  -m 'Generated with Junie' \
  -m 'https://junie.jetbrains.com/session/example'
dirty_head=$(git -C "$repo" rev-parse HEAD)
dirty_tree=$(git -C "$repo" show -s --format=%T "$dirty_head")
dirty_author=$(git -C "$repo" show -s --format='%an <%ae>' "$dirty_head")
dirty_committer=$(git -C "$repo" show -s --format='%cn <%ce>' "$dirty_head")
mkdir -p "$repo/.githooks" "$repo/scripts"
cp -p "$hook" "$repo/.githooks/pre-push"
cp "$root/scripts/clean-commit-message.sh" "$repo/scripts/clean-commit-message.sh"
git -C "$repo" config core.hooksPath .githooks
git -C "$repo" remote add origin "$tmp/push-remote.git"

if git -C "$repo" push -q origin HEAD:refs/heads/feature >"$tmp/first-push.out" 2>&1; then
  echo 'FAIL first push did not stop after cleaning outgoing commit messages' >&2
  exit 1
fi
if ! grep -Fq 'removed advertising and co-author trailers' "$tmp/first-push.out"; then
  echo 'FAIL first push did not run the cleanup hook as expected' >&2
  cat "$tmp/first-push.out" >&2
  exit 1
fi
clean_head=$(git -C "$repo" rev-parse HEAD)
[ "$clean_head" != "$dirty_head" ]
[ "$(git -C "$repo" show -s --format=%T "$clean_head")" = "$dirty_tree" ]
[ "$(git -C "$repo" show -s --format='%an <%ae>' "$clean_head")" = "$dirty_author" ]
[ "$(git -C "$repo" show -s --format='%cn <%ce>' "$clean_head")" = "$dirty_committer" ]
git -C "$repo" show -s --format=%B "$clean_head" > "$tmp/clean-message"
if grep -Eiq 'co-authored-by|generated with|junie\.jetbrains\.com' "$tmp/clean-message"; then
  echo 'FAIL push guard left automated attribution in the rewritten commit' >&2
  exit 1
fi
grep -Fq 'Keep this project explanation.' "$tmp/clean-message"

git -C "$repo" push -q origin HEAD:refs/heads/feature
remote_head=$(git --git-dir="$tmp/push-remote.git" rev-parse refs/heads/feature)
[ "$remote_head" = "$clean_head" ]
printf '%s\n' 'PASS pre-push removes promotional/co-author text and second real push succeeds'
