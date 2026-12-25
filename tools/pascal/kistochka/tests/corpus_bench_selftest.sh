#!/bin/sh
# UTF-8, а не C: джерела вже UTF-8 (docs/encoding/KOI8U-MIGRATION-MAP.md),
# тож C-локаль більше не захищає grep, а навпаки ламає вивід програм:
# cwstring під LC_ALL=C транслітерує кирилицю в латинку, і grep не знаходить
# українського тексту в діагностиці.
LC_ALL=C.UTF-8; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Самотест точності корпусного виміру; FPC не потрібен.
set -eu

script_dir=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
bench="$script_dir/corpus_bench.sh"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT HUP INT TERM
mkdir -p "$work/corpus" "$work/high" "$work/fallback" "$work/builtin" "$work/millis"
: > "$work/corpus/sample.pas"

# Генератор повного заголовка ELF64 для заглушок. Варіанти з хибними
# полями дають змогу перевірити кожну умову валідатора окремо.
cat > "$work/write_elf64" <<'STUB'
#!/bin/sh
set -eu
path=$1
class='\002'
data='\001'
ident_version='\001'
version='\001\000\000\000'
header_size='\100\000'
case "${ELF_VARIANT:-valid}" in
  valid) : ;;
  short)
    printf '\177ELF\002\001\001\000\000\000\000\000\000\000\000\000\002\000\076\000' > "$path"
    exit 0
    ;;
  bad-class) class='\001' ;;
  bad-data) data='\002' ;;
  bad-ident-version) ident_version='\002' ;;
  bad-version) version='\002\000\000\000' ;;
  bad-ehsize) header_size='\077\000' ;;
  *) echo "unknown ELF fixture: ${ELF_VARIANT}" >&2; exit 2 ;;
esac
printf '\177ELF' > "$path"
printf '%b%b%b' "$class" "$data" "$ident_version" >> "$path"
printf '\000\000\000\000\000\000\000\000\000' >> "$path"
printf '\002\000\076\000' >> "$path"
printf '%b' "$version" >> "$path"
printf '\000\000\000\000\000\000\000\000' >> "$path"
printf '\000\000\000\000\000\000\000\000' >> "$path"
printf '\000\000\000\000\000\000\000\000' >> "$path"
printf '\000\000\000\000' >> "$path"
printf '%b' "$header_size" >> "$path"
printf '\000\000\000\000\000\000\000\000\000\000' >> "$path"
STUB
chmod +x "$work/write_elf64"
ELF_WRITER="$work/write_elf64"
export ELF_WRITER
"$ELF_WRITER" "$work/valid-header.elf"
[ "$(wc -c < "$work/valid-header.elf" | tr -d ' ')" -eq 64 ]

# Драйвер, що справді створює артефакт: повний прогін зараховується лише
# тоді, коли після нульового коду є свіжий ELF64 x86_64.
cat > "$work/kistochka" <<'STUB'
#!/bin/sh
prev=
for arg in "$@"; do
  if [ "$prev" = "-o" ]; then
    "$ELF_WRITER" "$arg"
  fi
  prev=$arg
done
exit 0
STUB
chmod +x "$work/kistochka"

# Вбудований годинник Bash: date не має запускатися на початку й кінці зразка.
cat > "$work/builtin/date" <<'STUB'
#!/bin/sh
printf '%s\n' "$*" >> "$DATE_CALLS"
exit 97
STUB
chmod +x "$work/builtin/date"
DATE_CALLS="$work/builtin-date.calls" PATH="$work/builtin:$PATH" \
  sh "$bench" "$work/kistochka" "$work/corpus" 2 > "$work/builtin.out"
[ ! -s "$work/builtin-date.calls" ]
grep -F 'clock_source=bash-epochrealtime clock_resolution=us' "$work/builtin.out" >/dev/null
grep -F 'time_unit=ns runs=2' "$work/builtin.out" >/dev/null

# Детермінований високоточний годинник: два прогони тривають 0.1 і 0.3 мс.
cat > "$work/high/date" <<'STUB'
#!/bin/sh
[ "${1:-}" = '+%s%N' ] || exit 1
count=0
[ ! -f "$FAKE_DATE_STATE" ] || read -r count < "$FAKE_DATE_STATE"
count=$((count + 1))
printf '%s\n' "$count" > "$FAKE_DATE_STATE"
case "$count" in
  1) offset=0 ;;
  2) offset=100000 ;;
  3) offset=200000 ;;
  4) offset=500000 ;;
  *) offset=$((500000 + count * 100000)) ;;
esac
printf '%s\n' "$((1700000000000000000 + offset))"
STUB
chmod +x "$work/high/date"
KISTOCHKA_BENCH_FORCE_DATE=1 FAKE_DATE_STATE="$work/high.state" PATH="$work/high:$PATH" \
  sh "$bench" "$work/kistochka" "$work/corpus" 2 > "$work/high.out"
grep -F 'total_median_ns=200000' "$work/high.out" >/dev/null
grep -F 'sample.pas: 0.200 мс (0.100-0.300 мс)' "$work/high.out" >/dev/null
grep -F 'time_unit=ns runs=2' "$work/high.out" >/dev/null
# Повний прогін міряється окремо: свій годинник дає 0.1 і 0.1 мс -> медіана 0.1 мс.
grep -F 'full_total_median_ns=100000' "$work/high.out" >/dev/null
grep -F 'full_accepted=1 full_stable=1' "$work/high.out" >/dev/null
grep -F 'clock_source=gnu-date-ns clock_resolution=ns' "$work/high.out" >/dev/null

# Запасний шлях: обидва точні формати не підтримуються, лишаються секунди.
cat > "$work/fallback/date" <<'STUB'
#!/bin/sh
case "${1:-}" in
  '+%s%N') echo '1700000000N' ;;
  '+%s%3N') echo '1700000000000N' ;;
  '+%s')
    count=0
    [ ! -f "$FAKE_DATE_STATE" ] || read -r count < "$FAKE_DATE_STATE"
    count=$((count + 1))
    printf '%s\n' "$count" > "$FAKE_DATE_STATE"
    echo $((1700000000 + count))
    ;;
  *) exit 1 ;;
esac
STUB
chmod +x "$work/fallback/date"
KISTOCHKA_BENCH_FORCE_DATE=1 FAKE_DATE_STATE="$work/fallback.state" PATH="$work/fallback:$PATH" \
  sh "$bench" "$work/kistochka" "$work/corpus" 1 > "$work/fallback.out"
grep -F 'total_median_ns=1000000000' "$work/fallback.out" >/dev/null

# Якщо наносекунди недоступні, використовуємо мілісекундний формат і позначаємо його.
cat > "$work/millis/date" <<'STUB'
#!/bin/sh
case "${1:-}" in
  '+%s%N') echo '1700000000N' ;;
  '+%s%3N')
    count=0
    [ ! -f "$FAKE_DATE_STATE" ] || read -r count < "$FAKE_DATE_STATE"
    count=$((count + 1))
    printf '%s\n' "$count" > "$FAKE_DATE_STATE"
    echo $((1700000000000 + count))
    ;;
  '+%s') echo '1700000000' ;;
  *) exit 1 ;;
esac
STUB
chmod +x "$work/millis/date"
KISTOCHKA_BENCH_FORCE_DATE=1 FAKE_DATE_STATE="$work/millis.state" PATH="$work/millis:$PATH" \
  sh "$bench" "$work/kistochka" "$work/corpus" 1 > "$work/millis.out"
grep -F 'clock_source=gnu-date-ms clock_resolution=ms' "$work/millis.out" >/dev/null

# Кісточка, що розбирає файл, але відмовляє в кодогенерації (-o): відмова
# повного прогону не має плутатися з відмовою розбору.
cat > "$work/kistochka_codegen_fail" <<'STUB'
#!/bin/sh
case "${1:-}" in
  -o) echo 'помилка: кодогенерація не підтримує цю конструкцію' >&2; exit 3 ;;
esac
exit 0
STUB
chmod +x "$work/kistochka_codegen_fail"
KISTOCHKA_BENCH_FORCE_DATE=1 FAKE_DATE_STATE="$work/high2.state" PATH="$work/high:$PATH" \
  sh "$bench" "$work/kistochka_codegen_fail" "$work/corpus" 1 > "$work/codegen.out"
grep -F 'accepted=1 stable=1 total_median_ns=100000' "$work/codegen.out" >/dev/null
grep -F 'full_accepted=0 full_stable=0 full_total_median_ns=300000' "$work/codegen.out" >/dev/null
grep -F 'приклад першої відмови кодогенерації:' "$work/codegen.out" >/dev/null
grep -F 'sample.pas (спроба 1/1)' "$work/codegen.out" >/dev/null

# Unit-файл: драйвер відмовляє на ньому ("це не програма"), тому повний
# прогін має йти через пробну програму, а не рахуватися відмовою.
mkdir -p "$work/unitcorpus"
cat > "$work/unitcorpus/sampleunit.pas" <<'UNIT'
unit sampleunit;
interface
implementation
end.
UNIT
cat > "$work/kistochka_units" <<'STUB'
#!/bin/sh
has_o=0
for a in "$@"; do
  [ "$a" = '-o' ] && has_o=1
done
prev=
for a in "$@"; do
  if [ "$prev" = '-o' ]; then target=$a; fi
  prev=$a
done
if [ "$has_o" = 1 ]; then
  case "$*" in
    *_probe*)
      [ -z "${target:-}" ] || "$ELF_WRITER" "$target"
      exit 0 ;;
    *) echo 'це не програма: код створюється лише для program' >&2; exit 3 ;;
  esac
fi
exit 0
STUB
chmod +x "$work/kistochka_units"
KISTOCHKA_BENCH_FORCE_DATE=1 FAKE_DATE_STATE="$work/high3.state" PATH="$work/high:$PATH" \
  sh "$bench" "$work/kistochka_units" "$work/unitcorpus" 1 > "$work/units.out"
grep -F 'accepted=1 stable=1' "$work/units.out" >/dev/null
grep -F 'full_accepted=1 full_stable=1' "$work/units.out" >/dev/null
grep -F 'full_units=1' "$work/units.out" >/dev/null

# Нульовий код без артефакту: драйвер "успішний", але ELF не створив.
cat > "$work/kistochka_no_elf" <<'STUB'
#!/bin/sh
exit 0
STUB
chmod +x "$work/kistochka_no_elf"
KISTOCHKA_BENCH_FORCE_DATE=1 FAKE_DATE_STATE="$work/high6.state" PATH="$work/high:$PATH" \
  sh "$bench" "$work/kistochka_no_elf" "$work/corpus" 1 > "$work/noelf.out"
grep -F 'accepted=1 stable=1' "$work/noelf.out" >/dev/null
grep -F 'full_accepted=0 full_stable=0' "$work/noelf.out" >/dev/null
grep -F 'свіжого ELF64 немає' "$work/noelf.out" >/dev/null

# Сміття замість ELF: файл є, заголовок не той - не зараховується.
cat > "$work/kistochka_garbage" <<'STUB'
#!/bin/sh
prev=
for arg in "$@"; do
  if [ "$prev" = "-o" ]; then
    printf 'not an elf image\n' > "$arg"
  fi
  prev=$arg
done
exit 0
STUB
chmod +x "$work/kistochka_garbage"
KISTOCHKA_BENCH_FORCE_DATE=1 FAKE_DATE_STATE="$work/high7.state" PATH="$work/high:$PATH" \
  sh "$bench" "$work/kistochka_garbage" "$work/corpus" 1 > "$work/garbage.out"
grep -F 'full_accepted=0 full_stable=0' "$work/garbage.out" >/dev/null

# Правильний 20-байтовий префікс ELF не є повним заголовком. Також
# перевіряємо EI_CLASS, EI_DATA, EI_VERSION, e_version та e_ehsize окремо.
cat > "$work/kistochka_bad_elf_header" <<'STUB'
#!/bin/sh
prev=
for arg in "$@"; do
  if [ "$prev" = "-o" ]; then
    "$ELF_WRITER" "$arg"
  fi
  prev=$arg
done
exit 0
STUB
chmod +x "$work/kistochka_bad_elf_header"
for variant in short bad-class bad-data bad-ident-version bad-version bad-ehsize; do
  ELF_VARIANT="$variant" KISTOCHKA_BENCH_FORCE_DATE=1 FAKE_DATE_STATE="$work/header-$variant.state" PATH="$work/high:$PATH" \
    sh "$bench" "$work/kistochka_bad_elf_header" "$work/corpus" 1 > "$work/header-$variant.out"
  grep -F 'full_accepted=0 full_stable=0' "$work/header-$variant.out" >/dev/null
done
# Старий артефакт після невдалої спроби: перша спроба створює ELF, друга
# падає й не чіпає файл - стабільності немає, попри наявний файл.
cat > "$work/kistochka_stale" <<'STUB'
#!/bin/sh
prev=
target=
has_o=0
for arg in "$@"; do
  if [ "$prev" = "-o" ]; then
    target=$arg
    has_o=1
  fi
  prev=$arg
done
[ "$has_o" -eq 1 ] || exit 0
count=0
[ ! -f "$KISTOCHKA_STATE" ] || read -r count < "$KISTOCHKA_STATE"
count=$((count + 1))
printf '%s\n' "$count" > "$KISTOCHKA_STATE"
if [ "$count" -eq 1 ]; then
  "$ELF_WRITER" "$target"
  exit 0
fi
echo 'помилка: кодогенерація відмовила' >&2
exit 3
STUB
chmod +x "$work/kistochka_stale"
KISTOCHKA_STATE="$work/stale.state" KISTOCHKA_BENCH_FORCE_DATE=1 FAKE_DATE_STATE="$work/high8.state" PATH="$work/high:$PATH" \
  sh "$bench" "$work/kistochka_stale" "$work/corpus" 2 > "$work/stale.out"
grep -F 'full_accepted=1 full_stable=0' "$work/stale.out" >/dev/null

if sh "$bench" "$work/kistochka" "$work/corpus" 0 > "$work/invalid.out" 2>&1; then
  echo 'FAIL: нуль повторів прийнято' >&2
  exit 1
else
  rc=$?
  [ "$rc" -eq 2 ] || { echo "FAIL: код некоректних повторів $rc" >&2; exit 1; }
fi

echo 'PASS: corpus benchmark nanosecond precision, even median, fallback clock, parse/codegen split, fresh ELF artefact, and invalid runs'
