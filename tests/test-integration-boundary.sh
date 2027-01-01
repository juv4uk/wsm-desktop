#!/usr/bin/env bash
# UTF-8, а не C: джерела в UTF-8,
# тож C-локаль більше не захищає grep, а навпаки ламає вивід програм:
# cwstring під LC_ALL=C транслітерує кирилицю в латинку, і grep не знаходить
# українського тексту в діагностиці.
LC_ALL=C.UTF-8; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Поведінковий тест інтеграційного guard-а на ізольованих Git-репозиторіях.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

fixture="$TMP/repo"
mkdir -p "$fixture/.github/workflows" "$fixture/scripts" "$fixture/tools/pascal" "$fixture/docs/archive"

cp "$ROOT/scripts/check-integration-boundary.sh" "$fixture/scripts/"

cat > "$fixture/docs/archive/AGENTS-2026-12-29.md" <<'DOC'
Публічне ім'я проєкту - `WSM Desktop`.
Активна лінія CI - FPC + Bazar.
DOC

cat >> "$fixture/docs/archive/AGENTS-2026-12-29.md" <<'DOC'
<!-- OWNER-NO-BRANCH-CREATION:BEGIN -->
- Branch creation disabled in this clean fixture.
<!-- OWNER-NO-BRANCH-CREATION:END -->
DOC

cat > "$fixture/.github/workflows/bazar.yml" <<'YAML'
name: Bazar
jobs:
  build:
    steps:
      - run: make -C tools/pascal bazar all
      - run: tools/pascal/bazar test
YAML

cat > "$fixture/.github/workflows/fpc-build.yml" <<'YAML'
name: Free Pascal build
jobs:
  build:
    steps:
      - run: fpc -Futools/pascal tools/pascal/example.pas
YAML

cat > "$fixture/.github/workflows/ui-core.yml" <<'YAML'
name: UI core
jobs:
  build:
    steps:
      - run: fpc ui/src/example.lpr
YAML

cat > "$fixture/README.md" <<'DOC'
WSM Desktop
DOC

git -C "$fixture" init -q
git -C "$fixture" config user.name "VOLNOSTI guard test"
git -C "$fixture" config user.email "guard-test@example.invalid"
git -C "$fixture" add .
git -C "$fixture" commit -qm "fixture baseline"
BASE="$(git -C "$fixture" rev-parse HEAD)"

expect_pass() {
  if ! (cd "$fixture" && POLICY_BASE_SHA="$BASE" bash scripts/check-integration-boundary.sh); then
    printf 'FAIL: clean WSM Desktop/FPC/Bazar baseline was rejected\n' >&2
    exit 1
  fi
  printf 'OK: clean baseline passes\n'
}

expect_reject() {
  local label="$1"
  if (cd "$fixture" && POLICY_BASE_SHA="$BASE" bash scripts/check-integration-boundary.sh >"$TMP/out" 2>&1); then
    printf 'FAIL: guard accepted %s\n' "$label" >&2
    exit 1
  fi
  if ! grep -q 'INTEGRATION_BOUNDARY_FAIL' "$TMP/out"; then
    printf 'FAIL: guard rejected %s for an unrelated reason\n' "$label" >&2
    cat "$TMP/out" >&2
    exit 1
  fi
  printf 'OK: rejected %s\n' "$label"
}

reset_fixture() {
  git -C "$fixture" reset --hard -q "$BASE"
}

commit_fixture() {
  git -C "$fixture" add -A
  git -C "$fixture" commit -qm "fixture violation"
}

expect_pass

reset_fixture
printf '%s\n' '      - run: python3 -m unittest discover -s tests' >> "$fixture/.github/workflows/ui-core.yml"
commit_fixture
expect_reject "Python command in a hosted workflow"

reset_fixture
printf '%s\n' "      - run: awk 'END { print NR }' sample" >> "$fixture/.github/workflows/ui-core.yml"
commit_fixture
expect_reject "AWK command in a hosted workflow"

reset_fixture
printf '%s\n' '      - run: pip install pyyaml' >> "$fixture/.github/workflows/ui-core.yml"
commit_fixture
expect_reject "pip install command in a hosted workflow"

reset_fixture
printf '%s\n' '      - uses: actions/setup-python@v7' >> "$fixture/.github/workflows/ui-core.yml"
commit_fixture
expect_reject "setup-python action"

reset_fixture
cat > "$fixture/.github/workflows/legacy.yml" <<'YAML'
name: Legacy
jobs:
  build:
    steps:
      - run: guix system reconfigure systems/old.scm
YAML
commit_fixture
expect_reject "Guix runtime workflow"

reset_fixture
printf '%s\n' 'fpc-version: 3.2.2' >> "$fixture/.github/workflows/fpc-build.yml"
commit_fixture
expect_reject "primary FPC downgrade"

reset_fixture
sed -i '/-Futools\/pascal/d' "$fixture/.github/workflows/fpc-build.yml"
commit_fixture
expect_reject "removal of Bazar Pascal unit search path"

reset_fixture
mkdir -p "$fixture/tests"
printf '%s\n' '# Python runner test' > "$fixture/tests/new_policy.py"
commit_fixture
expect_reject "new Python test file"

reset_fixture
printf '%s\n' 'Vishnia' >> "$fixture/README.md"
commit_fixture
expect_reject "retired public project spelling"

reset_fixture
cat > "$fixture/.github/workflows/wasi-smoke.yml" <<'YAML'
name: Retired WASI smoke
on: [push]
YAML
commit_fixture
expect_reject "retired workflow reintroduction"

# A long-lived PR can carry main commits merged into its source branch. The
# policy base must be the current main parent of GitHub's synthetic merge ref,
# not the stale base SHA recorded when the PR was opened.
reset_fixture
git -C "$fixture" checkout -qb policy-main "$BASE"
cat > "$fixture/.github/workflows/policy-history.yml" <<'YAML'
name: AWK migration note on the target branch
on: [push]
YAML
commit_fixture
git -C "$fixture" checkout -qb policy-feature "$BASE"
printf '%s\n' 'Feature branch documentation update' >> "$fixture/README.md"
commit_fixture
git -C "$fixture" checkout -q policy-main
git -C "$fixture" merge --no-ff -q policy-feature -m "merge feature branch for policy test"
MERGE_HEAD="$(git -C "$fixture" rev-parse HEAD)"
if ! (
  cd "$fixture"
  GITHUB_EVENT_NAME=pull_request \
    POLICY_BASE_SHA="$BASE" \
    POLICY_HEAD_SHA="$MERGE_HEAD" \
    bash scripts/check-integration-boundary.sh
); then
  printf 'FAIL: stale PR base caused target-branch content to be rechecked\n' >&2
  exit 1
fi
printf 'OK: uses current PR target-branch base\n'

printf 'INTEGRATION-BOUNDARY-SELFTEST-PASS\n'
