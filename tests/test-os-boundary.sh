#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Сторож межі шару має падати тоді, коли треба, і не світитися зеленим.
#
# Перевіряємо не «скрипт запускається», а кожну відповідь окремо:
#   1. справжнє дерево в межах - OK;
#   2. ядро рівно на межі - OK (межа включна);
#   3. ядро на один модуль більше - FAIL із названим винуватцем;
#   4. модулі межі (*_host.pas) не з'їдають бюджет - OK, навіть коли їх багато,
#      і їхній список видно в лозі в обох гілках;
#   5. згадка в кириличному коментарі не рахується - OK;
#   6. порожня тека - відмова, а не «нуль залежностей, усе добре»;
#   7. дерево без жодної залежності - це нуль, а не зламаний пошук;
#   8. борг зменшився, а межу не знизили - FAIL (храповик тримає);
#   9. форми uses, які легко пропустити, рахуються: малі літери, `;` з
#      наступного рядка, `SysUtils in 'x.pas'`, `System.SysUtils`.
#
# Наприкінці звіряється очікувана кількість перевірок: якщо якась зникла з
# коду, це провал, а не «менше перевірок, усе гаразд».
set -eu
LC_ALL=C; export LC_ALL

root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
guard="$root/scripts/check-os-boundary.sh"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/os-boundary.XXXXXX")
trap 'rm -rf "$tmp"' EXIT HUP INT TERM

checks=0
failures=0
expected_checks=18

check() {
  checks=$((checks + 1))
  if [ "$1" = "$2" ]; then
    echo "PASS $3"
  else
    failures=$((failures + 1))
    echo "FAIL $3 (очікували '$2', отримали '$1')"
  fi
}

# Перевірка «у виводі є рядок»: провал grep - це провал перевірки, а не
# мовчазний пропуск (раніше тут стояло `grep && check`, і зниклий grep просто
# не додавав перевірку, лишаючи зелений результат).
check_has() {
  if grep -qF "$1" "$tmp/out.txt"; then
    check "yes" "yes" "$2"
  else
    check "no" "yes" "$2"
  fi
}

# Модуль ядра: тягне SysUtils звичайним uses.
core_module() {
  printf 'unit %s;\n{$mode objfpc}\ninterface\nimplementation\nuses\n  SysUtils;\nend.\n' "$1" > "$2/$1.pas"
}

# Модуль межі шару: те саме, але ім'я закінчується на _host.
host_module() {
  printf 'unit %s;\n{$mode objfpc}\ninterface\nimplementation\nuses\n  SysUtils;\nend.\n' "$1" > "$2/$1.pas"
}

# Модуль без залежності: SysUtils лише в кириличному коментарі.
clean_module() {
  printf 'unit %s;\n{$mode objfpc}\n{ без SysUtils, без класів: ядро не тягне шар }\ninterface\nimplementation\nend.\n' "$1" > "$2/$1.pas"
}

# Модуль із формою uses, яку легко пропустити. SysUtils тут справжня
# залежність, тож гейт мусить її порахувати.
awkward_module() {
  case $1 in
    lower) printf 'unit %s;\n{$mode objfpc}\ninterface\nimplementation\nuses\n  sysutils;\nend.\n' "$2" > "$3/$2.pas" ;;
    eol) printf 'unit %s;\n{$mode objfpc}\ninterface\nimplementation\nuses\n  BaseUnix, SysUtils\n  ;\nend.\n' "$2" > "$3/$2.pas" ;;
    in) printf 'unit %s;\n{$mode objfpc}\ninterface\nimplementation\nuses\n  SysUtils in '"'"'sysutils.pas'"'"', BaseUnix;\nend.\n' "$2" > "$3/$2.pas" ;;
    dotted) printf 'unit %s;\n{$mode objfpc}\ninterface\nimplementation\nuses\n  System.SysUtils;\nend.\n' "$2" > "$3/$2.pas" ;;
  esac
}

run() {
  # Код виходу сторожа - це і є предмет перевірки, тож set -e тут вимкнено:
  # інакше перший очікуваний FAIL обірвав би весь тест.
  rc=0
  sh "$guard" "$1" >"$tmp/out.txt" 2>&1 || rc=$?
  echo "$rc"
}

# Заповнює теку N модулями ядра.
fill_core() {
  dir=$1
  count=$2
  i=1
  while [ "$i" -le "$count" ]; do
    core_module "vy_core_$i" "$dir"
    i=$((i + 1))
  done
}

# 1. Справжнє дерево.
check "$(run "$root/ui/src")" "0" "справжнє дерево ui/src у межах"

# 2. Рівно на межі.
tree="$tmp/at-limit"; mkdir -p "$tree"; fill_core "$tree" 21
check "$(run "$tree")" "0" "ядро рівно на межі 21 проходить"

# 3. На один більше.
tree="$tmp/over-limit"; mkdir -p "$tree"; fill_core "$tree" 22
check "$(run "$tree")" "1" "ядро 22 модулі валить гейт"
check_has "OS-LAYER-FAIL: 22 модулів ядра" "повідомлення називає число й межу"
check_has "vy_core_22.pas" "повідомлення називає винуватий модуль"

# 4. Багато модулів межі не з'їдають бюджет ядра, і їх видно в лозі.
tree="$tmp/host-many"; mkdir -p "$tree"; fill_core "$tree" 21
i=1
while [ "$i" -le 9 ]; do host_module "vy_part_${i}_host" "$tree"; i=$((i + 1)); done
check "$(run "$tree")" "0" "дев'ять модулів межі не рахуються в бюджет ядра"
check_has "OS-LAYER-HOST: межа шару, не рахується (9)" "модулі межі перелічені в лозі"

# Список межі видно й тоді, коли гейт червоний: інакше не побачити, що вже
# відсунуто за межу шару.
tree="$tmp/host-and-over"; mkdir -p "$tree"; fill_core "$tree" 22
host_module "vy_hidden_host" "$tree"
check "$(run "$tree")" "1" "перевищення з модулем межі теж валить гейт"
check_has "vy_hidden_host.pas" "у червоному стані список межі теж надруковано"

# 5. Кириличний коментар не рахується.
tree="$tmp/comment-only"; mkdir -p "$tree"; fill_core "$tree" 21
clean_module "vy_talks_about_sysutils" "$tree"
check "$(run "$tree")" "0" "згадка SysUtils у кириличному коментарі не рахується"

# 6. Порожня тека - це зламаний пошук, а не чисте дерево.
tree="$tmp/empty"; mkdir -p "$tree"
check "$(run "$tree")" "2" "порожня тека дає відмову, а не зелений"

# 7. Дерево без жодної залежності - це нуль, а не зламаний пошук. Гейт не має
# червоніти саме тоді, коли борг нарешті сплачено.
tree="$tmp/no-debt"; mkdir -p "$tree"
clean_module "vy_one" "$tree"; clean_module "vy_two" "$tree"
check "$(run "$tree")" "3" "дерево без боргу не вважається зламаним пошуком"

# 8. Храповик: борг зменшився, а межу не знизили - це провал із поясненням.
tree="$tmp/shrunk"; mkdir -p "$tree"; fill_core "$tree" 20
check "$(run "$tree")" "3" "борг нижче межі валить гейт, доки межу не знизять"
check_has "Знизьте CORE_MAX" "повідомлення каже, що саме змінити"

# 9. Форми uses, які легко пропустити.
for form in lower eol in dotted; do
  tree="$tmp/form-$form"; mkdir -p "$tree"; fill_core "$tree" 21
  awkward_module "$form" "vy_awkward" "$tree"
  check "$(run "$tree")" "1" "форма uses '$form' порахована як залежність"
done

echo "OS-BOUNDARY-GUARD checks=$checks failures=$failures"
if [ "$checks" -ne "$expected_checks" ]; then
  echo "FAIL кількість перевірок $checks, очікували $expected_checks: перевірка зникла з коду" >&2
  failures=$((failures + 1))
fi
[ "$failures" -eq 0 ] || exit 1
echo "OS-BOUNDARY-GUARD-PASS"
