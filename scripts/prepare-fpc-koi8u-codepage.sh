#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Вчить закріплений FPC читати CP21866: кладе карту в каталог компілятора і
# ставить обгортку `fpc`, яка додає -Fm21866.
#
# Навіщо: карта потрібна лише островам - клітинковій сітці, слотам CP437 у
# драйвері fp, розкладці клавіатури й межі протоколу (див.
# docs/encoding/RUNNER-ENCODING.md). Решта дерева - UTF-8 ({$CODEPAGE UTF8}).
# Без карти FPC 3.3.1 падає з "Unknown codepage "21866"" на {$CODEPAGE 21866}
# і AnsiString(21866). Карта - штатна, з дерева FPC, закріплена хешем;
# власної таблиці не тримаємо.
#
# Використання: prepare-fpc-koi8u-codepage.sh ПРЕФІКС_FPC
LC_ALL=C; export LC_ALL
set -eu

fail() { echo "FPC-KOI8U-CODEPAGE-FAIL: $*" >&2; exit 1; }

[ $# -eq 1 ] || fail "usage: $0 FPC_PREFIX"
prefix=$1
real=$prefix/bin/fpc
[ -x "$real" ] || fail "немає $real"
version=$("$real" -iV)
[ "$version" = "3.3.1" ] || fail "очікували FPC 3.3.1, маємо $version"

# Та сама карта, що в дереві FPC (rtl/ucmaps/koi8-u.txt), закріплена комітом
# і хешем: підміна непомітно не пройде.
commit=9f09d0a4273d3a5430196b8404a32978938af0c1
expected=854bad6ab67c3644c7b60758cff3d0f30eb54dc45a354c3e5ce470da4015f042
url="https://raw.githubusercontent.com/fpc/FPCSource/$commit/rtl/ucmaps/koi8-u.txt"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
command -v curl >/dev/null 2>&1 || fail "потрібен curl"
curl --fail --location --silent --show-error --retry 3 -o "$tmp/koi8-u.txt" "$url" \
  || fail "не вдалося завантажити карту"
printf '%s  %s\n' "$expected" "$tmp/koi8-u.txt" | sha256sum --check --status \
  || fail "хеш карти не збігається"

# Компілятор шукає <код>.txt у своєму каталозі; кладемо і в bin, і в корінь.
cp "$tmp/koi8-u.txt" "$prefix/bin/21866.txt"
cp "$tmp/koi8-u.txt" "$prefix/21866.txt"

# Прапорець лише -Fm (завантажити карту). -Fc НЕ додаємо: він змушує
# компілятор перекодовувати рядкові літерали в UTF-8, і тоді літерали в
# образі не збігаються з байтами, прочитаними з файлів (саме через це
# icon_workbench не впізнавав підписів). Без -Fc джерело читається як є.
#
# Компілятор шукає <код>.txt у ПОТОЧНОМУ каталозі, а не в своєму: тому
# обгортка кладе карту в каталог збірки (якщо її там немає) і додає прапорці.
# -dWSM_CODEPAGE_KOI8U тут більше немає: після міграції 2026-12-21 у джерелах
# не лишилося жодного {$IFDEF WSM_CODEPAGE_KOI8U}, тож визначення нічого не
# вмикало. Директива острова - явна {$CODEPAGE 21866} у самому файлі.
cat > "$prefix/bin/fpc-koi8u" <<WRAP
#!/bin/sh
set -eu
real=\${FPC_KOI8U_REAL:-$prefix/bin/fpc}
map=$prefix/21866.txt
[ -f "\$map" ] || { echo "немає карти \$map" >&2; exit 1; }
[ -f 21866.txt ] || cp "\$map" 21866.txt
# Activate the per-file {\$CODEPAGE 21866} declarations.
exec "\$real" -Fm21866 "\$@"
WRAP
chmod +x "$prefix/bin/fpc-koi8u"
# Дві проби. Дерево тепер UTF-8, тому одна перевіряє UTF-8-директиву (файл у
# дереві), а друга - саму карту CP21866 (фікстур генеруємо тут, бо KOI8-U-байти
# в дереві заборонені: scripts/check-koi8u-display.sh вимагає UTF-8 всюди).
probe_dir="$tmp/codepage-directive-probe"
mkdir -p "$probe_dir"
repo=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)

# 1. Проба з дерева: директива UTF-8 читається побайтово без втрат.
probe_source="$repo/tools/pascal/utf8_codepage_directive_selftest.lpr"
[ -f "$probe_source" ] || fail "немає проби $probe_source"
probe_bin="$probe_dir/utf8-codepage-directive-selftest"
(
  cd "$probe_dir"
  "$prefix/bin/fpc-koi8u" -Mobjfpc -Sh -FU"$probe_dir" -FE"$probe_dir" \
    -o"$probe_bin" "$probe_source"
)
"$probe_bin" || fail "проба UTF-8-директиви не пройшла (код $?)"

# 2. Проба карти: KOI8-U-острів із директивою 21866. Літерал "Привіт" пишемо
#    вісьмома вісімковими escapes - це рівно байти KOI8-U F0 D2 C9 D7 A6 D4.
#    Без карти компілятор скаже "Unknown codepage 21866", і крок упаде - саме
#    той негативний контроль, заради якого карта й ставиться.
island="$probe_dir/cp21866-island-fixture.lpr"
{
  cat <<'ISLAND_HEAD'
{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Згенерований фікстур: KOI8-U-острів. У дереві його тримати не можна -
  там усі джерела мусять бути UTF-8. }
program cp21866_island_fixture;

{$mode objfpc}{$H+}
{$CODEPAGE 21866}

uses
  cwstring;

const
  RawExpected: array[1..6] of Byte = ($F0, $D2, $C9, $D7, $A6, $D4);

var
  RawText: RawByteString;
  I: LongInt;

begin
ISLAND_HEAD
  printf '  RawText := \047\360\322\311\327\246\324'
  cat <<'ISLAND_TAIL'
';
  if StringCodePage(RawText) <> 21866 then
    Halt(1);
  if Length(RawText) <> Length(RawExpected) then
    Halt(2);
  for I := 1 to Length(RawExpected) do
    if Ord(RawText[I]) <> RawExpected[I] then
      Halt(3);

  WriteLn('KOI8U_CODEPAGE_ISLAND_PASS');
end.
ISLAND_TAIL
} > "$island"
island_bin="$probe_dir/cp21866-island-fixture"
(
  cd "$probe_dir"
  "$prefix/bin/fpc-koi8u" -Mobjfpc -Sh -FU"$probe_dir" -FE"$probe_dir" \
    -o"$island_bin" "$island"
) || fail "фікстур CP21866 не скомпілювався - карта 21866 не читається"
"$island_bin" || fail "фікстур CP21866 не пройшов (код $?): карта є, але байти не ті"


echo "FPC-KOI8U-CODEPAGE-PASS: FPC $version; карта CP21866 (SHA-256 $expected) на місці"
