#!/bin/sh
# Байти, а не локаль: джерела в KOI8-U, ╕ grep у UTF-8-локал╕ вважав би ╖х дв╕йковими.
LC_ALL=C; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Ратчет: чуже кодування в текст╕ (KOI8-U там, де ма╓ бути, ╕ навпаки).
#
# Три правила, за одним прогоном:
#
# 1. Файл, який у робочому дерев╕ ма╓ бути KOI8-U (*.pas, *.lpr, *.md за
#    .gitattributes), не може бути вал╕дним UTF-8 ц╕лком: git тод╕ прочита╓
#    його як KOI8-U ╕ покладе в репозитор╕й подв╕йно перекодований блоб -
#    на GitHub видно см╕ття, а у файл╕ все н╕би добре. Так було з
#    docs/audit/2026-12-20-static-audit.md.
# 2. У KOI8-U-файл╕ не може бути окремих рядк╕в, дописаних у UTF-8: у
#    KOI8-U-читач╕ вони виглядають як "п" ╕з рамкою зам╕сть кожно╖ друго╖
#    л╕тери, у читач╕ з ╕ншою таблицею - рамками. Так у main з'явилися 32 рядки в шести файлах
#    (kistochka_lexer.pas, kistochka_ast.pas, kistochka_lexer_selftest.pas,
#    tools/pascal/Makefile, scripts/build-fpc-package.sh, .gitignore) -
#    кожен окремим ком╕том, див. PR #2791.
# 3. Файл, який ма╓ бути в UTF-8 (*.en.md, *.yml, *.json, LICENSE), не може
#    м╕стити KOI8-U-байт╕в. Так було з README.en.md:20 ╕
#    docs/hardware/UPSTREAM-TOOLING.en.md:52,54.
#
# Правило: нуль порушень. Л╕чильник лише зменшу╓ться.
set -eu

root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
cd "$root"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp" "$tmp".*' EXIT

# Байтова посл╕довн╕сть, характерна для UTF-8-кирилиц╕: старший байт D0/D1 ╕
# продовження 80-BF. У KOI8-U така пара теж можлива, тому кандидат дал╕
# перев╕ря╓ться точним iconv -f UTF-8 -t UTF-8 по рядку.
utf8_cyr=$(printf '[\320\321][\200-\277]')
# видображення: "о"/"я" + рамка (або латиницьке дообабнення) або U+FFFD.
mojibake=$(printf '(\320\277|\321\217)(\342\224|\342\225|\342\226|\342\227|\303\267)')


bad=0
checked=0
for f in $(git ls-files); do
  [ -f "$f" ] || continue
  # без не-ASCII байт╕в нема╓ про що говорити
  LC_ALL=C grep -q '[^ -~\t]' "$f" 2>/dev/null || continue
  # дв╕йков╕ (з NUL) не чита╓мо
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
    # правило 2: файл у KOI8-U - у ньому не може бути UTF-8-рядк╕в
    cand=$(LC_ALL=C grep -n -e "$utf8_cyr" "$f" | cut -d: -f1 || true)
    if [ -n "$cand" ]; then
      for n in $cand; do
        LC_ALL=C sed -n "${n}p" "$f" > "$tmp.line"
        if iconv -f UTF-8 -t UTF-8 "$tmp.line" >/dev/null 2>&1; then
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
  # правило 3: файли, як╕ за конвенц╕╓ю UTF-8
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
# Друга частина: перев╕рка в╕дображення.
#
# Байти можуть бути "правильн╕", а в╕дображення - н╕: саме так було з
# docs/audit/2026-12-20-static-audit.md, де робоче дерево читалося добре, а
# блоб у репозитор╕╖ (те, що рендерить GitHub ╕ будь-який UTF-8-читач) був
# подв╕йно перекодований. Тому перев╕ря╓мо не лише кодування файла, а те, що
# побачить читач:
#
#   1. блоб у репозитор╕╖ мусить бути вал╕дним UTF-8 - ╕накше GitHub показу╓
#      зам╕ни або см╕ття;
#   2. блоб мусить дор╕внювати тому, що да╓ робоче дерево п╕сля перекодування
#      у UTF-8 за .gitattributes - ╕накше читач у редактор╕ й читач на GitHub
#      бачать р╕зний текст;
#   3. у блоб╕ не може бути U+FFFD - це сл╕д втрачено╖ конвертац╕╖, який уже
#      не в╕дновлю╓ться.
#
# Файли без не-ASCII байт╕в пропуска╓мо: рендерити нема чого.
render_bad=0
render_files=0
for f in $(git ls-files); do
  [ -f "$f" ] || continue
  LC_ALL=C grep -q '[^ -~\t]' "$f" 2>/dev/null || continue
  attr=$(git check-attr working-tree-encoding -- "$f" | sed 's/.*: //')
  # Перев╕ря╓мо в╕дображення лише там, де блоб у репозитор╕╖ задуманий як UTF-8:
  # або .gitattributes перекодову╓ файл у UTF-8, або файл ╕ так у UTF-8.
  # Решта (легас╕-файли без атрибута, напр. *.scm/*.lisp у KOI8-U) рендеряться
  # на GitHub як ╓ - це окрема робота, не цей ратчет.
  if [ "$attr" != "KOI8-U" ] && ! iconv -f UTF-8 -t UTF-8 "$f" >/dev/null 2>&1; then
    continue
  fi
  render_files=$((render_files + 1))
  git cat-file blob ":$f" > "$tmp.blob" 2>/dev/null || continue

  # мебагато видображення в KOI8-U-витагеви:
  # вививо все тест воно як смЁття.
  if ! iconv -f UTF-8 -t UTF-8 "$f" >/dev/null 2>&1 && \
     iconv -f KOI8-U -t UTF-8 "$f" > "$tmp.wt" 2>/dev/null; then
    if LC_ALL=C grep -qE "$mojibake" "$tmp.wt"; then
      echo "RENDER_MOJIBAKE_KOI8U $f"
      render_bad=$((render_bad + 1))
    fi
  fi

  if ! iconv -f UTF-8 -t UTF-8 "$tmp.blob" >/dev/null 2>&1; then
    echo "RENDER_NOT_UTF8 $f"
    render_bad=$((render_bad + 1))
    continue
  fi

  case $attr in
    KOI8-U)
      iconv -f KOI8-U -t UTF-8 "$f" > "$tmp.expected" 2>/dev/null || continue
      ;;
    *)
      cp "$f" "$tmp.expected"
      ;;
  esac
  if ! cmp -s "$tmp.expected" "$tmp.blob"; then
    echo "RENDER_MISMATCH $f"
    render_bad=$((render_bad + 1))
  fi

  # Сл╕д проникнення ворожого кодування у В╤ДОБРАЖЕНН╤, а не в назв╕:
  # "п" або "я" перед рамкою чи перед латинським доповненням - це укра╖нський
  # текст, прочитаний чужою таблицею. У справжн╕х д╕аграмах рамка сто╖ть сама,
  # без "п"/"я" перед нею, тож хибних спрацювань нема╓.
  if LC_ALL=C grep -qE "$mojibake" "$tmp.blob"; then
    echo "RENDER_MOJIBAKE $f"
    render_bad=$((render_bad + 1))
  fi

  if LC_ALL=C grep -q "$(printf '\357\277\275')" "$tmp.blob"; then
    echo "RENDER_REPLACEMENT $f"
    render_bad=$((render_bad + 1))
  fi

done
echo "RENDER files=$render_files violations=$render_bad"

# Рос╕йськ╕ л╕тери у джерелах KOI8-U - заборонено: укра╖нський текст ╖х не
# вжива╓, а поява ы/э/ъ/ё означа╓ або чужий текст, або сл╕д чужо╖ таблиц╕.
# Виняток один ╕ названий явно: у ui/src/vyshnia_m0.lpr рядок 'aЪb' - це
# л╕терал самотесту редактора, в╕н перев╕ря╓ саме цей байт.
ru_letters=$(printf '\331\334\337\243\371\374\377\263')
for f in $(git ls-files '*.pas' '*.lpr' '*.inc' Makefile); do
  [ -f "$f" ] || continue
  [ "$f" = "ui/src/vyshnia_m0.lpr" ] && continue
  # тильки в UTF-8 (свидомии винятки) не вививаямо: там Все свидома налевнжисть винятками.
  iconv -f UTF-8 -t UTF-8 "$f" >/dev/null 2>&1 && continue
  LC_ALL=C grep -q "[$ru_letters]" "$f" 2>/dev/null || continue
  echo "RUSSIAN_LETTERS $f"
  bad=$((bad + 1))
done

echo "FOREIGN_ENCODING files=$checked violations=$bad"
if [ "$bad" -gt 0 ] || [ "$render_bad" -gt 0 ]; then
  echo "ПОМИЛКА: кодування - $bad порушень, в╕дображення - $render_bad порушень." >&2
  exit 1
fi
echo "OK: кодування ╕ в╕дображення зб╕гаються"
