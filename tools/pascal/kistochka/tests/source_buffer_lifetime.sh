#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Перевіряє володіння source buffers через реальний драйвер Кісточки.
LC_ALL=C.UTF-8; export LC_ALL
set -eu

kistochka=${1:?вкажіть виконуваний файл Кісточки}
fpc=${2:?вкажіть FPC}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT HUP INT TERM
mkdir -p "$work/fpc-units"

check_stats() {
  log=$1
  expected=$2
  stats=$(grep '^KISTOCHKA_BUFFER_STATS ' "$log" || true)
  [ -n "$stats" ] || {
    cat "$log"
    echo "FAIL: драйвер не надрукував статистику буферів"
    exit 1
  }
  set -- $(printf '%s\n' "$stats" | sed -n 's/^KISTOCHKA_BUFFER_STATS allocations=\([0-9][0-9]*\) releases=\([0-9][0-9]*\) live=\([0-9][0-9]*\) live_bytes=\([0-9][0-9]*\) peak_bytes=\([0-9][0-9]*\)$/\1 \2 \3 \4 \5/p')
  [ "$#" -eq 5 ] || { echo "FAIL: пошкоджений формат статистики"; exit 1; }
  [ "$1" -eq "$expected" ] || { echo "FAIL: очікували $expected виділень, маємо $1"; exit 1; }
  [ "$1" -eq "$2" ] || { echo "FAIL: map/unmap не збалансовані: $1/$2"; exit 1; }
  [ "$3" -eq 0 ] && [ "$4" -eq 0 ] || {
    echo "FAIL: лишилися живі буфери: count=$3 bytes=$4"
    exit 1
  }
}

cat > "$work/simple.pas" <<'PASCAL'
{$mode fpc}{$CODEPAGE UTF8}
program BufferSimple;
begin
  Halt(17);
end.
PASCAL
if ! "$kistochka" --buffer-stats "$work/simple.pas" >"$work/parse.log" 2>&1; then
  cat "$work/parse.log"
  echo "FAIL: простий source не розібрався"
  exit 1
fi
grep -Fx 'Kistochka: syntax accepted' "$work/parse.log" >/dev/null
check_stats "$work/parse.log" 2
echo "PASS: parse-only — raw і expanded buffers звільнено"

if ! "$kistochka" --buffer-stats -o "$work/simple.elf" "$work/simple.pas" >"$work/simple.log" 2>&1; then
  cat "$work/simple.log"
  echo "FAIL: проста програма не зібралася"
  exit 1
fi
check_stats "$work/simple.log" 2
expected=0; "$work/simple.elf" || expected=$?
[ "$expected" -eq 17 ] || { echo "FAIL: проста програма повернула $expected"; exit 1; }
echo "PASS: один модуль — усі source buffers звільнено"

# Root -> два units, один спільний dependency -> два рівні include.
# Спільний unit має завантажитися лише один раз.
cat > "$work/leaf.inc" <<'PASCAL'
const SharedValue = 42;
PASCAL
cat > "$work/values.inc" <<'PASCAL'
{$I leaf.inc}
PASCAL
cat > "$work/wsm.memmap.pas" <<'PASCAL'
{$mode fpc}{$CODEPAGE UTF8}
unit wsm.memmap;
interface
{$I values.inc}
function MemmapValue: LongInt;
implementation
function MemmapValue: LongInt;
begin
  MemmapValue := SharedValue;
end;
end.
PASCAL
cat > "$work/consumer.pas" <<'PASCAL'
{$mode fpc}{$CODEPAGE UTF8}
unit consumer;
interface
uses wsm.memmap;
function ConsumerValue: LongInt;
implementation
function ConsumerValue: LongInt;
begin
  ConsumerValue := MemmapValue;
end;
end.
PASCAL
cat > "$work/main.pas" <<'PASCAL'
{$mode fpc}{$CODEPAGE UTF8}
program BufferModules;
uses wsm.memmap, consumer;
begin
  if MemmapValue + ConsumerValue <> 84 then
    Halt(1);
  Halt(42);
end.
PASCAL
if ! "$fpc" -Mfpc -Sh -O2 -vewn -FcUTF8 -Fu"$work" -FU"$work/fpc-units" -FE"$work" -o"$work/oracle" "$work/main.pas" >"$work/fpc.log" 2>&1; then
  cat "$work/fpc.log"
  echo "FAIL: FPC oracle не зібрав багатомодульний приклад"
  exit 1
fi
if ! "$kistochka" --buffer-stats -Fu"$work" -o "$work/modules.elf" "$work/main.pas" >"$work/modules.log" 2>&1; then
  cat "$work/modules.log"
  echo "FAIL: Кісточка не зібрала багатомодульний приклад"
  exit 1
fi
check_stats "$work/modules.log" 10
expected=0; "$work/oracle" || expected=$?
actual=0; "$work/modules.elf" || actual=$?
[ "$actual" -eq "$expected" ] && [ "$actual" -eq 42 ] || {
  echo "FAIL: module/include code mismatch: FPC=$expected Kistochka=$actual"
  exit 1
}
echo "PASS: shared unit + nested includes — FPC і Кісточка повернули 42, 10/10 buffers звільнено"

cat > "$work/failure.pas" <<'PASCAL'
{$mode fpc}{$CODEPAGE UTF8}
program BufferFailure;
begin
  MissingValue := 1;
end.
PASCAL
if "$kistochka" --diag --buffer-stats -o "$work/failure.elf" "$work/failure.pas" >"$work/failure.log" 2>&1; then
  echo "FAIL: невідоме ім'я несподівано зібралося"
  exit 1
else
  rc=$?
  [ "$rc" -eq 1 ] || { cat "$work/failure.log"; echo "FAIL: очікували codegen exit 1, отримали $rc"; exit 1; }
fi
grep -F 'failure.pas(4,3) Error:' "$work/failure.log" >/dev/null || {
  cat "$work/failure.log"
  echo "FAIL: координати codegen-помилки змінилися або джерело втрачено зарано"
  exit 1
}
check_stats "$work/failure.log" 2
[ ! -e "$work/failure.elf" ] || { echo "FAIL: після codegen-помилки залишився ELF"; exit 1; }
echo "PASS: codegen failure зберігає координати й звільняє буфери до виходу"

# Межа ReadSource: навіть файл понад 1 MiB має звільнити свій частковий buffer.
head -c 1048577 /dev/zero > "$work/oversized.pas"
if "$kistochka" --buffer-stats -o "$work/oversized.elf" "$work/oversized.pas" >"$work/oversized.log" 2>&1; then
  echo "FAIL: source понад 1 MiB несподівано прийнятий"
  exit 1
else
  rc=$?
  [ "$rc" -eq 2 ] || { cat "$work/oversized.log"; echo "FAIL: очікували read exit 2, отримали $rc"; exit 1; }
fi
grep -F 'файл більший за межу 1 MiB' "$work/oversized.log" >/dev/null
check_stats "$work/oversized.log" 1
[ ! -e "$work/oversized.elf" ] || { echo "FAIL: після відмови на межі залишився ELF"; exit 1; }
echo "PASS: oversize read звільняє raw buffer і не створює ELF"

# Читання каталогу на Linux відкривається, але read(2) повертає EISDIR.
# Це проходить саме через гілку помилки читання вже виділеного буфера.
mkdir "$work/source-directory"
if "$kistochka" --buffer-stats -o "$work/directory.elf" "$work/source-directory" >"$work/directory.log" 2>&1; then
  echo "FAIL: читання каталогу несподівано вдалося"
  exit 1
else
  rc=$?
  [ "$rc" -eq 2 ] || { cat "$work/directory.log"; echo "FAIL: очікували read exit 2, отримали $rc"; exit 1; }
fi
grep -F 'помилка читання файла' "$work/directory.log" >/dev/null || {
  cat "$work/directory.log"
  echo "FAIL: помилка read(2) не дійшла до діагностики"
  exit 1
}
check_stats "$work/directory.log" 1
[ ! -e "$work/directory.elf" ] || { echo "FAIL: після помилки читання створено ELF"; exit 1; }
echo "PASS: read(2) failure (EISDIR) звільняє raw buffer"

echo "Kistochka source buffer lifetime: 6 scenarios passed"
