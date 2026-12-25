#!/bin/sh
# UTF-8, а не C: джерела вже UTF-8 (docs/encoding/KOI8U-MIGRATION-MAP.md),
# тож C-локаль більше не захищає grep, а навпаки ламає вивід програм:
# cwstring під LC_ALL=C транслітерує кирилицю в латинку, і grep не знаходить
# українського тексту в діагностиці.
LC_ALL=C.UTF-8; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Самотест рушія диференційної звірки codegen.sh: він мусить ловити розбіжність,
# а не лише дожити до кінця. Кожен випадок — окремий прогін справжнього
# codegen.sh із підставними компіляторами: жодного FPC і жодної справжньої
# Кісточки, тож перевіряється сам рушій, а не можливості мови.
#
# Випадки:
#   1. same          — однаковий stdout, код виходу й створений файл: код 0;
#   2. stdout        — інший stdout за того самого коду: FAIL і названа причина;
#   3. exit          — той самий stdout, інший код виходу: FAIL із обома кодами;
#   4. stderr        — інший stderr фікстури kernel_stderr_writeln: FAIL;
#   5. stderr-quiet  — інший stderr звичайної фікстури: не вадить. Це межа
#                      рушія, а не збіг: stderr звіряється лише для
#                      kernel_stderr_writeln, де він частина контракту;
#   6. files         — той самий перелік файлів, інший вміст створеного: FAIL;
#   7. files-set     — Кісточка створила зайвий файл: FAIL;
#   8. empty         — тека без фікстур: FAIL, а не «нуль перевірок, усе гаразд».
#
# Наприкінці звіряється очікувана кількість випадків: якщо якийсь зник із
# коду, це провал, а не «менше перевірок, усе гаразд».
set -eu

script_dir=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
codegen="$script_dir/codegen.sh"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT HUP INT TERM
mkdir -p "$work/fixtures" "$work/fixtures-stderr" "$work/fixtures-empty"

fixture_body='{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode fpc}{$H-}
program probe;
begin
end.
'
printf '%s' "$fixture_body" > "$work/fixtures/probe.pas"
printf '%s' "$fixture_body" > "$work/fixtures-stderr/kernel_stderr_writeln.pas"

# Підставний FPC: «компілює» джерело в програму зі сталою поведінкою (код 7).
cat > "$work/fpc" <<'FPC'
#!/bin/sh
set -eu
out=
for arg in "$@"; do
  case "$arg" in -o*) out=${arg#-o} ;; esac
done
[ -n "$out" ] || exit 64
cat > "$out" <<'PROGRAM'
#!/bin/sh
printf 'same stdout\n'
printf 'same stderr\n' >&2
printf 'same file bytes\n' > result.bin
exit 7
PROGRAM
chmod +x "$out"
FPC

# Підставна Кісточка: те саме, але за CODEGEN_TEST_MODE поведінка розходиться
# рівно в одному місці — так видно, яку саме розбіжність рушій упіймав.
cat > "$work/kistochka" <<'KISTOCHKA'
#!/bin/sh
set -eu
out=
while [ "$#" -gt 0 ]; do
  if [ "$1" = '-o' ]; then
    shift
    out=$1
  fi
  shift
done
[ -n "$out" ] || exit 64
stdout='same stdout'
stderr='same stderr'
file_bytes='same file bytes'
extra_file=''
code=7
case "${CODEGEN_TEST_MODE:-same}" in
  same) ;;
  stdout) stdout='different stdout' ;;
  exit) code=9 ;;
  stderr) stderr='different stderr' ;;
  stderr-quiet) stderr='different stderr' ;;
  files) file_bytes='different file bytes' ;;
  files-set) extra_file='extra.txt' ;;
  *) exit 65 ;;
esac
{
  printf '#!/bin/sh\n'
  printf "printf '%%s\\\\n' '%s'\n" "$stdout"
  printf "printf '%%s\\\\n' '%s' >&2\n" "$stderr"
  printf "printf '%%s\\\\n' '%s' > result.bin\n" "$file_bytes"
  [ -z "$extra_file" ] || printf "printf 'extra\\\\n' > %s\n" "$extra_file"
  printf 'exit %s\n' "$code"
} > "$out"
chmod +x "$out"
KISTOCHKA
chmod +x "$work/fpc" "$work/kistochka"

cases=0
failed=0

# run_case <назва> <тека фікстур> <режим> <очікуваний код> [рядок у журналі]
run_case() {
  label=$1
  fixtures=$2
  mode=$3
  expected=$4
  want_text=${5:-}
  cases=$((cases + 1))
  log="$work/$label.log"
  rc=0
  if CODEGEN_TEST_MODE="$mode" sh "$codegen" "$work/kistochka" "$work/fpc" "$fixtures" >"$log" 2>&1; then
    rc=0
  else
    rc=$?
  fi
  if [ "$rc" -ne "$expected" ]; then
    echo "FAIL: $label — очікували код $expected, дістали $rc" >&2
    cat "$log" >&2
    failed=$((failed + 1))
    return 0
  fi
  if [ -n "$want_text" ] && ! grep -Fq "$want_text" "$log"; then
    echo "FAIL: $label — у журналі немає «$want_text»" >&2
    cat "$log" >&2
    failed=$((failed + 1))
    return 0
  fi
  echo "PASS: $label — код $rc${want_text:+ і очікуваний рядок у журналі}"
}

run_case same "$work/fixtures" same 0 'PASS: probe'
run_case stdout "$work/fixtures" stdout 1 'вивід у stdout різниться'
run_case exit "$work/fixtures" exit 1 'FPC повернув 7, Кісточка 9'
run_case stderr "$work/fixtures-stderr" stderr 1 'вивід у stderr різниться'
run_case stderr-quiet "$work/fixtures" stderr-quiet 0 'PASS: probe'
run_case files "$work/fixtures" files 1 'вміст створеного файла ./result.bin різниться'
run_case files-set "$work/fixtures" files-set 1 'набір створених файлів різниться'
run_case empty "$work/fixtures-empty" same 1 'FAIL: немає прикладів'

[ "$cases" -eq 8 ] || {
  echo "FAIL: очікували 8 випадків, виконано $cases" >&2
  failed=$((failed + 1))
}

[ "$failed" -eq 0 ] || {
  echo "FAIL: рушій диференційної звірки не спіймав $failed розбіжностей" >&2
  exit 1
}
echo "PASS: рушій диференційної звірки ловить розбіжності stdout, коду виходу, stderr і створених файлів ($cases випадків)"
