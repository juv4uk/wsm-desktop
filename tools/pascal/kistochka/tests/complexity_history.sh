#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Rebuild parser grammar history and its Mermaid chart from Git history.
# Uses Git and POSIX tools only; no Python or third-party packages.

set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../../../.." && pwd)
cd "$ROOT"

PARSER=tools/pascal/kistochka/kistochka_parser.pas
EXPRESSION=tools/pascal/kistochka/kistochka_expression_parser.pas
CSV=docs/complexity/history.csv
CHART=docs/complexity/chart.md

parse_production_count() {
  {
    git show "$1:$PARSER" 2>/dev/null || :
    git show "$1:$EXPRESSION" 2>/dev/null || :
  } |
    sed -nE 's/^[[:space:]]*(procedure|function)[[:space:]]+(Parse[A-Za-z0-9_]+).*/\2/p' |
    LC_ALL=C sort -u |
    grep -Ev '^(ParseSource|ParseSourceInternal|ParseSourceWithAst|ParseExpressionAst|ParseExpressionAstInternal|ParseExpressionAstInto|ParseSelectorsFrom|ParseFactorBody|ParseStatementBody|ParseTermRest|ParseUnitInterfaceInto)$' |
    wc -l |
    tr -d '[:space:]'
}

# Stable timestamp sort creates a chronological X axis while preserving
# Git's parent/child ordering for commits with identical timestamps.
HISTORY=$(git log --date-order --reverse --format='%cI%x09%H' -- "$PARSER" "$EXPRESSION" |
  LC_ALL=C sort -s -t "$(printf '\t')" -k1,1)
if [ -z "$HISTORY" ]; then
  printf '%s\n' 'No parser history found.' >&2
  exit 1
fi

mkdir -p docs/complexity
TMP_CSV=$(mktemp)
TMP_CHART=$(mktemp)
trap 'rm -f "$TMP_CSV" "$TMP_CHART"' EXIT HUP INT TERM

printf '%s\n' '# SPDX-License-Identifier: LicenseRef-VOLNOSTI' > "$TMP_CSV"
printf '%s\n' 'commit_time,commit,grammar_productions' >> "$TMP_CSV"

previous_count=
last_sha=
while IFS="$(printf '\t')" read -r commit_time commit; do
  [ -n "$commit" ] || continue
  count=$(parse_production_count "$commit")
  if [ "$count" != "$previous_count" ]; then
    printf '%s,%s,%s\n' "$commit_time" "$commit" "$count" >> "$TMP_CSV"
  fi
  previous_count=$count
  last_sha=$commit
done <<EOF_HISTORY
$HISTORY
EOF_HISTORY

# Record the checked-out HEAD as the current state even when the latest
# parser change predates it. This makes the chart's last timestamp explicit.
HEAD_SHA=$(git rev-parse HEAD)
if [ "$HEAD_SHA" != "$last_sha" ]; then
  HEAD_TIME=$(git show -s --format='%cI' "$HEAD_SHA")
  HEAD_COUNT=$(parse_production_count "$HEAD_SHA")
  printf '%s,%s,%s\n' "$HEAD_TIME" "$HEAD_SHA" "$HEAD_COUNT" >> "$TMP_CSV"
fi

# Build the chart from CSV so the visual and machine-readable data agree.
x_labels=
series_values=
maximum=0
while IFS=, read -r timestamp commit value; do
  case "$timestamp" in
    ''|'#'*|commit_time) continue ;;
  esac
  label=$(printf '%s' "$timestamp" | cut -c1-16 | tr 'T' ' ')
  x_labels=${x_labels}\"${label}\",
  series_values=${series_values}${value},
  if [ "$value" -gt "$maximum" ]; then
    maximum=$value
  fi
done < "$TMP_CSV"
x_labels=${x_labels%,}
series_values=${series_values%,}
y_max=$((maximum + 5))
if [ "$y_max" -lt 10 ]; then y_max=10; fi

cat > "$TMP_CHART" <<EOF_CHART
<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->
# Графік синтаксичної складності Кісточки

Вісь X — дата й час коміту (UTC, хвилини на графіку; секунди в CSV). Вісь Y — кількість граматичних продукцій парсера.

\`\`\`mermaid
xychart-beta
    title "Граматичні продукції Кісточки"
    x-axis [$x_labels]
    y-axis "Продукції" 0 --> $y_max
    line [$series_values]
\`\`\`

Точні мітки часу, SHA та значення — у [history.csv](history.csv). Методика й застереження — у [README.md](README.md).
EOF_CHART

mv "$TMP_CSV" "$CSV"
mv "$TMP_CHART" "$CHART"
printf 'Оновлено %s і %s\n' "$CSV" "$CHART"
