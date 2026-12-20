#!/bin/sh
# Байти, а не локаль: джерела в KOI8-U, і grep у UTF-8-локалі вважав би їх двійковими.
LC_ALL=C; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Ратчет: чуже кодування в тексті (KOI8-U там, де має бути, і навпаки).
#
# Три правила, за одним прогоном:
#
# 1. Файл, який у робочому дереві має бути KOI8-U (*.pas, *.lpr, *.md за
#    .gitattributes), не може бути валідним UTF-8 цілком: git тоді прочитає
#    його як KOI8-U і покладе в репозиторій подвійно перекодований блоб -
#    на GitHub видно сміття, а у файлі все ніби добре. Так було з
#    docs/audit/2026-12-20-static-audit.md.
# 2. У KOI8-U-файлі не може бути окремих рядків, дописаних у UTF-8: у
#    KOI8-U-читачі вони виглядають як "п" із рамкою замість кожної другої
#    літери, у читачі з іншою таблицею - рамками. Так у main з'явилися 32 рядки в шести файлах
#    (kistochka_lexer.pas, kistochka_ast.pas, kistochka_lexer_selftest.pas,
#    tools/pascal/Makefile, scripts/build-fpc-package.sh, .gitignore) -
#    кожен окремим комітом, див. PR #2791.
# 3. Файл, який має бути в UTF-8 (*.en.md, *.yml, *.json, LICENSE), не може
#    містити KOI8-U-байтів. Так було з README.en.md:20 і
#    docs/hardware/UPSTREAM-TOOLING.en.md:52,54.
#
# Правило: нуль порушень. Лічильник лише зменшується.
set -eu

root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
cd "$root"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# Байтова послідовність, характерна для UTF-8-кирилиці: старший байт D0/D1 і
# продовження 80-BF. У KOI8-U така пара теж можлива, тому кандидат далі
# перевіряється точним iconv -f UTF-8 -t UTF-8 по рядку.
utf8_cyr=$(printf '[\320\321][\200-\277]')

bad=0
checked=0
for f in $(git ls-files); do
  [ -f "$f" ] || continue
  # без не-ASCII байтів немає про що говорити
  LC_ALL=C grep -q '[^ -~\t]' "$f" 2>/dev/null || continue
  # двійкові (з NUL) не читаємо
  if ! LC_ALL=C tr -d '\000' < "$f" | cmp -s - "$f"; then
    continue
  fi
  checked=$((checked + 1))

  attr=$(git check-attr working-tree-encoding -- "$f" | sed 's/.*: //')
  is_utf8_file=no
  if iconv -f UTF-8 -t UTF-8 "$f" >/dev/null 2>&1; then
    is_utf8_file=yes
  fi

  if [ "$attr" = "KOI8-U" ] && [ "$is_utf8_file" = "yes" ]; then
    # правило 1
    echo "FOREIGN_ENCODING_UTF8_IN_KOI8U_FILE $f"
    bad=$((bad + 1))
    continue
  fi

  if [ "$is_utf8_file" = "no" ]; then
    # правило 2: файл у KOI8-U - у ньому не може бути UTF-8-рядків
    cand=$(LC_ALL=C grep -n -e "$utf8_cyr" "$f" | cut -d: -f1 || true)
    if [ -n "$cand" ]; then
      for n in $cand; do
        LC_ALL=C sed -n "${n}p" "$f" > "$tmp/line"
        if iconv -f UTF-8 -t UTF-8 "$tmp/line" >/dev/null 2>&1; then
          echo "FOREIGN_ENCODING_UTF8_LINE $f:$n"
          bad=$((bad + 1))
        fi
      done
    fi
    case $f in
      *.en.md|*.yml|*.json|LICENSE|LICENSES/*)
        # правило 3
        echo "FOREIGN_ENCODING_KOI8U_IN_UTF8_FILE $f"
        bad=$((bad + 1))
        ;;
    esac
    continue
  fi
  # правило 3: файли, які за конвенцією UTF-8
  case $f in
    *.en.md|*.yml|*.json|LICENSE|LICENSES/*)
      if [ "$is_utf8_file" = "no" ]; then
        echo "FOREIGN_ENCODING_KOI8U_IN_UTF8_FILE $f"
        bad=$((bad + 1))
      fi
      ;;
  esac
done


# ---------------------------------------------------------------------------
# Друга частина: перевірка відображення.
#
# Байти можуть бути "правильні", а відображення - ні: саме так було з
# docs/audit/2026-12-20-static-audit.md, де робоче дерево читалося добре, а
# блоб у репозиторії (те, що рендерить GitHub і будь-який UTF-8-читач) був
# подвійно перекодований. Тому перевіряємо не лише кодування файла, а те, що
# побачить читач:
#
#   1. блоб у репозиторії мусить бути валідним UTF-8 - інакше GitHub показує
#      заміни або сміття;
#   2. блоб мусить дорівнювати тому, що дає робоче дерево після перекодування
#      у UTF-8 за .gitattributes - інакше читач у редакторі й читач на GitHub
#      бачать різний текст;
#   3. у блобі не може бути U+FFFD - це слід втраченої конвертації, який уже
#      не відновлюється.
#
# Файли без не-ASCII байтів пропускаємо: рендерити нема чого.
render_bad=0
render_files=0
for f in $(git ls-files); do
  [ -f "$f" ] || continue
  LC_ALL=C grep -q '[^ -~\t]' "$f" 2>/dev/null || continue
  attr=$(git check-attr working-tree-encoding -- "$f" | sed 's/.*: //')
  # Перевіряємо відображення лише там, де блоб у репозиторії задуманий як UTF-8:
  # або .gitattributes перекодовує файл у UTF-8, або файл і так у UTF-8.
  # Решта (легасі-файли без атрибута, напр. *.scm/*.lisp у KOI8-U) рендеряться
  # на GitHub як є - це окрема робота, не цей ратчет.
  if [ "$attr" != "KOI8-U" ] && ! iconv -f UTF-8 -t UTF-8 "$f" >/dev/null 2>&1; then
    continue
  fi
  render_files=$((render_files + 1))
  git cat-file blob ":$f" > "$tmp/blob" 2>/dev/null || continue

  if ! iconv -f UTF-8 -t UTF-8 "$tmp/blob" >/dev/null 2>&1; then
    echo "RENDER_NOT_UTF8 $f"
    render_bad=$((render_bad + 1))
    continue
  fi

  case $attr in
    KOI8-U)
      iconv -f KOI8-U -t UTF-8 "$f" > "$tmp/expected" 2>/dev/null || continue
      ;;
    *)
      cp "$f" "$tmp/expected"
      ;;
  esac
  if ! cmp -s "$tmp/expected" "$tmp/blob"; then
    echo "RENDER_MISMATCH $f"
    render_bad=$((render_bad + 1))
  fi

  if LC_ALL=C grep -q "$(printf '\357\277\275')" "$tmp/blob"; then
    echo "RENDER_REPLACEMENT $f"
    render_bad=$((render_bad + 1))
  fi

done
echo "RENDER files=$render_files violations=$render_bad"

echo "FOREIGN_ENCODING files=$checked violations=$bad"
if [ "$bad" -gt 0 ] || [ "$render_bad" -gt 0 ]; then
  echo "ПОМИЛКА: кодування - $bad порушень, відображення - $render_bad порушень." >&2
  exit 1
fi
echo "OK: кодування і відображення збігаються"
