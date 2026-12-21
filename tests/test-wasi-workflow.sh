#!/usr/bin/env bash
set -euo pipefail
root=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
workflow="$root/.github/workflows/fpc-wasi-build.yml"
smoke="$root/scripts/wasi-smoke.sh"
pascal_makefile="$root/tools/pascal/Makefile"
manifest="$root/tools/pascal/wasi-capabilities.json"
test -f "$workflow" && test -f "$smoke" && test -f "$pascal_makefile" && test -f "$manifest"
forbidden="$(printf 'Was%s' 'mtime')"
if grep -qi "$forbidden" "$workflow" "$smoke" "$pascal_makefile" "$manifest"; then
  echo "non-native WASM engine found in active WSM path" >&2
  exit 1
fi
grep -Fq 'tools/pascal/wsm_wasi_run.pas' "$workflow"
grep -Fq 'build/fpc/wsm_wasi_run' "$workflow"
grep -Fq -- '--runner build/fpc/wsm_wasi_run' "$workflow"
grep -Fq 'vy_wasm' "$smoke"
grep -Fq 'vy_wasi' "$smoke"
grep -Fq 'wsm-wasi-run' "$pascal_makefile"
grep -Fq '"engine": "vy_wasm"' "$manifest"
grep -Fq 'fpc_wasi_sha256=cc672814036883fe44942e0413b1c876b2bf09c062514fb85a7149b9b923182d' "$workflow"
fpc_verify_line=$(grep -nF '"$fpc_wasi_sha256" /tmp/fpc-wasi.tar.gz | sha256sum --check --status' "$workflow" | cut -d: -f1)
fpc_extract_line=$(grep -nF 'tar -xzf /tmp/fpc-wasi.tar.gz' "$workflow" | cut -d: -f1)
test "$fpc_verify_line" -lt "$fpc_extract_line"
printf '%s\n' 'WASI_EMBEDDED_RUNNER_WORKFLOW_GUARD_PASS'
