#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Машинний запобіжник проти повернення старого бренду й build backend.
set -eu

fail() {
  printf '::error::VOLNOSTI policy: %s\n' "$*" >&2
  exit 1
}

[ -f AGENTS.md ] || fail "AGENTS.md is missing"
[ -f REUSE.toml ] || fail "REUSE.toml is missing"
[ -f .github/workflows/bazar.yml ] || fail "the canonical Bazar workflow is missing"
[ -f .github/workflows/fpc-build.yml ] || fail "the native FPC build workflow is missing"
[ -f .github/workflows/fpc-package.yml ] || fail "the FPC/Bazar package workflow is missing"

grep -Fqx 'SPDX-PackageName = "VOLNOSTI"' REUSE.toml ||
  fail "REUSE package identity must be VOLNOSTI"
if grep -Fq 'SPDX-FileCopyrightText = "2026 WSM Desktop authors"' REUSE.toml; then
  fail "legacy WSM Desktop attribution remains in REUSE.toml"
fi

grep -Fq "Публічне ім'я проєкту" AGENTS.md ||
  fail "AGENTS.md must declare VOLNOSTI as the public project name"
grep -Fqx '# VOLNOSTI — "Vyshnia"' README.en.md ||
  fail "README.en.md must use the VOLNOSTI public identity"
grep -Fq 'Активна лінія CI — FPC + Bazar' AGENTS.md ||
  fail "AGENTS.md must retain the FPC + Bazar active-pipeline contract"

grep -Fqx 'name: Bazar' .github/workflows/bazar.yml ||
  fail "the package job must be named Bazar"
grep -Fq 'make -C tools/pascal bazar' .github/workflows/bazar.yml ||
  fail "Bazar workflow must build the native Pascal package manager"

for source_dir in kernel tools/pascal ui; do
  [ -d "$source_dir" ] || continue
  if grep -R -n -F \
      --include='*.pas' --include='*.pp' --include='*.lpr' \
      'SPDX-FileCopyrightText: 2026 WSM Desktop authors' "$source_dir"; then
    fail "legacy public copyright attribution remains in $source_dir"
  fi
done

# The old backend must not return as an active workflow. Compatibility
# parsers and historical documentation are intentionally outside this scan.
for legacy_workflow in \
  .github/workflows/fpc-trunk-build.yml \
  .github/workflows/h170-gp107-release.yml \
  .github/workflows/substitutes.yml \
  .github/workflows/guix-profile-evaluation.yml; do
  [ ! -e "$legacy_workflow" ] ||
    fail "retired workflow was reintroduced: $legacy_workflow"
done

# Scan active workflow source, not historical docs or interoperability code.
# A comment may describe the retired backend, but executable workflow lines may not invoke it.
if grep -Eni \
  '(^|[^[:alnum:]_])guix[[:space:]]+(time-machine|system|build|pull|archive|publish)([[:space:]]|$)|guix-daemon|apt-get[[:space:]]+install[^#]*[[:space:]]guix([[:space:]]|$)' \
  .github/workflows/*.yml | grep -Ev '^[^:]+:[0-9]+:[[:space:]]*#'; then
  fail "an active workflow invokes the retired Guix build/package backend"
fi

printf '%s\n' 'VOLNOSTI policy OK: VOLNOSTI identity, FPC build, Bazar package job; no active Guix backend.'
