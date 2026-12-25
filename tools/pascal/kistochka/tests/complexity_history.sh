#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Rebuild parser grammar history and its Mermaid chart from Git history.
# Uses Git, the shell and POSIX text tools; no Python, AWK or third-party packages.

set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../../../.." && pwd)
cd "$ROOT"

PARSER=tools/pascal/kistochka/kistochka_parser.pas
EXPRESSION=tools/pascal/kistochka/kistochka_expression_parser.pas
CSV=docs/complexity/history.csv
CHART=docs/complexity/chart.md
TAB=$(printf '\t')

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

PARSER_HISTORY=$(git log --date-order --reverse --format='%ct%x09%cI%x09%H' -- "$PARSER" "$EXPRESSION")
if [ -z "$PARSER_HISTORY" ]; then
  printf '%s\n' 'No parser history found.' >&2
  exit 1
fi

# Include the current checkout even when its latest commit did not touch a parser.
HEAD_SHA=$(git rev-parse HEAD)
if ! printf '%s\n' "$PARSER_HISTORY" | grep -F "$HEAD_SHA" >/dev/null 2>&1; then
  HEAD_RECORD=$(git show -s --format='%ct%x09%cI%x09%H' "$HEAD_SHA")
  PARSER_HISTORY=$(printf '%s\n%s' "$PARSER_HISTORY" "$HEAD_RECORD")
fi

# Sort by the committer's Unix timestamp, not by the ISO string: ISO strings
# with different UTC offsets do not sort chronologically as plain text.
HISTORY=$(printf '%s\n' "$PARSER_HISTORY" |
  LC_ALL=C sort -s -t "$TAB" -k1,1n)

mkdir -p docs/complexity
TMP_ROWS=$(mktemp docs/complexity/.history-rows.XXXXXX)
TMP_CSV=$(mktemp docs/complexity/.history.csv.XXXXXX)
TMP_CHART=$(mktemp docs/complexity/.chart.md.XXXXXX)
trap 'rm -f "$TMP_ROWS" "$TMP_CSV" "$TMP_CHART"' EXIT HUP INT TERM

previous_count=
while IFS="$TAB" read -r epoch commit_time commit; do
  [ -n "$commit" ] || continue
  count=$(parse_production_count "$commit")
  if [ "$count" != "$previous_count" ]; then
    printf '%s\t%s\t%s\t%s\n' "$epoch" "$commit_time" "$commit" "$count" >> "$TMP_ROWS"
  fi
  previous_count=$count
done <<EOF_HISTORY
$HISTORY
EOF_HISTORY

# Keep an explicit HEAD checkpoint even if the parser metric did not change.
if ! grep -F "$HEAD_SHA" "$TMP_ROWS" >/dev/null 2>&1; then
  HEAD_RECORD=$(git show -s --format='%ct%x09%cI%x09%H' "$HEAD_SHA")
  IFS="$TAB" read -r HEAD_EPOCH HEAD_TIME HEAD_HASH <<EOF_HEAD
$HEAD_RECORD
EOF_HEAD
  HEAD_COUNT=$(parse_production_count "$HEAD_SHA")
  printf '%s\t%s\t%s\t%s\n' "$HEAD_EPOCH" "$HEAD_TIME" "$HEAD_HASH" "$HEAD_COUNT" >> "$TMP_ROWS"
fi

ORDERED_ROWS=$(LC_ALL=C sort -s -t "$TAB" -k1,1n "$TMP_ROWS")
{
  printf '%s\n' '# SPDX-License-Identifier: LicenseRef-VOLNOSTI'
  printf '%s\n' 'commit_time,commit,grammar_productions'
  while IFS="$TAB" read -r epoch commit_time commit count; do
    [ -n "$commit" ] || continue
    printf '%s,%s,%s\n' "$commit_time" "$commit" "$count"
  done <<EOF_ROWS
$ORDERED_ROWS
EOF_ROWS
} > "$TMP_CSV"

x_labels=
series_values=
maximum=0
while IFS=, read -r timestamp commit value; do
  case "$timestamp" in
    ''|'#'*|commit_time) continue ;;
  esac
  label=$(printf '%s' "$timestamp" |
    sed -E 's/^[0-9]{4}-([0-9]{2})-([0-9]{2})T([0-9]{2}:[0-9]{2}:[0-9]{2})(Z|[+-][0-9]{2}:[0-9]{2})$/\2.\1 \3/')
  offset=$(printf '%s' "$timestamp" | sed -E 's/^.*(Z|[+-][0-9]{2}:[0-9]{2})$/\1/')
  case "$offset" in
    Z|+00:00|-00:00) ;;
    *) label=$label$offset ;;
  esac
  x_labels="${x_labels}\"${label}\", "
  series_values="${series_values}${value}, "
  if [ "$value" -gt "$maximum" ]; then
    maximum=$value
  fi
done < "$TMP_CSV"
x_labels=$(printf '%s' "$x_labels" | sed 's/, $//')
series_values=$(printf '%s' "$series_values" | sed 's/, $//')
y_max=$((maximum + 5))
if [ "$y_max" -lt 10 ]; then y_max=10; fi

cat > "$TMP_CHART" <<EOF_CHART
<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->
# Графік синтаксичної складності Кісточки

Вісь X — дата й час коміту з точністю до секунди; для ненульового UTC-зсуву його показано в мітці. Порядок точок хронологічний за абсолютним часом. Вісь Y — кількість граматичних продукцій парсера.

\`\`\`mermaid
xychart-beta
    title "Граматичні продукції Кісточки"
    x-axis [$x_labels]
    y-axis "Продукції" 0 --> $y_max
    line [$series_values]
\`\`\`

Точні ISO 8601 мітки часу, UTC-зсуви, SHA та значення — у [history.csv](history.csv). Методика й застереження — у [README.md](README.md).
EOF_CHART

mv "$TMP_CSV" "$CSV"
mv "$TMP_CHART" "$CHART"
printf 'Оновлено %s і %s\n' "$CSV" "$CHART"
