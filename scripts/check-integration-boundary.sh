#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Reject newly introduced legacy runner/build infrastructure before merge.
set -euo pipefail

fail() {
  printf 'INTEGRATION_BOUNDARY_FAIL: %s\n' "$*" >&2
  exit 1
}

BASE_SHA="${POLICY_BASE_SHA:-}"
if [[ -z "$BASE_SHA" || "$BASE_SHA" =~ ^0{40}$ ]]; then
  BASE_SHA="$(git rev-parse HEAD^ 2>/dev/null)" ||
    fail "cannot resolve a base commit for this run"
fi

if ! git cat-file -e "${BASE_SHA}^{commit}" 2>/dev/null; then
  git fetch --no-tags --depth=1 origin "$BASE_SHA" >/dev/null ||
    fail "cannot fetch policy base commit $BASE_SHA"
fi

WORKFLOW_DIFF="$(git diff --unified=0 "$BASE_SHA" HEAD -- .github/workflows)"
ADDED_WORKFLOW_LINES="$(
  printf '%s\n' "$WORKFLOW_DIFF" |
    sed -n '/^+[^+]/s/^+//p' |
    grep -Ev '^[[:space:]]*#' || true
)"
ADDED_WORKFLOWS="$(git diff --diff-filter=A --name-only "$BASE_SHA" HEAD -- .github/workflows)"
ALL_DIFF="$(git diff --unified=0 "$BASE_SHA" HEAD -- . \
  ':(exclude)scripts/check-integration-boundary.sh' \
  ':(exclude)tests/test-integration-boundary.sh')"
ALL_ADDED_LINES="$(
  printf '%s\n' "$ALL_DIFF" |
    sed -n '/^+[^+]/s/^+//p'
)"
RUNNER_DIFF="$(git diff --unified=0 "$BASE_SHA" HEAD -- .github/workflows Makefile ':(glob)**/Makefile' ':(glob)**/*.sh' \
  ':(exclude)tests/test-integration-boundary.sh')"
RUNNER_ADDED_LINES="$(
  printf '%s\n' "$RUNNER_DIFF" |
    sed -n '/^+[^+]/s/^+//p'
)"
VIOLATIONS=()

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
  'actions/setup-python@|(^|[[:space:]])python(3([.][0-9]+)?)?[[:space:]]+(-m([[:space:]]|$)|-[[:space:]]*<<|scripts/|tests/)'
record_matches "New Guix runtime/build/package command:" \
  '(^|[[:space:]])guix[[:space:]]+(time-machine|system|build|pull|install|archive|publish|--version)|guix-daemon|apt-get[[:space:]]+install[^#]*[[:space:]]guix([[:space:]]|$)|systemctl[[:space:]]+enable[^#]*guix'

# Preserve the shared Bazar Pascal unit search path in each touched workflow
# that relied on it before this change. Removing one obsolete compile line is OK
# when the final workflow still has the path in its active FPC commands.
while IFS= read -r workflow; do
  [[ -z "$workflow" || ! -f "$workflow" ]] && continue
  if git show "$BASE_SHA:$workflow" 2>/dev/null | grep -F -- '-Futools/pascal' >/dev/null; then
    if ! grep -F -- '-Futools/pascal' "$workflow" >/dev/null; then
      VIOLATIONS+=("The changed workflow lost every Bazar Pascal unit search path (-Futools/pascal): $workflow")
    fi
  fi
done <<< "$(git diff --name-only "$BASE_SHA" HEAD -- .github/workflows)"

# The primary FPC workflow must not be downgraded to bootstrap FPC 3.2.2.
if ! git diff --quiet "$BASE_SHA" HEAD -- .github/workflows/fpc-build.yml; then
  FPC_BUILD_DIFF="$(git diff --unified=0 "$BASE_SHA" HEAD -- .github/workflows/fpc-build.yml)"
  FPC_BUILD_ADDITIONS="$(
    printf '%s\n' "$FPC_BUILD_DIFF" |
      sed -n '/^+[^+]/s/^+//p' |
      grep -Ev '^[[:space:]]*#' || true
  )"
  if printf '%s\n' "$FPC_BUILD_ADDITIONS" | grep -Eq '3\.2\.2'; then
    VIOLATIONS+=("The primary FPC build workflow was changed to include bootstrap-only version 3.2.2.")
  fi
fi

# No new Python files or Python execution commands in runner scripts/Makefiles.
new_python_files="$(git diff --diff-filter=A --name-only "$BASE_SHA" HEAD -- '*.py' || true)"
if [[ -n "$new_python_files" ]]; then
  VIOLATIONS+=("Do not add new Python runner/test files; use FPC, shell, Guile or jq:"$'\n'"$new_python_files")
fi
new_python_commands="$(
  printf '%s\n' "$RUNNER_ADDED_LINES" |
    grep -Ei '(^|[[:space:]])python(3([.][0-9]+)?)?[[:space:]]+(-m([[:space:]]|$)|-[[:space:]]*<<|scripts/|tests/)' || true
)"
if [[ -n "$new_python_commands" ]]; then
  VIOLATIONS+=("Do not add Python execution commands to runner scripts, Makefiles or workflows:"$'\n'"$new_python_commands")
fi

new_awk_commands="$(
  printf '%s\n' "$RUNNER_ADDED_LINES" |
    grep -Ei '(^|[[:space:];|&])(awk|gawk|mawk)([[:space:]]|$)|\|[[:space:]]*(awk|gawk|mawk)([[:space:]]|$)' || true
)"
if [[ -n "$new_awk_commands" ]]; then
  VIOLATIONS+=("Do not add AWK execution commands to runner scripts, Makefiles or workflows:"$'\n'"$new_awk_commands")
fi

new_pip_commands="$(
  printf '%s\n' "$RUNNER_ADDED_LINES" |
    grep -Ei '(^|[[:space:];|&])pip([0-9]+)?[[:space:]]+install([[:space:]]|$)' || true
)"
if [[ -n "$new_pip_commands" ]]; then
  VIOLATIONS+=("Do not add pip package-install commands to runner scripts, Makefiles or workflows:"$'\n'"$new_pip_commands")
fi

legacy_names="$(
  printf '%s\n' "$ALL_ADDED_LINES" |
    grep -Ei 'Vishnia|LicenseRef-Volnist|WSM Desktop|Volnist' || true
)"
if [[ -n "$legacy_names" ]]; then
  VIOLATIONS+=("New retired spelling/license identifier (use Vyshnia and LicenseRef-VOLNOSTI):"$'\n'"$legacy_names")
fi

# Existing files may still carry historical labels; prevent new additions instead.
# The public-name migration is tracked separately and must not block unrelated repairs.
if ! grep -Fq "Публічне ім'я проєкту" AGENTS.md; then
  VIOLATIONS+=("AGENTS.md must declare VOLNOSTI as the public project identity.")
fi
if ! grep -Fq 'Активна лінія CI — FPC + Bazar' AGENTS.md; then
  VIOLATIONS+=("AGENTS.md must retain the FPC + Bazar active-pipeline contract.")
fi

if (("${#VIOLATIONS[@]}" > 0)); then
  printf 'INTEGRATION_BOUNDARY_FAIL: legacy infrastructure reintroduction detected\n\n' >&2
  printf '%s\n\n' "${VIOLATIONS[@]}" >&2
  printf 'Required direction: VOLNOSTI + FPC + Bazar. Migrate existing code; do not restore retired runners/jobs.\n' >&2
  exit 1
fi

printf '%s\n' 'INTEGRATION_BOUNDARY_PASS: VOLNOSTI + FPC + Bazar; no legacy runner/job reintroduced'
\n'"$new_python_commands")
fi

new_awk_commands="$(
  printf '%s\n' "$RUNNER_ADDED_LINES" |
    grep -Ei '(^|[[:space:];|&])(awk|gawk|mawk)([[:space:]]|$)|\|[[:space:]]*(awk|gawk|mawk)([[:space:]]|$)' || true
)"
if [[ -n "$new_awk_commands" ]]; then
  VIOLATIONS+=("Do not add AWK execution commands to runner scripts, Makefiles or workflows:"
legacy_names="$(
  printf '%s\n' "$ALL_ADDED_LINES" |
    grep -Ei 'Vishnia|LicenseRef-Volnist|WSM Desktop|Volnist' || true
)"
if [[ -n "$legacy_names" ]]; then
  VIOLATIONS+=("New retired spelling/license identifier (use Vyshnia and LicenseRef-VOLNOSTI):"$'\n'"$legacy_names")
fi

# Existing files may still carry historical labels; prevent new additions instead.
# The public-name migration is tracked separately and must not block unrelated repairs.
if ! grep -Fq "Публічне ім'я проєкту" AGENTS.md; then
  VIOLATIONS+=("AGENTS.md must declare VOLNOSTI as the public project identity.")
fi
if ! grep -Fq 'Активна лінія CI — FPC + Bazar' AGENTS.md; then
  VIOLATIONS+=("AGENTS.md must retain the FPC + Bazar active-pipeline contract.")
fi

if (("${#VIOLATIONS[@]}" > 0)); then
  printf 'INTEGRATION_BOUNDARY_FAIL: legacy infrastructure reintroduction detected\n\n' >&2
  printf '%s\n\n' "${VIOLATIONS[@]}" >&2
  printf 'Required direction: VOLNOSTI + FPC + Bazar. Migrate existing code; do not restore retired runners/jobs.\n' >&2
  exit 1
fi

printf '%s\n' 'INTEGRATION_BOUNDARY_PASS: VOLNOSTI + FPC + Bazar; no legacy runner/job reintroduced'
\n'"$new_awk_commands")
fi

new_pip_commands="$(
  printf '%s\n' "$RUNNER_ADDED_LINES" |
    grep -Ei '(^|[[:space:];|&])pip([0-9]+)?[[:space:]]+install([[:space:]]|$)' || true
)"
if [[ -n "$new_pip_commands" ]]; then
  VIOLATIONS+=("Do not add pip package-install commands to runner scripts, Makefiles or workflows:"
legacy_names="$(
  printf '%s\n' "$ALL_ADDED_LINES" |
    grep -Ei 'Vishnia|LicenseRef-Volnist|WSM Desktop|Volnist' || true
)"
if [[ -n "$legacy_names" ]]; then
  VIOLATIONS+=("New retired spelling/license identifier (use Vyshnia and LicenseRef-VOLNOSTI):"$'\n'"$legacy_names")
fi

# Existing files may still carry historical labels; prevent new additions instead.
# The public-name migration is tracked separately and must not block unrelated repairs.
if ! grep -Fq "Публічне ім'я проєкту" AGENTS.md; then
  VIOLATIONS+=("AGENTS.md must declare VOLNOSTI as the public project identity.")
fi
if ! grep -Fq 'Активна лінія CI — FPC + Bazar' AGENTS.md; then
  VIOLATIONS+=("AGENTS.md must retain the FPC + Bazar active-pipeline contract.")
fi

if (("${#VIOLATIONS[@]}" > 0)); then
  printf 'INTEGRATION_BOUNDARY_FAIL: legacy infrastructure reintroduction detected\n\n' >&2
  printf '%s\n\n' "${VIOLATIONS[@]}" >&2
  printf 'Required direction: VOLNOSTI + FPC + Bazar. Migrate existing code; do not restore retired runners/jobs.\n' >&2
  exit 1
fi

printf '%s\n' 'INTEGRATION_BOUNDARY_PASS: VOLNOSTI + FPC + Bazar; no legacy runner/job reintroduced'
\n'"$new_pip_commands")
fi

# Preserve internal wsm_* names; reject only retired public spellings/identities.
legacy_names="$(
  printf '%s\n' "$ALL_ADDED_LINES" |
    grep -Ei 'Vishnia|LicenseRef-Volnist|WSM Desktop|Volnist' || true
)"
if [[ -n "$legacy_names" ]]; then
  VIOLATIONS+=("New retired spelling/license identifier (use Vyshnia and LicenseRef-VOLNOSTI):"$'\n'"$legacy_names")
fi

# Existing files may still carry historical labels; prevent new additions instead.
# The public-name migration is tracked separately and must not block unrelated repairs.
if ! grep -Fq "Публічне ім'я проєкту" AGENTS.md; then
  VIOLATIONS+=("AGENTS.md must declare VOLNOSTI as the public project identity.")
fi
if ! grep -Fq 'Активна лінія CI — FPC + Bazar' AGENTS.md; then
  VIOLATIONS+=("AGENTS.md must retain the FPC + Bazar active-pipeline contract.")
fi

if (("${#VIOLATIONS[@]}" > 0)); then
  printf 'INTEGRATION_BOUNDARY_FAIL: legacy infrastructure reintroduction detected\n\n' >&2
  printf '%s\n\n' "${VIOLATIONS[@]}" >&2
  printf 'Required direction: VOLNOSTI + FPC + Bazar. Migrate existing code; do not restore retired runners/jobs.\n' >&2
  exit 1
fi

printf '%s\n' 'INTEGRATION_BOUNDARY_PASS: VOLNOSTI + FPC + Bazar; no legacy runner/job reintroduced'
