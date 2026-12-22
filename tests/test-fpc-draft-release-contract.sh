#!/usr/bin/env bash
# UTF-8, а не C: джерела вже UTF-8 (docs/encoding/KOI8U-MIGRATION-MAP.md),
# тож C-локаль більше не захищає grep, а навпаки ламає вивід програм:
# cwstring під LC_ALL=C транслітерує кирилицю в латинку, і grep не знаходить
# українського тексту в діагностиці.
LC_ALL=C.UTF-8; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Узгоджує release gate з реальною структурою FPC/OVMF workflow.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD="$ROOT/.github/workflows/fpc-build.yml"
RELEASE="$ROOT/.github/workflows/fpc-draft-release.yml"

for file in "$BUILD" "$RELEASE"; do
  if [[ ! -s "$file" ]]; then
    echo "DRAFT_RELEASE_CONTRACT_FAIL: missing $file" >&2
    exit 1
  fi
done

for job in \
  "Compile Pascal programs with FPC 3.3.1" \
  "OVMF/QEMU ISO acceptance (CD-ROM + TCG)"; do
  grep -Fq "name: $job" "$BUILD" || {
    echo "DRAFT_RELEASE_CONTRACT_FAIL: build job missing: $job" >&2
    exit 1
  }
  grep -Fq "select(.name == \"$job\")" "$RELEASE" || {
    echo "DRAFT_RELEASE_CONTRACT_FAIL: release gate selects wrong job: $job" >&2
    exit 1
  }
done

while IFS= read -r step; do
  [[ -n "$step" ]] || continue
  grep -Fq -- "- name: $step" "$BUILD" || {
    echo "DRAFT_RELEASE_CONTRACT_FAIL: source workflow step missing: $step" >&2
    exit 1
  }
  grep -Fq "\"$step\"" "$RELEASE" || {
    echo "DRAFT_RELEASE_CONTRACT_FAIL: release gate expects stale step: $step" >&2
    exit 1
  }
done <<'STEPS'
Enforce FPC/Bash-only hosted runner commands
Install pinned Free Pascal toolchain
Build every program
Fetch checksum-pinned FPC x86_64-embedded
Compile the shared UI dependency boundary for x86_64-embedded
Compile Ukrainian Pascal projection with pinned FPC 3.3.1
Compile and link freestanding K0 UEFI image
Package the compiled K0 as a UEFI El Torito ISO
Upload ISO package for independent QEMU acceptance
Verify the exact ISO artifact and its provenance
Boot that ISO through OVMF/TCG and run kernel acceptance
Require complete ISO boot evidence
Upload ISO boot evidence
STEPS

grep -Fq 'name: wsm-fpc-iso-${{ github.run_id }}' "$BUILD"
grep -Fq 'name: wsm-qemu-iso-acceptance-${{ github.run_id }}' "$BUILD"
grep -Fq 'iso_artifact="wsm-fpc-iso-$SOURCE_RUN_ID"' "$RELEASE"
grep -Fq 'qemu_artifact="wsm-qemu-iso-acceptance-$SOURCE_RUN_ID"' "$RELEASE"

# A cancelled source has no build/QEMU evidence and must never enter the release job.
grep -Fq "github.event_name == 'workflow_dispatch' && github.ref == 'refs/heads/main'" "$RELEASE" || {
  echo "DRAFT_RELEASE_CONTRACT_FAIL: manual dispatch must remain limited to main" >&2
  exit 1
}
grep -Fq "github.event.workflow_run.conclusion == 'success')" "$RELEASE" || {
  echo "DRAFT_RELEASE_CONTRACT_FAIL: automatic release must require successful FPC run" >&2
  exit 1
}
if grep -Fq "github.event.workflow_run.conclusion == 'cancelled'" "$RELEASE"; then
  echo "DRAFT_RELEASE_CONTRACT_FAIL: cancelled source must skip the release job" >&2
  exit 1
fi
grep -Fq '[[ "$conclusion" == "success" ]] || {' "$RELEASE" || {
  echo "DRAFT_RELEASE_CONTRACT_FAIL: manual/source validation must fail closed on non-success" >&2
  exit 1
}
if grep -Fq '[[ "$conclusion" == "success" || "$conclusion" == "cancelled" ]]' "$RELEASE"; then
  echo "DRAFT_RELEASE_CONTRACT_FAIL: source validation must reject cancelled runs" >&2
  exit 1
fi

# Пін може бути тегом (@v8) або повним SHA (сорокасимвольний хеш): дерево
# перейшло на SHA-піни, щоб дія не підмінилась під тим самим тегом.
download_count="$(grep -Ec 'uses: actions/download-artifact@(v8|[0-9a-f]{40})' "$RELEASE")"
if (( download_count < 2 )); then
  echo "DRAFT_RELEASE_CONTRACT_FAIL: ISO and QEMU artifacts must be downloaded separately" >&2
  exit 1
fi

for marker in \
  'acceptance_result=PASS' \
  'frame_golden=PASS' \
  'qemu_acceleration=tcg,thread=single' \
  'boot_media=cdrom-iso' \
  'image_sha256=$actual_sha'; do
  grep -Fq "$marker" "$RELEASE" || {
    echo "DRAFT_RELEASE_CONTRACT_FAIL: QEMU evidence check missing: $marker" >&2
    exit 1
  }
done

grep -Fq -- '--draft' "$RELEASE"
grep -Fq -- '--prerelease' "$RELEASE"
# Чернетка створюється рівно один раз на тег, а відмова API лишає причину в
# лозі: інакше повторний прогін падає голим "HTTP 403" без діагностики.
grep -Fq 'if gh release view "$RELEASE_TAG" --repo "$GITHUB_REPOSITORY" >/dev/null 2>&1; then' "$RELEASE" || {
  echo "DRAFT_RELEASE_CONTRACT_FAIL: release step is not idempotent per tag" >&2
  exit 1
}
grep -Fq 'Потрібен contents: write для github.token' "$RELEASE" || {
  echo "DRAFT_RELEASE_CONTRACT_FAIL: release step hides the API refusal" >&2
  exit 1
}
echo "DRAFT_RELEASE_CONTRACT_PASS: exact FPC + QEMU artifact contract"
