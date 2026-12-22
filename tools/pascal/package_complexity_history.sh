#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Rebuild independent package-structure histories and per-package charts.
# Uses Git, POSIX shell and standard text tools only; no Python or AWK.

set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
cd "$ROOT"

REGISTRY=docs/complexity/packages.tsv
CSV_DIR=docs/complexity/package-history
CHART_DIR=docs/complexity/packages
HEAD_SHA=$(git rev-parse HEAD)
# Charts start at the documented baseline; earlier commits predate the metric.
BASELINE=6361890f621ee612251a3e55bedd3219bebe4a55
TAB=$(printf '\t')

# Git builds differ: some print the strict-ISO suffix as +00:00, newer ones as Z.
normalise_stamp() {
  printf '%s' "$1" | sed 's/Z$/+00:00/'
}

validate_registry() {
  while IFS=' ' read -r full_id narinfo; do
    [ -n "$full_id" ] || continue
    found=
    while IFS='|' read -r package_id name color metric unit source method; do
      case "$package_id" in
        ''|'#'*) continue ;;
      esac
      case "$full_id" in
        "$package_id"-[0-9]*) found=yes ;;
      esac
    done < "$REGISTRY"
    if [ "$found" != yes ]; then
      printf '%s\n' "Немає кольору й графіка для пакета $full_id: додайте його до $REGISTRY." >&2
      return 1
    fi
  done < bazar/index.txt
}

validate_registry

mkdir -p "$CSV_DIR" "$CHART_DIR"
TMP_DIR=$(mktemp -d /tmp/wsm-package-complexity.XXXXXX)
trap 'rm -rf "$TMP_DIR"' 0 HUP INT TERM

metric_value() {
  commit=$1
  package_id=$2
  metric=$3
  source=$4

  case "$metric" in
    pascal-files)
      case "$package_id" in
        bazar)
          files=$(git ls-tree -r --name-only "$commit" -- tools/pascal |
            grep -E '^tools/pascal/bazar[^/]*\.pas$' |
            grep -Ev '_selftest\.pas$' || :)
          ;;
        kernel)
          files=$(git ls-tree -r --name-only "$commit" -- kernel |
            grep -E '^kernel/.*\.pas$' |
            grep -Ev '_selftest\.pas$' || :)
          ;;
        vyshnia)
          files=$(git ls-tree -r --name-only "$commit" -- ui/src |
            grep -E '^ui/src/.*\.pas$' |
            grep -Ev '_selftest\.pas$' || :)
          ;;
        *)
          printf '%s\n' "Невідомий набір Pascal-файлів: $package_id" >&2
          return 1
          ;;
      esac
      if [ -z "$files" ]; then
        printf '0'
      else
        printf '%s\n' "$files" | wc -l | tr -d '[:space:]'
      fi
      ;;
    pascal-lines)
      # $source навмисно без лапок: це перелік файлів і тек через пробіл.
      git ls-tree -r --name-only "$commit" -- $source |
        grep -E '\.(pas|lpr|inc)$' | grep -Ev '_selftest\.(pas|lpr)$' |
        while IFS= read -r file; do git show "$commit:$file"; done |
        sed -E '/^[[:space:]]*$/d' | wc -l | tr -d '[:space:]'
      ;;
    config-entries)
      git show "$commit:$source" 2>/dev/null |
        sed -nE '/^[A-Za-z][A-Za-z0-9_.-]*=/p' |
        wc -l | tr -d '[:space:]'
      ;;
    *)
      printf '%s\n' "Невідома метрика: $metric" >&2
      return 1
      ;;
  esac
}

while IFS='|' read -r package_id name color metric unit source method; do
  case "$package_id" in
    ''|'#'*) continue ;;
  esac

  page="$CHART_DIR/$package_id.md"
  csv="$CSV_DIR/$package_id.csv"

  if [ "$metric" = external ]; then
    cat > "$page" <<EOF_EXTERNAL
<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->
# $name

**Колір пакета:** \`$color\`

**Статус:** не вимірюється.

$method Версія, розмір архіву або SHA-256 не вимірюють складність компілятора, тому числову лінію не вигадуємо.

\`\`\`mermaid
flowchart LR
  A["Немає власного дерева вихідного коду для вимірювання"]
  style A fill:#FFF7ED,stroke:$color,color:#7C2D12
\`\`\`
EOF_EXTERNAL
    continue
  fi

  rows="$TMP_DIR/$package_id.rows"
  : > "$rows"
  previous_value=
  history_range=
  if git cat-file -e "$BASELINE^{commit}" 2>/dev/null &&
     git merge-base --is-ancestor "$BASELINE" "$HEAD_SHA" 2>/dev/null; then
    history_range="$BASELINE..HEAD"
    baseline_record=$(git show -s --format='%ct%x09%cI%x09%H' "$BASELINE")
    IFS="$TAB" read -r base_epoch base_stamp base_hash <<EOF_BASELINE
$baseline_record
EOF_BASELINE
    base_stamp=$(normalise_stamp "$base_stamp")
    previous_value=$(metric_value "$BASELINE" "$package_id" "$metric" "$source")
    printf '%s\t%s\t%s\t%s\n' "$base_epoch" "$base_stamp" "$base_hash" "$previous_value" >> "$rows"
  fi
  history=$(git log --date-order --reverse --format='%ct%x09%cI%x09%H' $history_range -- $source)

  while IFS="$TAB" read -r epoch stamp commit; do
    [ -n "$commit" ] || continue
    stamp=$(normalise_stamp "$stamp")
    value=$(metric_value "$commit" "$package_id" "$metric" "$source")
    if [ "$value" != "$previous_value" ]; then
      printf '%s\t%s\t%s\t%s\n' "$epoch" "$stamp" "$commit" "$value" >> "$rows"
    fi
    previous_value=$value
  done <<EOF_HISTORY
$history
EOF_HISTORY

  ordered_rows=$(LC_ALL=C sort -s -t "$TAB" -k1,1n "$rows")
  {
    printf '%s\n' '# SPDX-License-Identifier: LicenseRef-VOLNOSTI'
    printf '%s\n' 'commit_time,commit,metric_value'
    while IFS="$TAB" read -r epoch stamp commit value; do
      [ -n "$commit" ] || continue
      printf '%s,%s,%s\n' "$stamp" "$commit" "$value"
    done <<EOF_ROWS
$ordered_rows
EOF_ROWS
  } > "$csv"

  x_labels=
  values=
  maximum=0
  while IFS=, read -r stamp commit value; do
    case "$stamp" in
      ''|'#'*|commit_time) continue ;;
    esac
    label=$(printf '%s' "$stamp" | sed -E \
      -e 's/^([0-9]{4})-([0-9]{2})-([0-9]{2})T([0-9]{2}:[0-9]{2}):[0-9]{2}Z$/\3.\2 \4 UTC/' \
      -e 's/^([0-9]{4})-([0-9]{2})-([0-9]{2})T([0-9]{2}:[0-9]{2}):[0-9]{2}([+-][0-9]{2}:[0-9]{2})$/\3.\2 \4 \5/')
    x_labels="$x_labels\"$label\", "
    values="$values$value, "
    if [ "$value" -gt "$maximum" ]; then
      maximum=$value
    fi
  done < "$csv"
  x_labels=$(printf '%s' "$x_labels" | sed 's/, $//')
  values=$(printf '%s' "$values" | sed 's/, $//')
  y_max=$((maximum + 5))
  [ "$y_max" -ge 5 ] || y_max=5

  cat > "$page" <<EOF_CHART
<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->
# $name

**Колір пакета:** \`$color\`

**Показник:** $unit.

**Методика:** $method

\`\`\`mermaid
---
config:
  theme: base
  themeVariables:
    xyChart:
      plotColorPalette: "$color"
---
xychart-beta
    title "$name"
    x-axis [$x_labels]
    y-axis "$unit" 0 --> $y_max
    line [$values]
\`\`\`

Точні дата, час, UTC-зсув, повний SHA коміту та значення — у [CSV](../package-history/$package_id.csv).
EOF_CHART
done < "$REGISTRY"

{
  printf '%s\n' '<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->'
  printf '%s\n' '# Графіки складності пакетів Bazar'
  printf '\n%s\n' 'Кожен пакет має постійний колір і окремий показник. Одиниці різні: значення не можна додавати, порівнювати між пакетами або трактувати як рейтинг.'
  printf '\n| Пакет | Колір | Показник | Останнє значення | Графік |\n'
  printf '| --- | --- | --- | ---: | --- |\n'
  while IFS='|' read -r package_id name color metric unit source method; do
    case "$package_id" in
      ''|'#'*) continue ;;
    esac
    if [ "$metric" = external ]; then
      current='не вимірюється'
    else
      current=$(metric_value "$HEAD_SHA" "$package_id" "$metric" "$source")
    fi
    printf '| %s | `%s` | %s | %s | [відкрити](packages/%s.md) |\n' \
      "$name" "$color" "$unit" "$current" "$package_id"
  done < "$REGISTRY"
  printf "\n## Як читати\n"
  printf '\n%s\n' 'Це перші структурні індикатори, а не повна міра когнітивної складності. Для коду рахується кількість власних Pascal-файлів у межах відповідного пакета; для декларативних пакетів — кількість активних рядків `key=value`; для окремих програм і фреймворків — рядки Pascal без порожніх. Самі одиниці не можна порівнювати між собою.'
  printf '\n%s\n' 'Кожен пакет із `bazar/index.txt` мусить мати рядок у реєстрі `packages.tsv`; генератор завершується помилкою, якщо для нового пакета ще не визначено колір і показник.'
  printf '\n%s\n' 'Поточні базові точки зафіксовано на коміті `6361890f621ee612251a3e55bedd3219bebe4a55` (22.12.2026). Генератор зберігає в історії лише зміни значення; коміти без зміни метрики не додають штучних точок. Він не переписує історичні дані вручну.'
  printf '\n%s\n' '**Важливо:** менше модулів чи декларацій не обов’язково означає меншу складність. Графік не є підставою видаляти можливості, код або пакети. Для FPC власний код не вимірюється: це зовнішній бінарний інструментарій.'
} > "$TMP_DIR/packages.md"

mv "$TMP_DIR/packages.md" docs/complexity/packages.md
printf '%s\n' 'Оновлено пакетні CSV та графіки в docs/complexity/.'
