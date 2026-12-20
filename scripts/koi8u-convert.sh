#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Детерміноване перекодування текстових джерел у KOI8-U (вказівка власника #2506).
#
# KOI8-U — 8-бітне кодування, сумісне з ASCII: латинські літери, цифри, знаки
# й переноси лишаються тими самими байтами, змінюються лише кириличні.
# Тому перекодування — це iconv, а не місяць ручної роботи.
#
# Символи, яких KOI8-U не має, замінюються за конвенцією репозиторію:
#   « » -> ~   (так уже записано в kernel/wsm_block_info.pas)
#   — – -> -   … -> ...   “ ” -> "   NBSP -> пробіл
#   ‘ ’ ʼ (апостроф) -> ' поза літералом і '' усередині літерала
# Файл, який не вдається перекодувати після цього, друкується як ПРОПУЩЕНО
# і не змінюється: краще видима відмова, ніж тихо зіпсований байт.
#
# Використання:
#   sh scripts/koi8u-convert.sh [--write] [шлях ...]
# Без шляхів бере всі відстежені текстові джерела. Без --write лише показує.
set -eu

write=0
[ "${1:-}" = "--write" ] && { write=1; shift; }

root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
cd "$root"

if [ "$#" -gt 0 ]; then
  files=$(git ls-files -- "$@")
else
  files=$(git ls-files '*.pas' '*.lpr' '*.pp' '*.inc' '*.sh' '*.md' '*.txt' '*.yml' '*.yaml')
fi

changed=0
skipped=0
mixed=0
utf8_line=$(printf '[\320\321][\200-\277]')
tmp=$(mktemp)
trap 'rm -f "$tmp" "$tmp.map" "$tmp.raw"' EXIT

# Межі, які НЕ перекодовуємо (див. docs/encoding/ENCODING-STANDARD.md):
#   .github/** і *.json - GitHub не запускає перевірок із KOI8-U-воркфлоу;
#   LICENSE*/LICENSES/** - канонічний текст ліцензії, чіпати не можна;
#   сам конвертер - він описує UTF-8-шаблони, у KOI8-U їх не виразити;
#   проєкція ALGO, латинка, генератор uk-ide, шрифтове дослідження й два
#   вектори codegen - вони за задумом читають UTF-8.
skip_path() {
  case "$1" in
    .github/*|*.json) return 0 ;;
    LICENSE*|LICENSES/*) return 0 ;;
    scripts/koi8u-convert.sh) return 0 ;;
    tools/pascal/wsm_pascal_ua*.pas) return 0 ;;
    tools/pascal/wsm_latynka.pas|tools/pascal/latunka*.pas) return 0 ;;
    tools/pascal/wsm_gen_uk_ide.pas) return 0 ;;
    tools/pascal/wsm_fpc_diagnostics_selftest.pas) return 0 ;;
    ui/fonts/studies/*) return 0 ;;
    tools/pascal/kistochka/compat/codegen/kernel_for_global_counter.pas) return 0 ;;
    tools/pascal/kistochka/compat/codegen/kernel_shortstring_copy.pas) return 0 ;;
  esac
  return 1
}

for f in $files; do
  [ -f "$f" ] || continue
  if skip_path "$f"; then
    continue
  fi
  # Уже KOI8-U або двійкове: не читається як UTF-8 — не чіпаємо.
  if ! iconv -f UTF-8 -t UTF-8 "$f" >/dev/null 2>&1; then
    # Файл уже не UTF-8. Але в ньому можуть бути окремі UTF-8-рядки (так у main
    # з'явилися 32 зіпсовані рядки): цей конвертер їх не лікує і раніше мовчав.
    if LC_ALL=C grep -q '[^ -~\t]' "$f" && \
       LC_ALL=C grep -qE "$utf8_line" "$f"; then
      echo "KOI8U_CONVERT змішаний (лишено як є): $f"
      mixed=$((mixed + 1))
    fi
    continue
  fi
  # Чистий ASCII перекодовувати нема сенсу.
  if ! LC_ALL=C grep -q '[^ -~	]' "$f"; then
    continue
  fi

  LC_ALL=C.UTF-8 sed -e 's/«/"/g' -e 's/»/"/g' \
      -e 's/—/-/g' -e 's/–/-/g' -e 's/…/.../g' \
      -e 's/“/"/g' -e 's/”/"/g' -e 's/ / /g' \
      -e 's/→/->/g' -e 's/←/<-/g' -e 's/↑/^/g' -e 's/↓/v/g' \
      -e 's/×/x/g' -e 's/№/N/g' -e 's/•/*/g' -e 's/§/п./g' -e 's/₴/грн/g' \
      "$f" > "$tmp.raw"

  # Апостроф усередині рядкового літерала мусить стати ПОДВОЄНИМ (''),
  # інакше літерал рветься і компілятор бачить illegal character.
  # Рядкові літерали в Pascal не перетинають межі рядка, тож рахуємо стан
  # лапок у межах рядка.
  perl -CSD -pe 'my $s=0; my $o=""; for my $c (split //) {
      if ($c eq "\x27") { $s=!$s; $o.=$c }
      elsif ($c =~ /[\x{2018}\x{2019}\x{02BC}]/) { $o .= $s ? "\x27\x27" : "\x27" }
      else { $o.=$c } } $_=$o' "$tmp.raw" > "$tmp.map"

  if ! iconv -f UTF-8 -t KOI8-U "$tmp.map" > "$tmp" 2>/dev/null; then
    echo "ПРОПУЩЕНО (символ поза KOI8-U): $f"
    skipped=$((skipped + 1))
    continue
  fi

  if cmp -s "$tmp" "$f"; then
    continue
  fi

  changed=$((changed + 1))
  if [ "$write" -eq 1 ]; then
    cat "$tmp" > "$f"
    echo "перекодовано: $f"
  else
    echo "буде перекодовано: $f"
  fi
done

if [ "$write" -eq 1 ]; then
  echo "KOI8U_CONVERT changed=$changed skipped=$skipped"
else
  echo "KOI8U_CONVERT dry-run changed=$changed skipped=$skipped mixed=$mixed (додай --write)"
fi
