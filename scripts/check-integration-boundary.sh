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
REMOVED_WORKFLOW_LINES="$(
  printf '%s\n' "$WORKFLOW_DIFF" |
    sed -n '/^-[^-]/s/^-//p' |
    grep -Ev '^[[:space:]]*#' || true
)"
ADDED_WORKFLOWS="$(git diff --diff-filter=A --name-only "$BASE_SHA" HEAD -- .github/workflows)"
ALL_DIFF="$(git diff --unified=0 "$BASE_SHA" HEAD -- . ':(exclude)scripts/check-integration-boundary.sh')"
ALL_ADDED_LINES="$(
  printf '%s\n' "$ALL_DIFF" |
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

# A Bazar package job is mandatory. It must build and exercise the native
# Pascal package manager; merely naming a job "Bazar" is not sufficient.
if [[ ! -f .github/workflows/bazar.yml ]] ||
   ! grep -Fq 'make -C tools/pascal bazar' .github/workflows/bazar.yml ||
   ! grep -Fq 'tools/pascal/bazar test' .github/workflows/bazar.yml; then
  VIOLATIONS+=("The canonical Bazar/FPC package workflow is missing or no longer builds and tests Bazar.")
fi

# Retired standalone workflows may not be reintroduced. Historical docs and
# NAR/narinfo compatibility code are deliberately outside this check.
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

# New hosted runner code must not bring Python back.
record_matches "New Python runner command or setup action:" \
  'actions/setup-python@|(^|[[:space:]])python(3([.][0-9]+)?)?[[:space:]]+(-m([[:space:]]|$)|-[[:space:]]*<<|scripts/|tests/)'

# Guix remains historical/interoperability context, not an active runner,
# build backend, package manager or substitute publisher.
record_matches "New Guix runtime/build/package command:" \
  '(^|[[:space:]])guix[[:space:]]+(time-machine|system|build|pull|install|archive|publish|--version)|guix-daemon|apt-get[[:space:]]+install[^#]*[[:space:]]guix([[:space:]]|$)|systemctl[[:space:]]+enable[^#]*guix'

# Keep the shared native Bazar Pascal units visible to every relevant FPC
# compile invocation. A comment-only deletion does not count as a violation.
removed_bazar_path="$(
  printf '%s\n' "$REMOVED_WORKFLOW_LINES" |
    grep -F -- '-Futools/pascal' || true
)"
if [[ -n "$removed_bazar_path" ]]; then
  VIOLATIONS+=("A change removes the Bazar Pascal unit search path (-Futools/pascal):"$'\n'"$removed_bazar_path")
fi

# The primary native FPC workflow must not be downgraded to the bootstrap
# compiler. FPC 3.2.2 is allowed only in the explicitly separate bootstrap
# and Bazar workflows.
FPC_BUILD_ADDITIONS="$(
  printf '%s\n' "$ADDED_WORKFLOW_LINES" |
    grep -E '^[[:space:]]*' || true
)"
if git diff --quiet "$BASE_SHA" HEAD -- .github/workflows/fpc-build.yml; then
  :
else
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

# Reject new retired public branding/license spellings without renaming
# internal wsm_* identifiers, ABI names or historical references.
new_python_files="$(git diff --diff-filter=A --name-only "$BASE_SHA" HEAD -- '*.py')"
if [[ -n "$new_python_files" ]]; then
  VIOLATIONS+=("Do not add new Python runner/test files; implement new tooling in FPC, Guile, shell or jq:"if [[ -n "$legacy_names" ]]; then
  VIOLATIONS+=("New retired spelling/license identifier (use Vyshnia and LicenseRef-VOLNOSTI):"$'\n'"$legacy_names")
fi

if (("${#VIOLATIONS[@]}" > 0)); then
  printf 'INTEGRATION_BOUNDARY_FAIL: legacy infrastructure reintroduction detected\n\n' >&2
  printf '%s\n\n' "${VIOLATIONS[@]}" >&2
  printf 'Required direction: VOLNOSTI + FPC + Bazar. Migrate existing code; do not restore retired runners/jobs.\n' >&2
  exit 1
fi

printf '%s\n' 'INTEGRATION_BOUNDARY_PASS: VOLNOSTI + FPC + Bazar; no legacy runner/job reintroduced'
\n'"$new_python_files")
fi
new_python_commands="$(
  printf '%s\n' "$ALL_ADDED_LINES" |
    grep -Ei '(^|[[:space:]])python(3([.][0-9]+)?)?[[:space:]]+(-m([[:space:]]|$)|-[[:space:]]*<<|scripts/|tests/)' || true
)"
if [[ -n "$new_python_commands" ]]; then
  VIOLATIONS+=("Do not add Python execution commands to new runner scripts, Makefiles or workflows:"if [[ -n "$legacy_names" ]]; then
  VIOLATIONS+=("New retired spelling/license identifier (use Vyshnia and LicenseRef-VOLNOSTI):"$'\n'"$legacy_names")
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

legacy_names="$(
  printf '%s\n' "$ALL_ADDED_LINES" |
    grep -Ei 'Vishnia|LicenseRef-Volnist|WSM Desktop|Volnist' || true
)"
if [[ -n "$legacy_names" ]]; then
  VIOLATIONS+=("New retired spelling/license identifier (use Vyshnia and LicenseRef-VOLNOSTI):"$'\n'"$legacy_names")
fi

if (("${#VIOLATIONS[@]}" > 0)); then
  printf 'INTEGRATION_BOUNDARY_FAIL: legacy infrastructure reintroduction detected\n\n' >&2
  printf '%s\n\n' "${VIOLATIONS[@]}" >&2
  printf 'Required direction: VOLNOSTI + FPC + Bazar. Migrate existing code; do not restore retired runners/jobs.\n' >&2
  exit 1
fi

printf '%s\n' 'INTEGRATION_BOUNDARY_PASS: VOLNOSTI + FPC + Bazar; no legacy runner/job reintroduced'
