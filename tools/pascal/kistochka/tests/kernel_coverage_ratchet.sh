#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Ратчет покриття корпусу ядра Кісточкою.
#
# Навіщо: 24.12 злиття двох PR на ту саму стіну лишило в
# tools/pascal/wsm_komora_read.pas дві однакові декларації TKmIndexFrame.
# Кісточка відмовила ceDuplicateName, і wsm.kernel_komora та
# wsm.kernel_virtio втратили codegen PASS. Показник codegen у звіті тоді
# упав з 27/46 до 26/46, але звіт - вимір, не перевірка: жоден крок CI не
# почервонів. Цей ратчет робить із виміру перевірку.
#
# Правило просте: модуль, який одного разу дав codegen PASS, більше його не
# втрачає; числа parse і codegen у шапці бази можуть лише зростати. Новий
# PASS не є помилкою - скрипт підказує рядок, який варто додати в базу.
#
# Використання: kernel_coverage_ratchet.sh БАЗА ЗВІТ
#   БАЗА - tools/pascal/kistochka/tests/kernel-coverage-baseline.txt
#   ЗВІТ - вивід kistochka-kernel-report на корпусі ядра
set -eu

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

[ $# -eq 2 ] || fail "вжиток: $0 БАЗА ЗВІТ"
baseline=$1
report=$2

[ -f "$baseline" ] || fail "немає бази: $baseline"
[ -f "$report" ] || fail "немає звіту: $report"
[ -s "$report" ] || fail "звіт порожній: $report"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# --- база -------------------------------------------------------------
# Рядки: "parse N/M", "codegen N/M", "codegen PASS <модуль>"; решта - коментарі.
# Розбір - самим sh (set -- + case): межа інтеграції забороняє додавати
# виконання сторонніх текстових мов у скриптах-рушіях.
: >"$work/base_parse"
: >"$work/base_codegen"
: >"$work/base_pass"
bad=0
set -f
while IFS= read -r line || [ -n "$line" ]; do
  trimmed=$(printf '%s' "$line" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
  case $trimmed in
    ''|'#'*) continue ;;
  esac
  set -- $trimmed
  case "${1:-}" in
    parse)
      if printf '%s' "${2:-}" | grep -Eq '^[0-9]+/[0-9]+$'; then
        printf '%s\n' "$2" >"$work/base_parse"
      else
        bad=1
      fi
      ;;
    codegen)
      if printf '%s' "${2:-}" | grep -Eq '^[0-9]+/[0-9]+$'; then
        printf '%s\n' "$2" >"$work/base_codegen"
      elif [ "${2:-}" = PASS ] && [ -n "${3:-}" ]; then
        printf '%s\n' "$3" >>"$work/base_pass"
      else
        bad=1
      fi
      ;;
    *)
      bad=1
      ;;
  esac
  if [ "$bad" -ne 0 ]; then
    printf 'НЕРОЗБІРЯНИЙ РЯДОК БАЗИ: %s\n' "$line" >&2
    break
  fi
done <"$baseline"
set +f
if [ "$bad" -ne 0 ]; then
  fail "база не розібрана: $baseline"
fi

# --- звіт -------------------------------------------------------------
# Рядок модуля: "  codegen PASS    ім'я" або "  codegen NOT_YET ім'я причина".
: >"$work/rep_pass"
: >"$work/rep_other"
: >"$work/rep_parse"
: >"$work/rep_codegen"
set -f
while IFS= read -r line || [ -n "$line" ]; do
  trimmed=$(printf '%s' "$line" | sed 's/^[[:space:]]*//')
  case $trimmed in
    'codegen PASS '*|'codegen PASS	'*)
      set -- $trimmed
      [ -n "${3:-}" ] && printf '%s\n' "$3" >>"$work/rep_pass"
      ;;
    'codegen NOT_YET '*|'codegen NOT_YET	'*|'codegen DEP_BLOCKED '*|'codegen DEP_BLOCKED	'*)
      printf '%s\n' "$trimmed" >>"$work/rep_other"
      ;;
    parse:*)
      set -- $trimmed
      if printf '%s' "${2:-}" | grep -Eq '^[0-9]+/[0-9]+$'; then
        printf '%s\n' "$2" >"$work/rep_parse"
      fi
      ;;
    codegen:*)
      set -- $trimmed
      if printf '%s' "${2:-}" | grep -Eq '^[0-9]+/[0-9]+$'; then
        printf '%s\n' "$2" >"$work/rep_codegen"
      fi
      ;;
  esac
done <"$report"
set +f

[ -s "$work/base_parse" ] || fail "у базі немає рядка parse N/M"
[ -s "$work/base_codegen" ] || fail "у базі немає рядка codegen N/M"
[ -s "$work/rep_parse" ] || fail "у звіті немає рядка parse: N/M"
[ -s "$work/rep_codegen" ] || fail "у звіті немає рядка codegen: N/M"

# Порожній список модулів - це порожній файл, а не відсутній.
for f in rep_pass rep_other base_pass; do
  [ -f "$work/$f" ] || : >"$work/$f"
done

failed=0

# 1. Кожен модуль із бази мусить і далі давати codegen PASS.
while IFS= read -r module; do
  [ -n "$module" ] || continue
  if grep -Fxq "$module" "$work/rep_pass"; then
    continue
  fi
  echo "FAIL: $module втратив codegen PASS" >&2
  reason=$(grep -E "^codegen (NOT_YET|DEP_BLOCKED)[[:space:]]+$(printf '%s' "$module" | sed 's/[.[\*^$]/\\&/g')[[:space:]]" "$work/rep_other" | head -1 || true)
  if [ -n "$reason" ]; then
    echo "      $reason" >&2
  else
    echo "      модуля немає у звіті взагалі" >&2
  fi
  failed=1
done <"$work/base_pass"

# 2. Числа в шапці не можуть падати.
for kind in parse codegen; do
  base=${work}/base_${kind}
  now=${work}/rep_${kind}
  base_n=$(cut -d/ -f1 "$base")
  now_n=$(cut -d/ -f1 "$now")
  if [ "$now_n" -lt "$base_n" ]; then
    echo "FAIL: $kind упав: було $(cat "$base"), стало $(cat "$now")" >&2
    failed=1
  fi
done

# 3. Новий PASS - не помилка, а підказка додати рядок у базу.
while IFS= read -r module; do
  [ -n "$module" ] || continue
  if ! grep -Fxq "$module" "$work/base_pass"; then
    echo "нове: codegen PASS $module (додай у базу)"
  fi
done <"$work/rep_pass"

if [ "$failed" -ne 0 ]; then
  exit 1
fi

echo "РАТЧЕТ КОРПУСУ ЯДРА: OK (parse $(cat "$work/rep_parse"), codegen $(cat "$work/rep_codegen"))"
