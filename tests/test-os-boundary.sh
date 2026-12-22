#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Сторож межі шару має падати тоді, коли треба, і не світитися зеленим.
#
# Перевіряємо не «скрипт запускається», а шість різних відповідей:
#   1. справжнє дерево в межах - OK;
#   2. ядро рівно на межі - OK (межа включна);
#   3. ядро на один модуль більше - FAIL;
#   4. модулі межі (*_host.pas) не з'їдають бюджет - OK навіть коли їх багато;
#   5. SysUtils у коментарі не рахується як залежність - OK;
#   6. порожня тека - FAIL, а не «нуль залежностей, усе добре».
set -eu
LC_ALL=C; export LC_ALL

root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
guard="$root/scripts/check-os-boundary.sh"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/os-boundary.XXXXXX")
trap 'rm -rf "$tmp"' EXIT HUP INT TERM

checks=0
failures=0

check() {
  checks=$((checks + 1))
  if [ "$1" = "$2" ]; then
    echo "PASS $3"
  else
    failures=$((failures + 1))
    echo "FAIL $3 (очікували '$2', отримали '$1')"
  fi
}

# Файл модуля ядра: тягне SysUtils справжнім uses.
core_module() {
  printf 'unit %s;\n{$mode objfpc}\ninterface\nimplementation\nuses\n  SysUtils;\nend.\n' "$1" > "$2/$1.pas"
}

# Файл модуля межі: те саме, але ім'я закінчується на _host.
host_module() {
  printf 'unit %s;\n{$mode objfpc}\ninterface\nimplementation\nuses\n  SysUtils;\nend.\n' "$1" > "$2/$1.pas"
}

# Файл без залежності: SysUtils лише в коментарі.
clean_module() {
  printf 'unit %s;\n{$mode objfpc}\n{ без SysUtils: ядро не тягне шар }\ninterface\nimplementation\nend.\n' "$1" > "$2/$1.pas"
}

run() {
  # Код виходу сторожа - це і є предмет перевірки, тож set -e тут вимкнено:
  # інакше перший очікуваний FAIL обірвав би весь тест.
  rc=0
  sh "$guard" "$1" >"$tmp/out.txt" 2>&1 || rc=$?
  echo "$rc"
}

# 1. Справжнє дерево.
check "$(run "$root/ui/src")" "0" "справжнє дерево ui/src у межах"

# 2. Рівно на межі: 21 модуль ядра з SysUtils.
tree="$tmp/at-limit"
mkdir -p "$tree"
i=1
while [ "$i" -le 21 ]; do core_module "vy_core_$i" "$tree"; i=$((i + 1)); done
check "$(run "$tree")" "0" "ядро рівно на межі 21 проходить"

# 3. На один більше.
tree="$tmp/over-limit"
mkdir -p "$tree"
i=1
while [ "$i" -le 22 ]; do core_module "vy_core_$i" "$tree"; i=$((i + 1)); done
check "$(run "$tree")" "1" "ядро 22 модулі валить гейт"
grep -q 'OS-LAYER-FAIL: 22 модулів ядра' "$tmp/out.txt" && check "yes" "yes" "повідомлення називає число й межу"
grep -q 'vy_core_22.pas' "$tmp/out.txt" && check "yes" "yes" "повідомлення називає винуватий модуль"

# 4. Багато модулів межі не з'їдають бюджет ядра.
tree="$tmp/host-many"
mkdir -p "$tree"
i=1
while [ "$i" -le 21 ]; do core_module "vy_core_$i" "$tree"; i=$((i + 1)); done
i=1
while [ "$i" -le 9 ]; do host_module "vy_part_${i}_host" "$tree"; i=$((i + 1)); done
check "$(run "$tree")" "0" "дев'ять модулів межі не рахуються в бюджет ядра"
grep -q 'OS-LAYER-HOST: межа шару, не рахується (9)' "$tmp/out.txt" && \
  check "yes" "yes" "модулі межі перелічені в лозі, а не приховані"

# 5. SysUtils у коментарі - не залежність.
tree="$tmp/comment-only"
mkdir -p "$tree"
i=1
while [ "$i" -le 21 ]; do core_module "vy_core_$i" "$tree"; i=$((i + 1)); done
clean_module "vy_talks_about_sysutils" "$tree"
check "$(run "$tree")" "0" "згадка SysUtils у коментарі не рахується"

# 6. Порожня тека - це зламаний пошук, а не чисте дерево.
tree="$tmp/empty"
mkdir -p "$tree"
check "$(run "$tree")" "2" "порожня тека дає відмову, а не зелений"

echo "OS-BOUNDARY-GUARD checks=$checks failures=$failures"
[ "$failures" -eq 0 ] || exit 1
echo "OS-BOUNDARY-GUARD-PASS"
