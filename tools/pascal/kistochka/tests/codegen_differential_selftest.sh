#!/bin/sh
# UTF-8, а не C: джерела вже UTF-8 (docs/encoding/KOI8U-MIGRATION-MAP.md),
# тож C-локаль більше не захищає grep, а навпаки ламає вивід програм:
# cwstring під LC_ALL=C транслітерує кирилицю в латинку, і grep не знаходить
# українського тексту в діагностиці.
LC_ALL=C.UTF-8; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Доводить, що codegen.sh виявляє різні stdout, stderr і створені файли.
set -eu

script_dir=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
codegen="$script_dir/codegen.sh"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT HUP INT TERM
mkdir -p "$work/fixtures"
cat > "$work/fixtures/probe.pas" <<'PAS'
{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode fpc}{$H-}
program probe;
begin
end.
PAS

# Підставні компілятори ізолюють перевірку самого рушія від можливостей мови.
# Їхні результати є виконуваними програмами з однаковим кодом виходу 7.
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
case "${CODEGEN_TEST_MODE:-same}" in
  same)
    cat > "$out" <<'PROGRAM'
#!/bin/sh
printf 'same stdout\n'
printf 'same stderr\n' >&2
printf 'same file bytes\n' > result.bin
exit 7
PROGRAM
    ;;
  stdout)
    cat > "$out" <<'PROGRAM'
#!/bin/sh
printf 'different stdout\n'
printf 'same stderr\n' >&2
printf 'same file bytes\n' > result.bin
exit 7
PROGRAM
    ;;
  stderr)
    cat > "$out" <<'PROGRAM'
#!/bin/sh
printf 'same stdout\n'
printf 'different stderr\n' >&2
printf 'same file bytes\n' > result.bin
exit 7
PROGRAM
    ;;
  file)
    cat > "$out" <<'PROGRAM'
#!/bin/sh
printf 'same stdout\n'
printf 'same stderr\n' >&2
printf 'different file bytes\n' > result.bin
exit 7
PROGRAM
    ;;
  *) exit 65 ;;
esac
chmod +x "$out"
KISTOCHKA
chmod +x "$work/fpc" "$work/kistochka"

run_case() {
  mode=$1
  expected=$2
  log="$work/$mode.log"
  rc=0
  if CODEGEN_TEST_MODE="$mode" sh "$codegen" "$work/kistochka" "$work/fpc" "$work/fixtures" >"$log" 2>&1; then
    rc=0
  else
    rc=$?
  fi
  [ "$rc" -eq "$expected" ] || {
    echo "FAIL: mode=$mode expected exit=$expected, got=$rc" >&2
    cat "$log" >&2
    exit 1
  }
}

run_case same 0
run_case stdout 1
grep -F 'stdout differs' "$work/stdout.log" >/dev/null
run_case stderr 1
grep -F 'stderr differs' "$work/stderr.log" >/dev/null
run_case file 1
grep -F 'runtime files differ' "$work/file.log" >/dev/null

echo 'PASS: codegen differential harness detects stdout, stderr and file-result mismatches'
