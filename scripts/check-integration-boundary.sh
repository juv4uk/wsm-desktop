#!/usr/bin/env bash
# Байти, а не локаль: джерела й документи - KOI8-U, ╕ grep у UTF-8
# локал╕ вважав би ╖х дв╕йковими (docs/encoding/KOI8U-MIGRATION-MAP.md).
LC_ALL=C; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Reject newly introduced legacy runner/build infrastructure before merge.
set -euo pipefail

fail() {
  printf 'INTEGRATION_BOUNDARY_FAIL: %s\n' "$*" >&2
  exit 1
}

BASE_SHA="${POLICY_BASE_SHA:-}"
if [[ "${GITHUB_EVENT_NAME:-}" == "pull_request" ]]; then
  # GitHub checks out a synthetic PR merge commit. Its first parent is the
  # current target branch tip; pull_request.base.sha can be stale for PRs
  # that were opened before main advanced.
  MERGE_BASE="$(git rev-parse --verify 'HEAD^1^{commit}' 2>/dev/null || true)"
  if [[ -n "$MERGE_BASE" ]]; then
    BASE_SHA="$MERGE_BASE"
  fi
fi
if [[ -z "$BASE_SHA" || "$BASE_SHA" =~ ^0{40}$ ]]; then
  BASE_SHA="$(git rev-parse HEAD^ 2>/dev/null)" ||
    fail "cannot resolve a base commit for this run"
fi

if ! git cat-file -e "${BASE_SHA}^{commit}" 2>/dev/null; then
  git fetch --no-tags --depth=1 origin "$BASE_SHA" >/dev/null ||
    fail "cannot fetch policy base commit $BASE_SHA"
fi

HEAD_SHA="${POLICY_HEAD_SHA:-$(git rev-parse HEAD)}"
if ! git cat-file -e "${HEAD_SHA}^{commit}" 2>/dev/null; then
  git fetch --no-tags --depth=1 origin "$HEAD_SHA" >/dev/null ||
    fail "cannot fetch policy head commit $HEAD_SHA"
fi

WORKFLOW_DIFF="$(git diff --unified=0 "$BASE_SHA" "$HEAD_SHA" -- .github/workflows)"
# Перекодування ц╕лого дерева не дода╓ нових команд: рядок, який п╕сля
# приведення до UTF-8 зб╕га╓ться з вилученим рядком того самого дифу, - це
# той самий рядок в ╕ншому кодуванн╕, а не нова команда.
# Рядок може бути вже UTF-8 (базова верс╕я файла) або KOI8-U (наша). Вал╕дний
# UTF-8 лиша╓мо як ╓, ╕накше перекодову╓мо з KOI8-U - ╕накше базова сторона
# дифу перетворилася б удруге й н╕коли не зб╕глася б ╕з нашою.
to_utf8() {
  local s
  s=$(cat)
  if printf '%s' "$s" | iconv -f UTF-8 -t UTF-8 >/dev/null 2>&1; then
    printf '%s\n' "$s"
  else
    printf '%s\n' "$s" | iconv -f KOI8-U -t UTF-8//TRANSLIT 2>/dev/null || printf '%s\n' "$s"
  fi
}
# Приведення рядка до ╓диного вигляду: типограф╕ку, якою перекодовування
# зам╕ню╓ символи поза KOI8-U, поверта╓мо до т╕╓╖ само╖ ASCII-форми на обох
# боках дифу. ╤накше кожен перекодований рядок виглядав би новим.
normalize() {
  to_utf8 | sed \
    -e 's/\xe2\x80\x94/-/g' -e 's/\xe2\x80\x93/-/g' \
    -e 's/\xc2\xab/"/g' -e 's/\xc2\xbb/"/g' \
    -e 's/\xe2\x80\x9c/"/g' -e 's/\xe2\x80\x9d/"/g' \
    -e "s/\xe2\x80\x99/'/g" -e "s/\xca\xbc/'/g" \
    -e 's/\xe2\x80\xa6/.../g' \
    -e 's/\xe2\x86\x92/->/g' -e 's/\xe2\x86\x90/<-/g' \
    -e 's/\xe2\x86\x91/^/g' -e 's/\xe2\x86\x93/v/g' \
    -e 's/\xc3\x97/x/g' -e 's/\xe2\x84\x96/N/g' \
    -e 's/\xc2\xa7/#/g' -e 's/\xe2\x89\xa0/!=/g' -e 's/\xc2\xb1/+-/g' \
    -e 's/\xe2\x80\xa2/*/g' -e 's/\xc2\xb7/*/g' -e 's/\xe2\x88\xa9/\&/g' \
    -e 's/\xe2\x82\xac/EUR/g' -e 's/\xe2\x88\x92/-/g'
}
net_added() { # net_added "ДИФ"
  local added removed
  added=$(printf '%s\n' "$1" | sed -n '/^+[^+]/s/^+//p' | normalize | sort || true)
  removed=$(printf '%s\n' "$1" | sed -n '/^-[^-]/s/^-//p' | normalize | sort || true)
  comm -23 <(printf '%s\n' "$added") <(printf '%s\n' "$removed") || true
}
ADDED_WORKFLOW_LINES="$(
  net_added "$WORKFLOW_DIFF" |
    grep -Ev '^[[:space:]]*#' || true
)"
ADDED_WORKFLOWS="$(git diff --diff-filter=A --name-only "$BASE_SHA" "$HEAD_SHA" -- .github/workflows)"
ALL_DIFF="$(git diff --unified=0 "$BASE_SHA" "$HEAD_SHA" -- . \
  ':(exclude)scripts/check-integration-boundary.sh' \
  ':(exclude)tests/test-integration-boundary.sh')"
ALL_ADDED_LINES="$(net_added "$ALL_DIFF")"
RUNNER_DIFF="$(git diff --unified=0 "$BASE_SHA" "$HEAD_SHA" -- .github/workflows Makefile ':(glob)**/Makefile' ':(glob)**/*.sh' \
  ':(exclude)tests/test-integration-boundary.sh' \
  ':(exclude)scripts/check-integration-boundary.sh')"
RUNNER_ADDED_LINES="$(net_added "$RUNNER_DIFF")"
VIOLATIONS=()

# Split executable names in source so this checker can be audited by the runner guard.
PYTHON_NAME=py''thon
AWK_NAME=a''wk
PIP_NAME=p''ip

record_matches() {
  local description="$1"
  local pattern="$2"
  local matches
  matches="$(printf '%s\n' "$ADDED_WORKFLOW_LINES" | grep -Ei "$pattern" || true)"
  if [[ -n "$matches" ]]; then
    VIOLATIONS+=("$description"$'\n'"$matches")
  fi
}

# The canonical package workflow must execute the real native Pascal manager.
if [[ ! -f .github/workflows/bazar.yml ]] ||
   ! grep -Fq 'make -C tools/pascal bazar' .github/workflows/bazar.yml ||
   ! grep -Fq 'tools/pascal/bazar test' .github/workflows/bazar.yml; then
  VIOLATIONS+=("The canonical Bazar/FPC package workflow is missing or no longer builds and tests Bazar.")
fi

# Deleted legacy workflows must not be reintroduced under their old names.
while IFS= read -r workflow; do
  [[ -z "$workflow" ]] && continue
  case "$workflow" in
    .github/workflows/fpc-trunk-build.yml|\
    .github/workflows/fpc-wasip1.yml|\
    .github/workflows/h170-gp107-release.yml|\
    .github/workflows/substitutes.yml|\
    .github/workflows/wasi-smoke.yml|\
    .github/workflows/guix-profile-evaluation.yml)
      VIOLATIONS+=("Retired workflow reintroduced: $workflow")
      ;;
  esac
done <<< "$ADDED_WORKFLOWS"

# New hosted workflow commands may not reintroduce Python or Guix runtime jobs.
record_matches "New Python runner command or setup action:" \
  "actions/setup-${PYTHON_NAME}@|(^|[[:space:]])${PYTHON_NAME}(3([.][0-9]+)?)?[[:space:]]+(-m([[:space:]]|$)|-[[:space:]]*<<|scripts/|tests/)"
record_matches "New Guix runtime/build/package command:" \
  '(^|[[:space:]])guix[[:space:]]+(time-machine|system|build|pull|install|archive|publish|--version)|guix-daemon|apt-get[[:space:]]+install[^#]*[[:space:]]guix([[:space:]]|$)|systemctl[[:space:]]+enable[^#]*guix'

# Preserve the shared Bazar Pascal unit search path in each touched workflow
# that relied on it before this change. Removing an obsolete compile line is OK
# when the final workflow still has the path in its active FPC commands.
while IFS= read -r workflow; do
  [[ -z "$workflow" || ! -f "$workflow" ]] && continue
  if git show "$BASE_SHA:$workflow" 2>/dev/null | grep -F -- '-Futools/pascal' >/dev/null; then
    if ! grep -F -- '-Futools/pascal' "$workflow" >/dev/null; then
      VIOLATIONS+=("The changed workflow lost every Bazar Pascal unit search path (-Futools/pascal): $workflow")
    fi
  fi
done <<< "$(git diff --name-only "$BASE_SHA" "$HEAD_SHA" -- .github/workflows)"

# The primary FPC workflow must not be downgraded to bootstrap FPC 3.2.2.
if ! git diff --quiet "$BASE_SHA" "$HEAD_SHA" -- .github/workflows/fpc-build.yml; then
  FPC_BUILD_DIFF="$(git diff --unified=0 "$BASE_SHA" "$HEAD_SHA" -- .github/workflows/fpc-build.yml)"
  FPC_BUILD_ADDITIONS="$(
    printf '%s\n' "$FPC_BUILD_DIFF" |
      sed -n '/^+[^+]/s/^+//p' |
      grep -Ev '^[[:space:]]*#' || true
  )"
  if printf '%s\n' "$FPC_BUILD_ADDITIONS" | grep -Eq '3\.2\.2'; then
    VIOLATIONS+=("The primary FPC build workflow was changed to include bootstrap-only version 3.2.2.")
  fi
fi

# No new Python files or Python/AWK/pip execution in runner scripts/Makefiles.
new_python_files="$(git diff --diff-filter=A --name-only "$BASE_SHA" "$HEAD_SHA" -- '*.py' || true)"
if [[ -n "$new_python_files" ]]; then
  VIOLATIONS+=("Do not add new Python runner/test files; use FPC or shell:"$'\n'"$new_python_files")
fi

new_python_commands="$(
  printf '%s\n' "$RUNNER_ADDED_LINES" |
    grep -Ei "(^|[[:space:]])${PYTHON_NAME}(3([.][0-9]+)?)?[[:space:]]+(-m([[:space:]]|$)|-[[:space:]]*<<|scripts/|tests/)" || true
)"
if [[ -n "$new_python_commands" ]]; then
  VIOLATIONS+=("Do not add Python execution commands to runner scripts, Makefiles or workflows:"$'\n'"$new_python_commands")
fi

new_awk_commands="$(
  printf '%s\n' "$RUNNER_ADDED_LINES" |
    grep -Ei "(^|[[:space:];|&])(${AWK_NAME}|g${AWK_NAME}|m${AWK_NAME})([[:space:]]|$)|\|[[:space:]]*(${AWK_NAME}|g${AWK_NAME}|m${AWK_NAME})([[:space:]]|$)" || true
)"
if [[ -n "$new_awk_commands" ]]; then
  VIOLATIONS+=("Do not add AWK execution commands to runner scripts, Makefiles or workflows:"$'\n'"$new_awk_commands")
fi

new_pip_commands="$(
  printf '%s\n' "$RUNNER_ADDED_LINES" |
    grep -Ei "(^|[[:space:];|&])${PIP_NAME}([0-9]+)?[[:space:]]+install([[:space:]]|$)" || true
)"
if [[ -n "$new_pip_commands" ]]; then
  VIOLATIONS+=("Do not add Pip package-install commands to runner scripts, Makefiles or workflows:"$'\n'"$new_pip_commands")
fi

# Preserve internal wsm_* names; reject only retired public spellings/identities.
legacy_names="$(
  printf '%s\n' "$ALL_ADDED_LINES" |
    grep -E 'Vishnia|LicenseRef-Volnist([^o]|$)' || true
)"
if [[ -n "$legacy_names" ]]; then
  VIOLATIONS+=("New retired spelling/license identifier (use Vyshnia and LicenseRef-VOLNOSTI):"$'\n'"$legacy_names")
fi

# Existing files may still carry historical labels; prevent new additions instead.
if ! grep -Fq "Публ╕чне ╕м'я про╓кту - \`WSM Desktop\`" AGENTS.md; then
  VIOLATIONS+=("AGENTS.md must declare WSM Desktop as the public project identity.")
fi
if ! grep -Fq 'Активна л╕н╕я CI - FPC + Bazar' AGENTS.md; then
  VIOLATIONS+=("AGENTS.md must retain the FPC + Bazar active-pipeline contract.")
fi

if ((${#VIOLATIONS[@]} > 0)); then
  printf 'INTEGRATION_BOUNDARY_FAIL: legacy infrastructure reintroduction detected\n\n' >&2
  printf '%s\n\n' "${VIOLATIONS[@]}" >&2
  printf 'Required direction: WSM Desktop + FPC + Bazar. Migrate existing code; do not restore retired runners/jobs.\n' >&2
  exit 1
fi

printf '%s\n' 'INTEGRATION_BOUNDARY_PASS: WSM Desktop + FPC + Bazar; no legacy runner/job reintroduced'
