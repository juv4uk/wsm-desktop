#!/usr/bin/env bash
set -euo pipefail
root=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
workflow="$root/.github/workflows/fpc-wasi-build.yml"
smoke="$root/scripts/wasi-smoke.sh"
pascal_makefile="$root/tools/pascal/Makefile"
manifest="$root/tools/pascal/wasi-capabilities.json"
lock="$root/tools/pascal/fpc-trunk.lock"
test -f "$workflow" && test -f "$smoke" && test -f "$pascal_makefile" && test -f "$manifest" && test -f "$lock"

forbidden="$(printf 'Was%s' 'mtime')"
if grep -qi "$forbidden" "$workflow" "$smoke" "$pascal_makefile" "$manifest"; then
  echo "non-native WASM engine found in active WSM path" >&2
  exit 1
fi
grep -Fq 'tools/pascal/fpc-trunk.lock' "$workflow"
grep -Fq 'git -C "$source_dir" fetch --quiet --depth 1 "$source_repository" "$source_commit"' "$workflow"
grep -Fq 'sh scripts/check-fpc-encoding-policy.sh "$source_dir"' "$workflow"
grep -Fq 'make -C "$source_dir" compiler_cycle NoNativeBinaries=1' "$workflow"
grep -Fq 'FORCE_NATIVE_BINARIES=1 EXEEXT= OS_TARGET=wasip1 CPU_TARGET=wasm32' "$workflow"
grep -Fq 'FORCE_NATIVE_BINARIES prevents' "$workflow"
grep -Fq "file \"\$cross\" | grep -q 'ELF'" "$workflow"
grep -Fq 'test "$compiler_version" = "$source_version"' "$workflow"
grep -Fq 'NoNativeBinaries still skips the unnecessary guest compiler (.wasm)' "$workflow"
grep -Fq 'rtl/units/wasm32-wasip1' "$workflow"
grep -Fq -- "-name '*.ppu'" "$workflow"
grep -Fq 'Підсумувати причину збою' "$workflow"
grep -Fq 'echo "FPC_SOURCE_DIR=$source_dir" >> "$GITHUB_ENV"' "$workflow"
grep -Fq 'tools/pascal/wsm_wasi_run.pas' "$workflow"
grep -Fq 'build/fpc/wsm_wasi_run' "$workflow"
grep -Fq -- '--runner build/fpc/wsm_wasi_run' "$workflow"
grep -Fq 'vy_wasm' "$smoke"
grep -Fq 'vy_wasi' "$smoke"
grep -Fq 'wsm-wasi-run' "$pascal_makefile"
grep -Fq '"engine": "vy_wasm"' "$manifest"
grep -Fq 'commit=4720c138a5d86132488bbcde0c652d6dbab4155e' "$lock"
grep -Fq 'Build the minimal FCL units required by WSM JSON readers' "$workflow"
grep -Fq 'compile_json_unit fpjson.pp' "$workflow"
grep -Fq 'compile_json_unit jsonparser.pp' "$workflow"
grep -Fq 'bash tests/test-wasi-workflow.sh' "$workflow"
grep -Fq 'make -C "$rtl_objpas" all' "$workflow"
grep -Fq 'compile_fcl_base_unit contnrs.pp' "$workflow"
grep -Fq 'compile_json_unit fpjson.pp' "$workflow"
grep -Fq 'FPC_RTL_OBJPAS_UNITDIR' "$workflow"
grep -Fq 'FPC_FCL_BASE_UNITDIR' "$workflow"
grep -Fq 'FPC_JSON_UNITDIR' "$workflow"
grep -Fq -- '-Fu$FPCUNITROOT/wasm32-wasip1' "$workflow"
printf '%s\n' 'WASI_NATIVE_CROSS_COMPILER_WORKFLOW_GUARD_PASS'
