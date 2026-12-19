#!/bin/sh
# Байти, а не локаль: джерела й документи - KOI8-U, ╕ grep у UTF-8
# локал╕ вважав би ╖х дв╕йковими (docs/encoding/KOI8U-MIGRATION-MAP.md).
LC_ALL=C; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Три м╕н╕мальн╕ правки в сирцях IDE fp (packages/ide) для "Вишн╕" (#948, ADR 0012):
#   fp.pas      п╕дключа╓ драйвери Video/Keyboard/Mouse (vyshnia_drv) першим модулем;
#   fpide.pas   п╕дключа╓ м╕ст меню, хова╓ власну стр╕чку меню й кличе м╕ст з Idle.
# Запуск: sh patch-ide.sh КАТАЛОГ_packages/ide [КАТАЛОГ_packages/fv/src]. Правки лише додають рядки (не зм╕нюють
# наявн╕), тож зрозум╕ло, що саме вносить Вишня. Код IDE лиша╓ться п╕д сво╓ю л╕ценз╕╓ю.
set -e
D="$1"
[ -f "$D/fp.pas" ] && [ -f "$D/fpide.pas" ] || { echo "нема╓ fp.pas/fpide.pas у $D" >&2; exit 1; }
# сирц╕ можуть бути з к╕нцями рядк╕в CRLF: приводимо до LF, щоб шаблони sed зб╕гались
sed -i 's/\r$//' "$D/fp.pas" "$D/fpide.pas"
# 1. драйвери: перший модуль у uses головно╖ програми
sed -i '0,/^uses/s//uses\n  vyshnia_drv,/' "$D/fp.pas"
# 2. м╕ст меню: перший uses п╕сля implementation
sed '/^implementation/,/^uses$/ {
  /^uses$/a\
  vyshnia_menu,
}' "$D/fpide.pas" > "$D/fpide.pas.new"
mv "$D/fpide.pas.new" "$D/fpide.pas"
# 3. сховати стр╕чку меню п╕сля вставки й кликати м╕ст з Idle
sed -i 's/^   Insert(MenuBar);$/   Insert(MenuBar);\n   VyshniaMenuHide(MenuBar);/' "$D/fpide.pas"
sed -i '/^procedure TIDEApp.Idle;$/,/^end;$/s/^  inherited Idle;$/  inherited Idle;\n  VyshniaMenuIdle(MenuBar);/' "$D/fpide.pas"
# 4. укра╖нськ╕ назви: sed-сценар╕й з╕ сталими меню, д╕алог╕в ╕ Free Vision (див. wsm_gen_uk_ide.pas);
#    другий аргумент (каталог packages/fv/src) ╕ сценар╕й потр╕бн╕ разом
if [ -n "$2" ] && [ -f "$(dirname "$0")/uk-ide.sed" ]; then
  for f in "$D"/*.pas "$D"/*.inc "$2"/*.pas "$2"/*.inc; do
    sed -i 's/\r$//' "$f"
    sed -E -i -f "$(dirname "$0")/uk-ide.sed" "$f"
  done
fi
grep -c "vyshnia_drv" "$D/fp.pas" | grep -q 1
grep -c "vyshnia_menu," "$D/fpide.pas" | grep -q 1
grep -c "VyshniaMenuHide(MenuBar)" "$D/fpide.pas" | grep -q 1
grep -c "VyshniaMenuIdle(MenuBar)" "$D/fpide.pas" | grep -q 1
