#!/usr/bin/env bash
set -euo pipefail
root=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
workflow="$root/.github/workflows/fpc-wasi-build.yml"
smoke="$root/scripts/wasi-smoke.sh"
pascal_makefile="$root/tools/pascal/Makefile"
manifest="$root/tools/pascal/wasi-capabilities.json"
lock="$root/tools/pascal/fpc-trunk.lock"
float_checker="$root/tests/check-wasi-float.sh"
float_test="$root/tests/test-wasi-float-check.sh"
float_fixtures="$root/tests/fixtures/wasi-float"
test -f "$workflow" && test -f "$smoke" && test -f "$pascal_makefile" && test -f "$manifest" && test -f "$lock"
test -f "$float_checker" && test -f "$float_test"
test -f "$float_fixtures/float.wat"
test -f "$float_fixtures/memory-copy-fill.wat"
test -f "$float_fixtures/integer-immediate.wat"
test -f "$float_fixtures/simd-float.wat"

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
grep -Fq 'wabt' "$workflow"
grep -Fq 'bash tests/test-wasi-float-check.sh' "$workflow"
grep -Fq 'Report float types and opcodes in WASI modules' "$workflow"
grep -Fq 'bash tests/check-wasi-float.sh --report "$module"' "$workflow"
grep -Fq 'make -C "$rtl_objpas" all' "$workflow"
grep -Fq 'fpmkunit="$FPC_SOURCE_DIR/packages/fpmkunit"' "$workflow"
grep -Fq 'make -C "$fpmkunit" bootstrap FPC="$FPC_SOURCE_DIR/compiler/ppc"' "$workflow"
grep -Fq 'test -s "$fpmkunit_ppu"' "$workflow"
grep -Fq 'fpmkunit_units="$(dirname "$fpmkunit_ppu")"' "$workflow"
grep -Fq 'OPT="-O- -Fu$fpmkunit_units"' "$workflow"
grep -Fq 'CREATESMART=1 LINKSMART=1 PP="$bootstrap_fpc"' "$workflow"
grep -Fq 'CREATESMART=1 LINKSMART=1 OPT="-O- -Fu$fpmkunit_units"' "$workflow"
grep -Fq -- '-Ur -Xs -CX -O2 -n' "$workflow"
grep -Fq 'unit_args+=("-Twasip1" "-Pwasm32" "-Mobjfpc" "-Sh" "-Xe" "-XX" "-O2" "-dWSM_WASI"' "$workflow"
grep -Fq 'WASIFLAGS ?= -Twasip1 -Pwasm32 -Mobjfpc -Sh -Xe -XX -k--gc-sections -O2 -vewn -dWSM_WASI' "$pascal_makefile"
grep -Fq 'compile_fcl_base_unit contnrs.pp' "$workflow"
grep -Fq 'compile_json_unit fpjson.pp' "$workflow"
grep -Fq 'FPC_RTL_OBJPAS_UNITDIR' "$workflow"
grep -Fq 'FPC_FCL_BASE_UNITDIR' "$workflow"
grep -Fq 'FPC_JSON_UNITDIR' "$workflow"
grep -Fq -- '-Fu$FPCUNITROOT/wasm32-wasip1' "$workflow"
grep -Fq '"-k--gc-sections"' "$workflow"
# Кожен каталог, куди fpc кладе юніти (-FU) або виконуваний файл (-FE), має
# бути створений раніше в тому самому файлі. Інакше крок падає на «Can't
# create object file: <dir>/<unit>.o (error code: 2)», і збій виглядає як
# відмова компілятора, а не як відсутній каталог. Саме так #3055 лишив
# `main` червоним на `build/fpc-float`: крок оголошений report-only, а падав
# не звіт, а mkdir, якого не було. Каталоги, зібрані зі змінних, не
# перевіряються: їхній шлях відомий лише під час виконання.
missing_dirs=""
for dir in $(grep -oE -- '-(FU|FE)[A-Za-z0-9_./-]+' "$workflow" \
  | sed -E 's/^-(FU|FE)//' | sort -u); do
  if ! grep -F -- 'mkdir -p ' "$workflow" | grep -Fqw -- "$dir"; then
    missing_dirs="$missing_dirs $dir"
  fi
done
if [ -n "$missing_dirs" ]; then
  echo "workflow writes units or binaries into directories it never creates:$missing_dirs" >&2
  exit 1
fi
grep -Fq 'mkdir -p build/fpc build/fpc-float' "$workflow"
printf '%s\n' 'WASI_NATIVE_CROSS_COMPILER_WORKFLOW_GUARD_PASS'
