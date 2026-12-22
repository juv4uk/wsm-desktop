#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Межа шару в ui/src: ядро інтерфейсу не тягне SysUtils.
#
# Навіщо саме так. Гейт раніше рахував усі vy_*.pas разом і ставив одне число.
# Через це кожен новий модуль межі (*_host.pas) з'їдав бюджет, призначений для
# боргу, який має прибрати vy_os: 20.12 додався vy_mcp_host, 22.12 -
# vy_install_image_host, і гейт мовчки почав падати на 26 при межі 25. Число
# тоді або піднімають, і воно перестає щось означати, або прибирають SysUtils
# там, де він потрібен за призначенням.
#
# Тому рахуються окремо:
#   * ядро - модулі, які мають жити без SysUtils; для них є межа;
#   * межа - модулі *_host.pas: вони й є точка, де SysUtils дозволений
#     (docs/K3-DEPENDENCIES.md, vy_install_host). Їхня кількість не обмежена,
#     але їхній список друкується, щоб приховати залежність перейменуванням
#     у *_host.pas було видно в лозі.
#
# Коди виходу: 0 - у межах, 1 - ядро перевищило межу, 2 - немає джерел.
set -eu
LC_ALL=C; export LC_ALL

root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
src=${1:-$root/ui/src}

# Скільком модулям ядра дозволено тягнути SysUtils. Далі - лише зменшення:
# хто додає залежність у ядрі, той або прибирає стільки ж, або доводить
# окремо, чому межа має зрости.
CORE_MAX=21

# Справжній uses, а не згадка в коментарі: рядок починається з uses (або з
# переліку імен після нього) і SysUtils стоїть як окреме ім'я до коми чи
# крапки з комою.
pattern='^[[:space:]]*(uses[[:space:]]+)?[A-Za-z0-9_,{}[:space:]]*SysUtils[[:space:]]*[,;]'

[ -d "$src" ] || { echo "OS-LAYER-FAIL: немає теки $src" >&2; exit 2; }

all=$(grep -lE "$pattern" "$src"/vy_*.pas 2>/dev/null || true)
if [ -z "$all" ]; then
  echo "OS-LAYER-FAIL: у $src не знайдено жодного vy_*.pas - це зламаний пошук, а не чисте дерево" >&2
  exit 2
fi
sources=$(ls "$src"/vy_*.pas 2>/dev/null | wc -l | tr -d ' ')
[ "$sources" -gt 0 ] || { echo "OS-LAYER-FAIL: у $src немає vy_*.pas" >&2; exit 2; }

host=$(printf '%s\n' "$all" | grep -E '_host\.pas$' || true)
core=$(printf '%s\n' "$all" | grep -vE '_host\.pas$' || true)

core_n=$(printf '%s' "$core" | grep -c '\.pas$' || true)
host_n=$(printf '%s' "$host" | grep -c '\.pas$' || true)
[ -n "$core_n" ] || core_n=0
[ -n "$host_n" ] || host_n=0

if [ "$core_n" -gt "$CORE_MAX" ]; then
  echo "OS-LAYER-FAIL: $core_n модулів ядра тягнуть SysUtils, межа $CORE_MAX" >&2
  printf '%s\n' "$core" | sed -e "s#^$src/##" -e 's/^/  /' >&2
  echo "Замініть на vy_os (див. docs/K3-DEPENDENCIES.md)." >&2
  echo "Модулі *_host.pas - це сама межа шару, їхня кількість не обмежена." >&2
  exit 1
fi

echo "OS-LAYER-OK: ядро $core_n модулів тягнуть SysUtils (межа $CORE_MAX) з $sources vy_*.pas"
if [ "$host_n" -gt 0 ]; then
  echo "OS-LAYER-HOST: межа шару, не рахується ($host_n):"
  printf '%s\n' "$host" | sed -e "s#^$src/##" -e 's/^/  /'
fi
