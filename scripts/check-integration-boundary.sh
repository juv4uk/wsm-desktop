#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Reject newly introduced legacy CI infrastructure before it reaches main.
set -euo pipefail

BASE_SHA="${POLICY_BASE_SHA:-}"
if [[ -z "$BASE_SHA" || "$BASE_SHA" =~ ^0{40}$ ]]; then
  BASE_SHA="$(git rev-parse HEAD^)"
fi

git fetch --no-tags --depth=1 origin "$BASE_SHA" >/dev/null
DIFF="$(git diff --unified=0 "$BASE_SHA" HEAD -- .github/workflows)"
ADDED="$(printf '%s\n' "$DIFF" | grep -E '^\+[^+]' || true)"
REMOVED="$(printf '%s\n' "$DIFF" | grep -E '^-[^-]' || true)"
ADDED_WORKFLOWS="$(git diff --diff-filter=A --name-only "$BASE_SHA" HEAD -- .github/workflows)"
VIOLATIONS=()

legacy_workflows="$(printf '%s\n' "$ADDED_WORKFLOWS" | grep -Ei '(^|/)guix[^/]*\.(yml|yaml)
reject_added() {
  local description="$1"
  local pattern="$2"
  local matches
  matches="$(printf '%s\n' "$ADDED" | grep -Ei "$pattern" || true)"
  if [[ -n "$matches" ]]; then
    VIOLATIONS+=("$description"$'\n'"$matches")
  fi
}

# The package workflow is Bazar, compiled and tested with Free Pascal.
if [[ ! -f .github/workflows/bazar.yml ]] ||
   ! grep -Fq 'make -C tools/pascal bazar' .github/workflows/bazar.yml ||
   ! grep -Fq 'tools/pascal/bazar test' .github/workflows/bazar.yml; then
  VIOLATIONS+=("The canonical Bazar/FPC package workflow is missing or no longer builds/tests Bazar.")
fi

# Do not reintroduce Python as a hosted runner implementation.
reject_added "New Python runner command or setup action:" 'actions/setup-python@|python(3([.][0-9]+)?)?[[:space:]]+(-m([[:space:]]|$)|-[[:space:]]*<<|scripts/|tests/)'

# Guix may remain documented as historical context or be parsed for file-format
# compatibility by Bazar. It must not return as a CI runtime/job/backend.
reject_added "New Guix CI runtime/job command:" 'guix[[:space:]]+(time-machine|system|build|pull|install|archive|--version)|guix-daemon|apt-get[[:space:]]+install[^#]*[[:space:]]guix|systemctl[[:space:]]+enable[^#]*guix'

# Preserve the FPC unit search path needed by Bazar's shared Pascal modules.
removed_bazar_path="$(printf '%s\n' "$REMOVED" | grep -F -- '-Futools/pascal' || true)"
if [[ -n "$removed_bazar_path" ]]; then
  VIOLATIONS+=("A change removes the Bazar Pascal unit search path (-Futools/pascal):"$'\n'"$removed_bazar_path")
fi

# Reject newly added misspellings and retired license identifiers.
ALL_DIFF="$(git diff --unified=0 "$BASE_SHA" HEAD -- . ':(exclude)scripts/check-integration-boundary.sh')"
ALL_ADDED="$(printf '%s\n' "$ALL_DIFF" | grep -E '^\+[^+]' || true)"
legacy_names="$(printf '%s\n' "$ALL_ADDED" | grep -Ei 'Vishnia|LicenseRef-Volnist' || true)"
if [[ -n "$legacy_names" ]]; then
  VIOLATIONS+=("Newly added retired spelling/license identifier (use Vyshnia and LicenseRef-VOLNOSTI):"$'\n'"$legacy_names")
fi

if (("${#VIOLATIONS[@]}" > 0)); then
  printf 'INTEGRATION_BOUNDARY_FAIL: legacy infrastructure reintroduction detected\n\n'
  printf '%s\n\n' "${VIOLATIONS[@]}"
  printf 'Required direction: VOLNOSTI + FPC + Bazar. Migrate existing code; do not restore retired runners/jobs.\n' >&2
  exit 1
fi

printf 'INTEGRATION_BOUNDARY_PASS: VOLNOSTI + FPC + Bazar; no legacy runner/job reintroduced\n'
 || true)"
if [[ -n "$legacy_workflows" ]]; then
  VIOLATIONS+=("Do not add separate Guix workflows; package CI belongs to Bazar/FPC:"
reject_added() {
  local description="$1"
  local pattern="$2"
  local matches
  matches="$(printf '%s\n' "$ADDED" | grep -Ei "$pattern" || true)"
  if [[ -n "$matches" ]]; then
    VIOLATIONS+=("$description"$'\n'"$matches")
  fi
}

# The package workflow is Bazar, compiled and tested with Free Pascal.
if [[ ! -f .github/workflows/bazar.yml ]] ||
   ! grep -Fq 'make -C tools/pascal bazar' .github/workflows/bazar.yml ||
   ! grep -Fq 'tools/pascal/bazar test' .github/workflows/bazar.yml; then
  VIOLATIONS+=("The canonical Bazar/FPC package workflow is missing or no longer builds/tests Bazar.")
fi

# Do not reintroduce Python as a hosted runner implementation.
reject_added "New Python runner command or setup action:" 'actions/setup-python@|python(3([.][0-9]+)?)?[[:space:]]+(-m([[:space:]]|$)|-[[:space:]]*<<|scripts/|tests/)'

# Guix may remain documented as historical context or be parsed for file-format
# compatibility by Bazar. It must not return as a CI runtime/job/backend.
reject_added "New Guix CI runtime/job command:" 'guix[[:space:]]+(time-machine|system|build|pull|install|archive|--version)|guix-daemon|apt-get[[:space:]]+install[^#]*[[:space:]]guix|systemctl[[:space:]]+enable[^#]*guix'

# Preserve the FPC unit search path needed by Bazar's shared Pascal modules.
removed_bazar_path="$(printf '%s\n' "$REMOVED" | grep -F -- '-Futools/pascal' || true)"
if [[ -n "$removed_bazar_path" ]]; then
  VIOLATIONS+=("A change removes the Bazar Pascal unit search path (-Futools/pascal):"$'\n'"$removed_bazar_path")
fi

# Reject newly added misspellings and retired license identifiers.
ALL_DIFF="$(git diff --unified=0 "$BASE_SHA" HEAD -- . ':(exclude)scripts/check-integration-boundary.sh')"
ALL_ADDED="$(printf '%s\n' "$ALL_DIFF" | grep -E '^\+[^+]' || true)"
legacy_names="$(printf '%s\n' "$ALL_ADDED" | grep -Ei 'Vishnia|LicenseRef-Volnist' || true)"
if [[ -n "$legacy_names" ]]; then
  VIOLATIONS+=("Newly added retired spelling/license identifier (use Vyshnia and LicenseRef-VOLNOSTI):"$'\n'"$legacy_names")
fi

if (("${#VIOLATIONS[@]}" > 0)); then
  printf 'INTEGRATION_BOUNDARY_FAIL: legacy infrastructure reintroduction detected\n\n'
  printf '%s\n\n' "${VIOLATIONS[@]}"
  printf 'Required direction: VOLNOSTI + FPC + Bazar. Migrate existing code; do not restore retired runners/jobs.\n' >&2
  exit 1
fi

printf 'INTEGRATION_BOUNDARY_PASS: VOLNOSTI + FPC + Bazar; no legacy runner/job reintroduced\n'
\n'"$legacy_workflows")
fi

fpc_build_added="$(git diff --unified=0 "$BASE_SHA" HEAD -- .github/workflows/fpc-build.yml | grep -E '^\+[^+]' || true)"
fpc_downgrade="$(printf '%s\n' "$fpc_build_added" | grep -Ei 'FPC[^[:cntrl:]]*3\.2\.2' || true)"
if [[ -n "$fpc_downgrade" ]]; then
  VIOLATIONS+=("The primary FPC build must stay on 3.3.1; 3.2.2 is bootstrap-only:"
reject_added() {
  local description="$1"
  local pattern="$2"
  local matches
  matches="$(printf '%s\n' "$ADDED" | grep -Ei "$pattern" || true)"
  if [[ -n "$matches" ]]; then
    VIOLATIONS+=("$description"$'\n'"$matches")
  fi
}

# The package workflow is Bazar, compiled and tested with Free Pascal.
if [[ ! -f .github/workflows/bazar.yml ]] ||
   ! grep -Fq 'make -C tools/pascal bazar' .github/workflows/bazar.yml ||
   ! grep -Fq 'tools/pascal/bazar test' .github/workflows/bazar.yml; then
  VIOLATIONS+=("The canonical Bazar/FPC package workflow is missing or no longer builds/tests Bazar.")
fi

# Do not reintroduce Python as a hosted runner implementation.
reject_added "New Python runner command or setup action:" 'actions/setup-python@|python(3([.][0-9]+)?)?[[:space:]]+(-m([[:space:]]|$)|-[[:space:]]*<<|scripts/|tests/)'

# Guix may remain documented as historical context or be parsed for file-format
# compatibility by Bazar. It must not return as a CI runtime/job/backend.
reject_added "New Guix CI runtime/job command:" 'guix[[:space:]]+(time-machine|system|build|pull|install|archive|--version)|guix-daemon|apt-get[[:space:]]+install[^#]*[[:space:]]guix|systemctl[[:space:]]+enable[^#]*guix'

# Preserve the FPC unit search path needed by Bazar's shared Pascal modules.
removed_bazar_path="$(printf '%s\n' "$REMOVED" | grep -F -- '-Futools/pascal' || true)"
if [[ -n "$removed_bazar_path" ]]; then
  VIOLATIONS+=("A change removes the Bazar Pascal unit search path (-Futools/pascal):"$'\n'"$removed_bazar_path")
fi

# Reject newly added misspellings and retired license identifiers.
ALL_DIFF="$(git diff --unified=0 "$BASE_SHA" HEAD -- . ':(exclude)scripts/check-integration-boundary.sh')"
ALL_ADDED="$(printf '%s\n' "$ALL_DIFF" | grep -E '^\+[^+]' || true)"
legacy_names="$(printf '%s\n' "$ALL_ADDED" | grep -Ei 'Vishnia|LicenseRef-Volnist' || true)"
if [[ -n "$legacy_names" ]]; then
  VIOLATIONS+=("Newly added retired spelling/license identifier (use Vyshnia and LicenseRef-VOLNOSTI):"$'\n'"$legacy_names")
fi

if (("${#VIOLATIONS[@]}" > 0)); then
  printf 'INTEGRATION_BOUNDARY_FAIL: legacy infrastructure reintroduction detected\n\n'
  printf '%s\n\n' "${VIOLATIONS[@]}"
  printf 'Required direction: VOLNOSTI + FPC + Bazar. Migrate existing code; do not restore retired runners/jobs.\n' >&2
  exit 1
fi

printf 'INTEGRATION_BOUNDARY_PASS: VOLNOSTI + FPC + Bazar; no legacy runner/job reintroduced\n'
\n'"$fpc_downgrade")
fi

reject_added() {
  local description="$1"
  local pattern="$2"
  local matches
  matches="$(printf '%s\n' "$ADDED" | grep -Ei "$pattern" || true)"
  if [[ -n "$matches" ]]; then
    VIOLATIONS+=("$description"$'\n'"$matches")
  fi
}

# The package workflow is Bazar, compiled and tested with Free Pascal.
if [[ ! -f .github/workflows/bazar.yml ]] ||
   ! grep -Fq 'make -C tools/pascal bazar' .github/workflows/bazar.yml ||
   ! grep -Fq 'tools/pascal/bazar test' .github/workflows/bazar.yml; then
  VIOLATIONS+=("The canonical Bazar/FPC package workflow is missing or no longer builds/tests Bazar.")
fi

# Do not reintroduce Python as a hosted runner implementation.
reject_added "New Python runner command or setup action:" 'actions/setup-python@|python(3([.][0-9]+)?)?[[:space:]]+(-m([[:space:]]|$)|-[[:space:]]*<<|scripts/|tests/)'

# Guix may remain documented as historical context or be parsed for file-format
# compatibility by Bazar. It must not return as a CI runtime/job/backend.
reject_added "New Guix CI runtime/job command:" 'guix[[:space:]]+(time-machine|system|build|pull|install|archive|--version)|guix-daemon|apt-get[[:space:]]+install[^#]*[[:space:]]guix|systemctl[[:space:]]+enable[^#]*guix'

# Preserve the FPC unit search path needed by Bazar's shared Pascal modules.
removed_bazar_path="$(printf '%s\n' "$REMOVED" | grep -F -- '-Futools/pascal' || true)"
if [[ -n "$removed_bazar_path" ]]; then
  VIOLATIONS+=("A change removes the Bazar Pascal unit search path (-Futools/pascal):"$'\n'"$removed_bazar_path")
fi

# Reject newly added misspellings and retired license identifiers.
ALL_DIFF="$(git diff --unified=0 "$BASE_SHA" HEAD -- . ':(exclude)scripts/check-integration-boundary.sh')"
ALL_ADDED="$(printf '%s\n' "$ALL_DIFF" | grep -E '^\+[^+]' || true)"
legacy_names="$(printf '%s\n' "$ALL_ADDED" | grep -Ei 'Vishnia|LicenseRef-Volnist' || true)"
if [[ -n "$legacy_names" ]]; then
  VIOLATIONS+=("Newly added retired spelling/license identifier (use Vyshnia and LicenseRef-VOLNOSTI):"$'\n'"$legacy_names")
fi

if (("${#VIOLATIONS[@]}" > 0)); then
  printf 'INTEGRATION_BOUNDARY_FAIL: legacy infrastructure reintroduction detected\n\n'
  printf '%s\n\n' "${VIOLATIONS[@]}"
  printf 'Required direction: VOLNOSTI + FPC + Bazar. Migrate existing code; do not restore retired runners/jobs.\n' >&2
  exit 1
fi

printf 'INTEGRATION_BOUNDARY_PASS: VOLNOSTI + FPC + Bazar; no legacy runner/job reintroduced\n'
