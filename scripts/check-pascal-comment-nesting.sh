#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Заборона вкладених блокових коментарів у Pascal-джерелах.
#
# FPC ВКЛАДАЄ блокові коментарі: '{' усередині '{ ... }' відкриває рівень 2,
# і єдина '}' закриває лише його. Зовнішній коментар тоді ковтає решту файла,
# і компілятор каже "Fatal: Unexpected end of file" за сотні рядків від місця
# події. Єдиний ранній сигнал - попередження "Comment level 2 found", яке
# губиться в лозі. Так зламався tools/pascal/kistochka/kistochka.lpr у #2835:
# у коментарі стояв літерал '{'.
#
# Правило просте: глибина блокового коментаря ніколи не перевищує 1 і на кінці
# файла дорівнює 0. Літеральна дужка в коментарі - це помилка, а не стиль.
#
# Храповик. Частина файлів - фікстури лексера Кісточки, де вкладеність є
# предметом перевірки, а не вадою. Такі файли перелічені з причиною в
# tests/pascal-comment-nesting-known.txt; для них сторож мовчить. Запис, який
# більше не потрібен (файл виправили або видалили), валить сторож так само, як
# і новий випадок: інакше список тихо гниє і перестає щось означати.
#
# Вжиток: check-pascal-comment-nesting.sh [КОРІНЬ]
set -eu
LC_ALL=C; export LC_ALL

root=${1:-$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)}
root=$(CDPATH= cd -- "$root" && pwd -P)
known=${PASCAL_NESTING_KNOWN:-$root/tests/pascal-comment-nesting-known.txt}
cd "$root"

[ -f "$known" ] || { echo "PASCAL-COMMENT-NESTING-FAIL: немає списку храповика: $known" >&2; exit 2; }

known_paths=' '
while IFS= read -r line; do
  case "$line" in
    ''|'#'*) continue ;;
  esac
  known_paths="$known_paths${line%%[[:space:]]*#*} "
done < "$known"

bad=0
stale=0
known_seen=' '
checked=0
for file in $(git -C "$root" ls-files '*.pas' '*.lpr' '*.pp'); do
  [ -f "$file" ] || continue
  checked=$((checked + 1))
  report=$(awk -v f="$file" '
    BEGIN { depth = 0; max = 0; i = 0; n = 0; line = 1; instring = 0 }
    {
      line = NR
      n = length($0)
      for (i = 1; i <= n; i++) {
        c = substr($0, i, 1)
        if (instring) {
          if (c == "\047") {
            if (substr($0, i + 1, 1) == "\047") { i++ } else { instring = 0 }
          }
          continue
        }
        if (depth == 0 && c == "/" && substr($0, i + 1, 1) == "/") { break }
        if (depth == 0 && c == "\047") { instring = 1; continue }
        if (c == "{" ) { depth++; if (depth > max) max = depth; continue }
        if (c == "}" && depth > 0) { depth--; continue }
        if (c == "(" && substr($0, i + 1, 1) == "*") { depth++; if (depth > max) max = depth; i++; continue }
        if (c == "*" && substr($0, i + 1, 1) == ")" && depth > 0) { depth--; i++; continue }
      }
    }
    END {
      if (max > 1) printf "%s: вкладеність блокового коментаря сягає %d (рядок %d)\n", f, max, line
      if (depth != 0) printf "%s: блоковий коментар не закритий (глибина %d на кінці файла)\n", f, depth
    }
  ' "$file")
  if [ -n "$report" ]; then
    case "$known_paths" in
      *" $file "*) known_seen="$known_seen$file " ;;
      *) printf '%s\n' "$report" >&2; bad=$((bad + 1)) ;;
    esac
  fi
done

# Кожен запис храповика мусить бути справді потрібним і справді чинним.
for entry in $known_paths; do
  case "$known_seen" in
    *" $entry "*) ;;
    *) printf '%s\n' "$entry: запис храповика застарів - файл більше не має вкладених коментарів або його немає" >&2
       stale=$((stale + 1)) ;;
  esac
done

[ "$checked" -gt 0 ] || { echo "PASCAL-COMMENT-NESTING-FAIL: не знайдено Pascal-джерел" >&2; exit 2; }
if [ "$bad" -gt 0 ] || [ "$stale" -gt 0 ]; then
  echo "PASCAL-COMMENT-NESTING-FAIL: $bad файлів із вкладеними блоковими коментарями з $checked, застарілих записів храповика: $stale" >&2
  echo "Приберіть літеральні дужки з коментарів: FPC вкладає коментарі, і зовнішній ковтає файл." >&2
  exit 1
fi
echo "PASCAL-COMMENT-NESTING-PASS: $checked Pascal-джерел, вкладених коментарів немає, храповик чинний"
