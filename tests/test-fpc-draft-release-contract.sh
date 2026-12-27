#!/usr/bin/env bash
# UTF-8, а не C: джерела в UTF-8,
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
PACKAGE="$ROOT/.github/workflows/fpc-package.yml"

for file in "$BUILD" "$RELEASE" "$PACKAGE"; do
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
Образи для флешки (звичайний і пробний USB)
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

# The workflow token is read-only. Publishing reuses the shared repository owner token
# already used by Bazar cache and package-complexity; never fall back to GITHUB_TOKEN.
grep -Fq 'permissions:' "$RELEASE"
grep -Fq '  actions: read' "$RELEASE"
grep -Fq '  contents: read' "$RELEASE"
if grep -Fq '  contents: write' "$RELEASE"; then
  echo "DRAFT_RELEASE_CONTRACT_FAIL: GITHUB_TOKEN must not receive contents: write" >&2
  exit 1
fi
grep -Fq 'GH_TOKEN: ${{ secrets.WSM_OWNER_GITHUB_TOKEN }}' "$RELEASE" || {
  echo "DRAFT_RELEASE_CONTRACT_FAIL: publishing must use the shared WSM_OWNER_GITHUB_TOKEN directly" >&2
  exit 1
}
if grep -Fq 'WSM_RELEASE_TOKEN' "$RELEASE"; then
  echo "DRAFT_RELEASE_CONTRACT_FAIL: do not introduce a separate WSM_RELEASE_TOKEN; reuse WSM_OWNER_GITHUB_TOKEN" >&2
  exit 1
fi
if grep -Fq 'secrets.WSM_OWNER_GITHUB_TOKEN || github.token' "$RELEASE"; then
  echo "DRAFT_RELEASE_CONTRACT_FAIL: publishing must never fall back to GITHUB_TOKEN" >&2
  exit 1
fi
if grep -Fq 'RELEASE_TOKEN_SOURCE:' "$RELEASE"; then
  echo "DRAFT_RELEASE_CONTRACT_FAIL: old token-source fallback logic must be removed" >&2
  exit 1
fi
grep -Fq 'Не налаштовано спільний Actions secret WSM_OWNER_GITHUB_TOKEN' "$RELEASE" || {
  echo "DRAFT_RELEASE_CONTRACT_FAIL: missing publishing secret must fail with a clear message" >&2
  exit 1
}
grep -Fq 'token_login="$(gh api user --jq .login)"' "$RELEASE" || {
  echo "DRAFT_RELEASE_CONTRACT_FAIL: publishing token owner must be verified" >&2
  exit 1
}
grep -Fq '[[ "$token_login" == "juv4uk" ]]' "$RELEASE" || {
  echo "DRAFT_RELEASE_CONTRACT_FAIL: publishing token must belong to juv4uk" >&2
  exit 1
}
grep -Fq 'Contents: read/write' "$RELEASE"
grep -Fq 'Workflows: read/write' "$RELEASE"

# The FPC package publisher uses the same single owner credential.
grep -Fq 'GH_TOKEN: ${{ secrets.WSM_OWNER_GITHUB_TOKEN }}' "$PACKAGE" || {
  echo "DRAFT_RELEASE_CONTRACT_FAIL: FPC package must reuse WSM_OWNER_GITHUB_TOKEN" >&2
  exit 1
}
if grep -Fq 'WSM_RELEASE_TOKEN' "$PACKAGE"; then
  echo "DRAFT_RELEASE_CONTRACT_FAIL: a separate FPC release token is forbidden" >&2
  exit 1
fi
grep -Fq 'token_login="$(gh api user --jq .login)"' "$PACKAGE" || {
  echo "DRAFT_RELEASE_CONTRACT_FAIL: FPC publisher must verify token owner" >&2
  exit 1
}
grep -Fq '[[ "$token_login" == "juv4uk" ]]' "$PACKAGE" || {
  echo "DRAFT_RELEASE_CONTRACT_FAIL: FPC token must belong to juv4uk" >&2
  exit 1
}

# Validate the ref returned by tag creation directly, without a second read.
grep -Fq 'tag_json="$(gh api --method POST "repos/$GITHUB_REPOSITORY/git/refs"' "$RELEASE" || {
  echo "DRAFT_RELEASE_CONTRACT_FAIL: use the exact tag-creation response" >&2
  exit 1
}
grep -Fq 'target type=$tag_type sha=$tag_sha' "$RELEASE" || {
  echo "DRAFT_RELEASE_CONTRACT_FAIL: show the actual tag target on mismatch" >&2
  exit 1
}

# A change in the release pipeline must rebuild the source ISO and QEMU evidence.
draft_filter_count="$(grep -Fc '      - ".github/workflows/fpc-draft-release.yml"' "$BUILD")"
[[ "$draft_filter_count" -eq 2 ]] || {
  echo "DRAFT_RELEASE_CONTRACT_FAIL: release workflow must trigger FPC build on push and pull_request" >&2
  exit 1
}

# The released ISO must keep the build-time identity, not the source commit time,
# and that exact timestamped filename must be uploaded as a release asset.
grep -Fq 'select(.name == $name) | .created_at' "$RELEASE" || {
  echo "DRAFT_RELEASE_CONTRACT_FAIL: ISO filename timestamp must come from the ISO artifact created_at" >&2
  exit 1
}
grep -Fq 'iso_stamp="${built_utc:0:10}T${built_utc:11:2}-${built_utc:14:2}-${built_utc:17:2}Z"' "$RELEASE" || {
  echo "DRAFT_RELEASE_CONTRACT_FAIL: ISO timestamp must be the build artifact UTC time" >&2
  exit 1
}
grep -Fq 'iso_asset_name=wsm-fpc-uefi-preview-%s.iso' "$RELEASE" || {
  echo "DRAFT_RELEASE_CONTRACT_FAIL: timestamped ISO asset name is missing" >&2
  exit 1
}
if grep -Fq 'iso_stamp="${commit_utc:' "$RELEASE"; then
  echo "DRAFT_RELEASE_CONTRACT_FAIL: source commit time must not name the built ISO" >&2
  exit 1
fi
grep -Fq 'cp "$RUNNER_TEMP/wsm-fpc-iso/wsm-fpc-uefi-preview.iso" "$assets/$ISO_ASSET_NAME"' "$RELEASE" || {
  echo "DRAFT_RELEASE_CONTRACT_FAIL: exact timestamped ISO must be staged for the release" >&2
  exit 1
}
grep -Fq 'sed -i "s|wsm-fpc-uefi-preview' "$RELEASE" && \
  grep -Fq '|$ISO_ASSET_NAME|g" "$assets/SHA256SUMS"' "$RELEASE" || {
  echo "DRAFT_RELEASE_CONTRACT_FAIL: release SHA256SUMS must name the timestamped ISO asset" >&2
  exit 1
}
grep -Fq '"$ASSETS_DIR/$ISO_ASSET_NAME"' "$RELEASE" || {
  echo "DRAFT_RELEASE_CONTRACT_FAIL: gh release create must upload the timestamped ISO asset" >&2
  exit 1
}
grep -Fq 'опублікований файл — \`$ISO_ASSET_NAME\`' "$RELEASE" || {
  echo "DRAFT_RELEASE_CONTRACT_FAIL: release notes must identify the exact ISO asset name" >&2
  exit 1
}

# ISO не має таблиці розділів і на флешку напряму не пишеться, тож чернетка несе
# готові образи: звичайний і пробний USB. Обидва з того самого прогону.
for asset in '"$ASSETS_DIR/$STICK_ASSET_NAME"' '"$ASSETS_DIR/$TRIAL_ASSET_NAME"'; do
  grep -Fq -- "$asset" "$RELEASE" || {
    echo "DRAFT_RELEASE_CONTRACT_FAIL: USB stick image is not uploaded: $asset" >&2
    exit 1
  }
done
grep -Fq 'sha256sum --check STICK-SHA256SUMS' "$RELEASE" || {
  echo "DRAFT_RELEASE_CONTRACT_FAIL: stick images must be checksum-verified" >&2
  exit 1
}
grep -Fq 'uefi_disk_image_sha256=' "$RELEASE" || {
  echo "DRAFT_RELEASE_CONTRACT_FAIL: the plain stick image must be the one inside the verified ISO" >&2
  exit 1
}
grep -Fq 'USB_TRIAL_IMAGE:' "$BUILD" || {
  echo "DRAFT_RELEASE_CONTRACT_FAIL: the trial image must pass the QEMU USB scenarios" >&2
  exit 1
}

echo "DRAFT_RELEASE_CONTRACT_PASS: exact FPC + QEMU artifact contract and owner-token path"
