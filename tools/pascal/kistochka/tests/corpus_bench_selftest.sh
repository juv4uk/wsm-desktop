#!/bin/sh
# Байти, а не локаль: джерела й документи - KOI8-U, ╕ grep у UTF-8
# локал╕ вважав би ╖х дв╕йковими (docs/encoding/KOI8U-MIGRATION-MAP.md).
LC_ALL=C; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Самотест точност╕ корпусного вим╕ру; FPC не потр╕бен.
set -eu

script_dir=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
bench="$script_dir/corpus_bench.sh"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT HUP INT TERM
mkdir -p "$work/corpus" "$work/high" "$work/fallback"
: > "$work/corpus/sample.pas"

# Генератор повного заголовка ELF64 для заглушок. Вар╕анти з хибними
# полями дають змогу перев╕рити кожну умову вал╕датора окремо.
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

# Драйвер, що справд╕ створю╓ артефакт: повний прог╕н зарахову╓ться лише
# тод╕, коли п╕сля нульового коду ╓ св╕жий ELF64 x86_64.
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

# Детерм╕нований високоточний годинник: два прогони тривають 0.1 ╕ 0.3 мс.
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
FAKE_DATE_STATE="$work/high.state" PATH="$work/high:$PATH" \
  sh "$bench" "$work/kistochka" "$work/corpus" 2 > "$work/high.out"
grep -F 'total_median_ns=200000' "$work/high.out" >/dev/null
grep -F 'sample.pas: 0.200 мс (0.100-0.300 мс)' "$work/high.out" >/dev/null
grep -F 'time_unit=ns runs=2' "$work/high.out" >/dev/null
# Повний прог╕н м╕ря╓ться окремо: св╕й годинник да╓ 0.1 ╕ 0.1 мс -> мед╕ана 0.1 мс.
grep -F 'full_total_median_ns=100000' "$work/high.out" >/dev/null
grep -F 'full_accepted=1 full_stable=1' "$work/high.out" >/dev/null

# Запасний шлях: обидва точн╕ формати не п╕дтримуються, лишаються секунди.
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
FAKE_DATE_STATE="$work/fallback.state" PATH="$work/fallback:$PATH" \
  sh "$bench" "$work/kistochka" "$work/corpus" 1 > "$work/fallback.out"
grep -F 'total_median_ns=1000000000' "$work/fallback.out" >/dev/null

# К╕сточка, що розбира╓ файл, але в╕дмовля╓ в кодогенерац╕╖ (-o): в╕дмова
# повного прогону не ма╓ плутатися з в╕дмовою розбору.
cat > "$work/kistochka_codegen_fail" <<'STUB'
#!/bin/sh
case "${1:-}" in
  -o) echo 'помилка: кодогенерац╕я не п╕дтриму╓ цю конструкц╕ю' >&2; exit 3 ;;
esac
exit 0
STUB
chmod +x "$work/kistochka_codegen_fail"
FAKE_DATE_STATE="$work/high2.state" PATH="$work/high:$PATH" \
  sh "$bench" "$work/kistochka_codegen_fail" "$work/corpus" 1 > "$work/codegen.out"
grep -F 'accepted=1 stable=1 total_median_ns=100000' "$work/codegen.out" >/dev/null
grep -F 'full_accepted=0 full_stable=0 full_total_median_ns=300000' "$work/codegen.out" >/dev/null
grep -F 'приклад першо╖ в╕дмови кодогенерац╕╖:' "$work/codegen.out" >/dev/null
grep -F 'sample.pas (спроба 1/1)' "$work/codegen.out" >/dev/null

# Unit-файл: драйвер в╕дмовля╓ на ньому ("це не програма"), тому повний
# прог╕н ма╓ йти через пробну програму, а не рахуватися в╕дмовою.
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
    *) echo 'це не програма: код створю╓ться лише для program' >&2; exit 3 ;;
  esac
fi
exit 0
STUB
chmod +x "$work/kistochka_units"
FAKE_DATE_STATE="$work/high3.state" PATH="$work/high:$PATH" \
  sh "$bench" "$work/kistochka_units" "$work/unitcorpus" 1 > "$work/units.out"
grep -F 'accepted=1 stable=1' "$work/units.out" >/dev/null
grep -F 'full_accepted=1 full_stable=1' "$work/units.out" >/dev/null
grep -F 'full_units=1' "$work/units.out" >/dev/null

# Нульовий код без артефакту: драйвер "усп╕шний", але ELF не створив.
cat > "$work/kistochka_no_elf" <<'STUB'
#!/bin/sh
exit 0
STUB
chmod +x "$work/kistochka_no_elf"
FAKE_DATE_STATE="$work/high6.state" PATH="$work/high:$PATH" \
  sh "$bench" "$work/kistochka_no_elf" "$work/corpus" 1 > "$work/noelf.out"
grep -F 'accepted=1 stable=1' "$work/noelf.out" >/dev/null
grep -F 'full_accepted=0 full_stable=0' "$work/noelf.out" >/dev/null
grep -F 'св╕жого ELF64 нема╓' "$work/noelf.out" >/dev/null

# См╕ття зам╕сть ELF: файл ╓, заголовок не той - не зарахову╓ться.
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
FAKE_DATE_STATE="$work/high7.state" PATH="$work/high:$PATH" \
  sh "$bench" "$work/kistochka_garbage" "$work/corpus" 1 > "$work/garbage.out"
grep -F 'full_accepted=0 full_stable=0' "$work/garbage.out" >/dev/null

# Правильний 20-байтовий преф╕кс ELF не ╓ повним заголовком. Також
# перев╕ря╓мо EI_CLASS, EI_DATA, EI_VERSION, e_version та e_ehsize окремо.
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
  ELF_VARIANT="$variant" FAKE_DATE_STATE="$work/header-$variant.state" PATH="$work/high:$PATH" \
    sh "$bench" "$work/kistochka_bad_elf_header" "$work/corpus" 1 > "$work/header-$variant.out"
  grep -F 'full_accepted=0 full_stable=0' "$work/header-$variant.out" >/dev/null
done
# Старий артефакт п╕сля невдало╖ спроби: перша спроба створю╓ ELF, друга
# пада╓ й не ч╕па╓ файл - стаб╕льност╕ нема╓, попри наявний файл.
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
echo 'помилка: кодогенерац╕я в╕дмовила' >&2
exit 3
STUB
chmod +x "$work/kistochka_stale"
KISTOCHKA_STATE="$work/stale.state" FAKE_DATE_STATE="$work/high8.state" PATH="$work/high:$PATH" \
  sh "$bench" "$work/kistochka_stale" "$work/corpus" 2 > "$work/stale.out"
grep -F 'full_accepted=1 full_stable=0' "$work/stale.out" >/dev/null

if sh "$bench" "$work/kistochka" "$work/corpus" 0 > "$work/invalid.out" 2>&1; then
  echo 'FAIL: нуль повтор╕в прийнято' >&2
  exit 1
else
  rc=$?
  [ "$rc" -eq 2 ] || { echo "FAIL: код некоректних повтор╕в $rc" >&2; exit 1; }
fi

echo 'PASS: corpus benchmark nanosecond precision, even median, fallback clock, parse/codegen split, fresh ELF artefact, and invalid runs'
