#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Verify that the compiler it builds can rebuild the same compiler byte-for-byte.
# Stage 0 versus Stage 1 is diagnostic: their ELF layouts may differ.
set -eu

compiler=${1:?usage: $0 COMPILER [SOURCE_DIR [FPC [FPCFLAGS...]]]}
source_dir=${2:-kistochka}
fpc=${3:-}
if [ $# -ge 3 ]; then shift 3; else set --; fi

case "$compiler" in
  /*) ;;
  *) compiler="$(CDPATH= cd -- "$(dirname -- "$compiler")" && pwd)/$(basename -- "$compiler")" ;;
esac
source_dir=$(CDPATH= cd -- "$source_dir" && pwd)

if [ ! -x "$compiler" ]; then
  echo "FAIL: Stage 0 compiler is not executable: $compiler" >&2
  exit 1
fi
if [ ! -f "$source_dir/kistochka.lpr" ]; then
  echo "FAIL: compiler source is missing: $source_dir/kistochka.lpr" >&2
  exit 1
fi

tmp_dir=$(mktemp -d)
trap 'rm -rf "$tmp_dir"' EXIT HUP INT TERM

# Stage 0 is the pinned FPC-built bootstrap compiler.
(
  cd "$source_dir"
  "$compiler" --diag -o "$tmp_dir/stage1" -Fu . kistochka.lpr
)
if [ ! -s "$tmp_dir/stage1" ]; then
  echo 'FAIL: Stage 0 did not produce Stage 1' >&2
  exit 1
fi
chmod +x "$tmp_dir/stage1"

stage0_bytes=$(wc -c < "$compiler" | tr -d '[:space:]')
stage1_bytes=$(wc -c < "$tmp_dir/stage1" | tr -d '[:space:]')
stage0_digest=$(sha256sum "$compiler" | sed 's/ .*//')
stage1_digest=$(sha256sum "$tmp_dir/stage1" | sed 's/ .*//')
if cmp -s "$compiler" "$tmp_dir/stage1"; then
  stage0_stage1=IDENTICAL
else
  stage0_stage1=DIFFER
fi
echo "KISTOCHKA-STAGE0-STAGE1-$stage0_stage1 stage0_bytes=$stage0_bytes stage1_bytes=$stage1_bytes stage0_sha256=$stage0_digest stage1_sha256=$stage1_digest"

# Stage 1 must run and rebuild the same source into Stage 2.
(
  cd "$source_dir"
  "$tmp_dir/stage1" --diag -o "$tmp_dir/stage2" -Fu . kistochka.lpr
)
if [ ! -s "$tmp_dir/stage2" ]; then
  echo 'FAIL: Stage 1 did not produce Stage 2' >&2
  exit 1
fi

if ! cmp -s "$tmp_dir/stage1" "$tmp_dir/stage2"; then
  echo 'FAIL: Stage 1 and Stage 2 differ' >&2
  sha256sum "$tmp_dir/stage1" "$tmp_dir/stage2" >&2
  cmp -l "$tmp_dir/stage1" "$tmp_dir/stage2" | head -20 >&2 || true
  exit 1
fi

bytes=$(wc -c < "$tmp_dir/stage1" | tr -d '[:space:]')
digest=$(sha256sum "$tmp_dir/stage1" | sed 's/ .*//')
echo "KISTOCHKA-STAGE-CHAIN-PASS bytes=$bytes sha256=$digest"

# Тотожність Stage 1 і Stage 2 доводить лише відтворюваність: компілятор із
# помилкою відтворює себе так само добре. Тому самозібрана Кісточка мусить
# ще й пройти ті самі порівняння з FPC, що й зібрана FPC.
if [ -n "$fpc" ]; then
  sh "$source_dir/tests/codegen.sh" "$tmp_dir/stage1" "$fpc" "$source_dir/compat/codegen" "$@" -Mfpc
  sh "$source_dir/tests/codegen.sh" "$tmp_dir/stage1" "$fpc" "$source_dir/compat/objfpc" "$@"
  echo 'KISTOCHKA-STAGE1-BEHAVIOUR-PASS'
fi

# Кодогенерація модуля ще не доказ, що зібрана програма поводиться правильно.
# Тому Stage 1 збирає власні самотести Кісточки, запускає їх і вимагає той
# самий вивід і той самий код виходу, що й FPC-збірка з теки Stage 0.
# Рядок AST_ARENA_BENCH містить вимір TSC - його порівнюємо без нього: він
# не про поведінку.
stage0_dir=$(CDPATH= cd -- "$(dirname -- "$compiler")" && pwd)
selftest_ok=0
for src in kistochka_expression_selftest kistochka_ast_selftest \
    kistochka_lexer_selftest kistochka_selftest; do
  binary=$(printf '%s' "$src" | tr '_' '-')
  if ! ( cd "$source_dir" && "$tmp_dir/stage1" --diag -o "$tmp_dir/$binary" -Fu . "$src.pas" ); then
    echo "FAIL: Stage 1 не зібрав власний самотест $src" >&2
    exit 1
  fi
  chmod +x "$tmp_dir/$binary"
  if ! ( cd "$source_dir" && "$tmp_dir/$binary" ) >"$tmp_dir/self.out" 2>&1; then
    echo "FAIL: самотест $src, зібраний Stage 1, завершився з помилкою" >&2
    cat "$tmp_dir/self.out" >&2
    exit 1
  fi
  if [ -x "$stage0_dir/$binary" ]; then
    if ! ( cd "$source_dir" && "$stage0_dir/$binary" ) >"$tmp_dir/fpc.out" 2>&1; then
      echo "FAIL: FPC-збірка самотесту $src завершився з помилкою" >&2
      cat "$tmp_dir/fpc.out" >&2
      exit 1
    fi
    grep -v 'total_tsc=' "$tmp_dir/fpc.out" >"$tmp_dir/fpc.clean" || true
    grep -v 'total_tsc=' "$tmp_dir/self.out" >"$tmp_dir/self.clean" || true
    if ! cmp -s "$tmp_dir/fpc.clean" "$tmp_dir/self.clean"; then
      echo "FAIL: вивід $src, зібраного Stage 1, відрізняється від FPC-збірки" >&2
      diff -u "$tmp_dir/fpc.clean" "$tmp_dir/self.clean" | head -20 >&2 || true
      exit 1
    fi
  fi
  selftest_ok=$((selftest_ok + 1))
done
echo "KISTOCHKA-STAGE1-SELFTESTS-PASS tests=$selftest_ok"

# Перевіряємо наступний реальний споживач Stage 1: самозібраний компілятор
# мусить зібрати звіт ядра й отримати той самий результат, що й FPC-built
# звіт на всьому корпусі. Це не вимагає 52/52: воно чесно звіряє поточну
# межу та всі названі відмови, не змінюючи kernel coverage ratchet.
repo_root=$(CDPATH= cd -- "$source_dir/../../.." && pwd)
fpc_report="$stage0_dir/kistochka-kernel-report"
if [ ! -x "$fpc_report" ]; then
  echo "FAIL: FPC-built kernel report is missing: $fpc_report" >&2
  exit 1
fi
if ! (
  cd "$source_dir"
  "$tmp_dir/stage1" --diag -o "$tmp_dir/kernel-report-stage1" -Fu . \
    kistochka_kernel_report.pas
) >"$tmp_dir/kernel-report-build.log" 2>&1; then
  echo 'FAIL: Stage 1 не зібрав kistochka_kernel_report.pas' >&2
  cat "$tmp_dir/kernel-report-build.log" >&2
  exit 1
fi
if [ ! -s "$tmp_dir/kernel-report-stage1" ]; then
  echo 'FAIL: Stage 1 не створив звіт ядра' >&2
  cat "$tmp_dir/kernel-report-build.log" >&2
  exit 1
fi
chmod +x "$tmp_dir/kernel-report-stage1"

KISTOCHKA_COVERAGE_MIN_PARSE=- KISTOCHKA_COVERAGE_MIN_CODEGEN=- \
  "$fpc_report" "$repo_root/kernel/src" "$repo_root/kernel" \
  "$repo_root/ui/src" "$repo_root/tools/pascal" \
  >"$tmp_dir/kernel-report-fpc.out" 2>&1
KISTOCHKA_COVERAGE_MIN_PARSE=- KISTOCHKA_COVERAGE_MIN_CODEGEN=- \
  "$tmp_dir/kernel-report-stage1" "$repo_root/kernel/src" "$repo_root/kernel" \
  "$repo_root/ui/src" "$repo_root/tools/pascal" \
  >"$tmp_dir/kernel-report-stage1.out" 2>&1
if ! cmp -s "$tmp_dir/kernel-report-fpc.out" "$tmp_dir/kernel-report-stage1.out"; then
  echo 'FAIL: kernel report, зібраний Stage 1, відрізняється від FPC-built report' >&2
  diff -u "$tmp_dir/kernel-report-fpc.out" "$tmp_dir/kernel-report-stage1.out" | head -40 >&2 || true
  exit 1
fi
coverage_line=$(grep '^KISTOCHKA_KERNEL_COVERAGE ' "$tmp_dir/kernel-report-stage1.out" | tail -1)
if [ -z "$coverage_line" ]; then
  echo 'FAIL: Stage1 kernel report не видав підсумок покриття' >&2
  cat "$tmp_dir/kernel-report-stage1.out" >&2
  exit 1
fi
echo "KISTOCHKA-STAGE1-KERNEL-REPORT-PASS $coverage_line"

# Покоління Stage 1 мусить застосовувати compile-time defines так само, як
# Stage 0/FPC. Тотожність Stage1/Stage2 фіксує, що Stage 2 успадкував цю
# поведінку разом із тим самим кодом компілятора.
sh "$source_dir/tests/compile_defines.sh" "$tmp_dir/stage1" "$fpc" \
  "$source_dir/compat/codegen/kernel_wsm_define.pas"
echo 'KISTOCHKA-STAGE1-DEFINE-PASS'
