#!/bin/sh
# Байти, а не локаль: джерела й документи - KOI8-U, і grep у UTF-8
# локалі вважав би їх двійковими (docs/encoding/KOI8U-MIGRATION-MAP.md).
LC_ALL=C; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Три мінімальні правки в сирцях IDE fp (packages/ide) для "Вишні" (#948, ADR 0012):
#   fp.pas      підключає драйвери Video/Keyboard/Mouse (vyshnia_drv) першим модулем;
#   fpide.pas   підключає міст меню, ховає власну стрічку меню й кличе міст з Idle.
# Запуск: sh patch-ide.sh КАТАЛОГ_packages/ide [КАТАЛОГ_packages/fv/src]. Правки лише додають рядки (не змінюють
# наявні), тож зрозуміло, що саме вносить Вишня. Код IDE лишається під своєю ліцензією.
set -e
D="$1"
[ -f "$D/fp.pas" ] && [ -f "$D/fpide.pas" ] || { echo "немає fp.pas/fpide.pas у $D" >&2; exit 1; }
# сирці можуть бути з кінцями рядків CRLF: приводимо до LF, щоб шаблони sed збігались
sed -i 's/\r$//' "$D/fp.pas" "$D/fpide.pas"
# 1. драйвери: перший модуль у uses головної програми
sed -i '0,/^uses/s//uses\n  vyshnia_drv,/' "$D/fp.pas"
# 2. міст меню: перший uses після implementation
sed '/^implementation/,/^uses$/ {
  /^uses$/a\
  vyshnia_menu,
}' "$D/fpide.pas" > "$D/fpide.pas.new"
mv "$D/fpide.pas.new" "$D/fpide.pas"
# 3. сховати стрічку меню після вставки й кликати міст з Idle
sed -i 's/^   Insert(MenuBar);$/   Insert(MenuBar);\n   VyshniaMenuHide(MenuBar);/' "$D/fpide.pas"
sed -i '/^procedure TIDEApp.Idle;$/,/^end;$/s/^  inherited Idle;$/  inherited Idle;\n  VyshniaMenuIdle(MenuBar);/' "$D/fpide.pas"
# 4. українські назви: sed-сценарій зі сталими меню, діалогів і Free Vision (див. wsm_gen_uk_ide.pas);
#    другий аргумент (каталог packages/fv/src) і сценарій потрібні разом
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
