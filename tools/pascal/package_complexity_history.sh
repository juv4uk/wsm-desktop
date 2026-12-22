#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Складність наших програм, як її міряв би Вірт: рядки коду без коментарів і
# розмір готового пакета. Одна таблиця; графік лише там, де є що показати.
# Git, POSIX shell, стандартні текстові утиліти й наш лічильник на FPC.

set -eu
export LC_ALL=C

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
cd "$ROOT"

REGISTRY=docs/complexity/packages.tsv
PAGE=docs/complexity/packages.md
CSV=docs/complexity/package-lines.csv
# Стільки останніх днів із комітами бачить графік.
DAYS=30

validate_registry() {
  while IFS=' ' read -r full_id narinfo; do
    [ -n "$full_id" ] || continue
    found=
    while IFS='|' read -r package_id name color paths; do
      case "$package_id" in ''|'#'*) continue ;; esac
      case "$full_id" in "$package_id"-[0-9]*) found=yes ;; esac
    done < "$REGISTRY"
    if [ "$found" != yes ]; then
      printf '%s\n' "Немає кольору й графіка для пакета $full_id: додайте його до $REGISTRY." >&2
      return 1
    fi
  done < bazar/index.txt
}

validate_registry

TMP_DIR=$(mktemp -d /tmp/wsm-package-complexity.XXXXXX)
trap 'rm -rf "$TMP_DIR"' 0 HUP INT TERM

${FPC:-fpc} -Mobjfpc -O2 -FU"$TMP_DIR" -FE"$TMP_DIR" -o"wsm_code_lines" \
  tools/pascal/wsm_code_lines.pas >"$TMP_DIR/fpc.log" 2>&1 || { cat "$TMP_DIR/fpc.log" >&2; exit 1; }

# Файли Pascal за переліком шляхів (тека, файл або шаблон), без самотестів.
pascal_files() { # КОРІНЬ ШЛЯХ...
  base=$1
  shift
  for pattern in "$@"; do
    for path in "$base"/$pattern; do
      [ -e "$path" ] || continue
      find "$path" -type f \( -name '*.pas' -o -name '*.lpr' -o -name '*.inc' \) ! -name '*_selftest.*'
    done
  done
}

# Останній коміт кожного дня за Києвом, від давнього до свіжого.
TZ=Europe/Kyiv git log --date=format-local:'%Y-%m-%d' --format='%cd %H' HEAD |
  sort -s -r -u -k1,1 | head -n "$DAYS" | sort -k1,1 > "$TMP_DIR/days"

: > "$TMP_DIR/history"
while read -r day commit; do
  snapshot=$TMP_DIR/snapshot
  rm -rf "$snapshot"
  mkdir "$snapshot"
  git ls-tree --name-only "$commit" -- tools ui kernel > "$TMP_DIR/tops"
  git archive "$commit" $(cat "$TMP_DIR/tops") | tar -x -C "$snapshot"
  while IFS='|' read -r package_id name color paths; do
    case "$package_id" in ''|'#'*) continue ;; esac
    [ "$paths" != - ] || continue
    set -f
    files=$(set -- $paths; set +f; pascal_files "$snapshot" "$@")
    set +f
    [ -n "$files" ] || continue
    lines=$("$TMP_DIR/wsm_code_lines" $files)
    modules=$(printf '%s\n' "$files" | grep -c '\.pas$' || :)
    printf '%s,%s,%s,%s\n' "$day" "$package_id" "$lines" "$modules" >> "$TMP_DIR/history"
  done < "$REGISTRY"
done < "$TMP_DIR/days"
last_day=$(tail -n 1 "$TMP_DIR/days" | cut -d' ' -f1)

{
  printf '%s\n' '# SPDX-License-Identifier: LicenseRef-VOLNOSTI' 'day_kyiv,package,code_lines,modules'
  cat "$TMP_DIR/history"
} > "$CSV"

# Розмір опублікованого пакета бере з кешу: це те, що людина справді ставить.
package_size() {
  while IFS=' ' read -r full_id narinfo; do
    case "$full_id" in
      "$1"-[0-9]*)
        bytes=$(sed -n 's/^NarSize: //p' "bazar/$narinfo" 2>/dev/null || :)
        [ -z "$bytes" ] || printf '%s' "$(((bytes + 1023) / 1024))"
        return 0
        ;;
    esac
  done < bazar/index.txt
}

: > "$TMP_DIR/rows"
: > "$TMP_DIR/charts"
while IFS='|' read -r package_id name color paths; do
  case "$package_id" in ''|'#'*) continue ;; esac
  now=$(grep "^$last_day,$package_id," "$TMP_DIR/history" || :)
  lines=$(printf '%s' "$now" | cut -d, -f3)
  modules=$(printf '%s' "$now" | cut -d, -f4)
  size=$(package_size "$package_id")
  printf '%s|| %s | %s | %s | %s |\n' "${lines:-0}" "$name" "${lines:-—}" "${modules:-—}" "${size:-—}" >> "$TMP_DIR/rows"

  grep ",$package_id," "$TMP_DIR/history" > "$TMP_DIR/one" || continue
  [ "$(cut -d, -f3 "$TMP_DIR/one" | sort -u | wc -l)" -ge 3 ] || continue
  x_labels=$(cut -d, -f1 "$TMP_DIR/one" | sed -E 's/^[0-9]+-([0-9]+)-([0-9]+)$/"\2.\1"/' | paste -s -d, -)
  values=$(cut -d, -f3 "$TMP_DIR/one" | paste -s -d, -)
  maximum=$(cut -d, -f3 "$TMP_DIR/one" | sort -n | tail -n 1)
  cat >> "$TMP_DIR/charts" <<EOF_CHART

### $name

\`\`\`mermaid
---
config:
  theme: base
  themeVariables:
    xyChart:
      plotColorPalette: "$color"
---
xychart-beta
    title "$name, рядків коду"
    x-axis [$x_labels]
    y-axis "рядки" 0 --> $((maximum + maximum / 10 + 1))
    line [$values]
\`\`\`
EOF_CHART
done < "$REGISTRY"

{
  printf '%s\n' '<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->' '# Складність наших програм' ''
  printf '%s\n' "Стан на $last_day (за Києвом). Менша програма за тих самих можливостей краща." ''
  printf '%s\n' '| Програма | Рядків коду | Модулів | Пакет у Bazar, КіБ |' '| --- | ---: | ---: | ---: |'
  sort -t '|' -k1,1nr -k3 "$TMP_DIR/rows" | cut -d '|' -f2-
  printf '\n%s\n' '- **Рядки коду**: Pascal без порожніх рядків, коментарів і самотестів. Пояснення не додає складності.'
  printf '%s\n' '- **Пакет у Bazar**: розмір розпакованого пакета з `bazar/`; «—» означає, що він ще не опублікований. Пакети джерел і бінарні пакети прямо не порівнюються.'
  printf '%s\n' '- **Модулі** лише довідка: поділ модуля не ускладнює програму.'
  printf '%s\n' '- Спільний модуль рахується в кожній програмі, яка його несе, тому суми стовпців не мають сенсу.'
  printf '%s\n' '- Граматика Кісточки: [окремий графік](../../README.md#складність-кісточки).'
  if [ -s "$TMP_DIR/charts" ]; then
    printf '\n%s\n' '## Як росли'
    printf '\n%s\n' 'Лише програми, у яких за показаний час було щонайменше три різні значення.'
    cat "$TMP_DIR/charts"
  fi
} > "$TMP_DIR/packages.md"

mv "$TMP_DIR/packages.md" "$PAGE"
printf '%s\n' "Оновлено $PAGE і $CSV."
