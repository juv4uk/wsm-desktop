#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Вчить закр╕плений FPC читати KOI8-U: кладе карту CP21866 у каталог
# комп╕лятора ╕ ставить обгортку `fpc`, яка дода╓ -Fm21866 -Fc21866.
#
# Нав╕що: FPC 3.3.1 без карти не зна╓ `AnsiString(21866)` ╕ пада╓ з
# "Unknown codepage "21866"", а джерела Вишн╕ - KOI8-U. Карта - штатна,
# з дерева FPC, закр╕плена хешем; власно╖ таблиц╕ не трима╓мо.
#
# Використання: prepare-fpc-koi8u-codepage.sh ПРЕФ╤КС_FPC
LC_ALL=C; export LC_ALL
set -eu

fail() { echo "FPC-KOI8U-CODEPAGE-FAIL: $*" >&2; exit 1; }

[ $# -eq 1 ] || fail "usage: $0 FPC_PREFIX"
prefix=$1
real=$prefix/bin/fpc
[ -x "$real" ] || fail "нема╓ $real"
version=$("$real" -iV)
[ "$version" = "3.3.1" ] || fail "оч╕кували FPC 3.3.1, ма╓мо $version"

# Та сама карта, що в дерев╕ FPC (rtl/ucmaps/koi8-u.txt), закр╕плена ком╕том
# ╕ хешем: п╕дм╕на непом╕тно не пройде.
commit=9f09d0a4273d3a5430196b8404a32978938af0c1
expected=854bad6ab67c3644c7b60758cff3d0f30eb54dc45a354c3e5ce470da4015f042
url="https://raw.githubusercontent.com/fpc/FPCSource/$commit/rtl/ucmaps/koi8-u.txt"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
command -v curl >/dev/null 2>&1 || fail "потр╕бен curl"
curl --fail --location --silent --show-error --retry 3 -o "$tmp/koi8-u.txt" "$url" \
  || fail "не вдалося завантажити карту"
printf '%s  %s\n' "$expected" "$tmp/koi8-u.txt" | sha256sum --check --status \
  || fail "хеш карти не зб╕га╓ться"

# Комп╕лятор шука╓ <код>.txt у сво╓му каталоз╕; кладемо ╕ в bin, ╕ в кор╕нь.
cp "$tmp/koi8-u.txt" "$prefix/bin/21866.txt"
cp "$tmp/koi8-u.txt" "$prefix/21866.txt"

# Прапорець лише -Fm (завантажити карту). -Fc НЕ дода╓мо: в╕н змушу╓
# комп╕лятор перекодовувати рядков╕ л╕терали в UTF-8, ╕ тод╕ л╕терали в
# образ╕ не зб╕гаються з байтами, прочитаними з файл╕в (саме через це
# icon_workbench не вп╕знавав п╕дпис╕в). Без -Fc джерело чита╓ться як ╓.
#
# Комп╕лятор шука╓ <код>.txt у ПОТОЧНОМУ каталоз╕, а не в сво╓му: тому
# обгортка кладе карту в каталог зб╕рки (якщо ╖╖ там нема╓) ╕ дода╓ прапорц╕.
cat > "$prefix/bin/fpc-koi8u" <<WRAP
#!/bin/sh
set -eu
real=\${FPC_KOI8U_REAL:-$prefix/bin/fpc}
map=$prefix/21866.txt
[ -f "\$map" ] || { echo "нема╓ карти \$map" >&2; exit 1; }
[ -f 21866.txt ] || cp "\$map" 21866.txt
# Activate the per-file {\$CODEPAGE KOI8-U} declarations.
exec "\$real" -Fm21866 -dWSM_CODEPAGE_KOI8U "\$@"
WRAP
chmod +x "$prefix/bin/fpc-koi8u"
# Verify that the source-local KOI8-U directive is active and lossless.
probe_dir="$tmp/codepage-directive-probe"
mkdir -p "$probe_dir"
repo=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)

probe_source="$repo/tools/pascal/koi8u_codepage_directive_selftest.lpr"
probe_bin="$probe_dir/koi8u-codepage-directive-selftest"
(
  cd "$probe_dir"
  "$prefix/bin/fpc-koi8u" -Mobjfpc -Sh -FU"$probe_dir" -FE"$probe_dir" \
    -o"$probe_bin" "$probe_source"
)
"$probe_bin"


echo "FPC-KOI8U-CODEPAGE-PASS: FPC $version; карта CP21866 (SHA-256 $expected) на м╕сц╕"
