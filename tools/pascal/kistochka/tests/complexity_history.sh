#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Rebuild the parser grammar-production history from commits reachable
# from the current HEAD. No Python, network access, or third-party packages.

set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../../../.." && pwd)
cd "$ROOT"

PARSER=tools/pascal/kistochka/kistochka_parser.pas
EXPRESSION=tools/pascal/kistochka/kistochka_expression_parser.pas
CSV=docs/complexity/history.csv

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

HISTORY=$(git log --date-order --reverse --format='%cI%x09%H' -- "$PARSER" "$EXPRESSION")
if [ -z "$HISTORY" ]; then
  printf '%s\n' 'No parser history found.' >&2
  exit 1
fi

mkdir -p docs/complexity
TMP=$(mktemp)
trap 'rm -f "$TMP"' EXIT HUP INT TERM

printf '%s\n' '# SPDX-License-Identifier: LicenseRef-VOLNOSTI' > "$TMP"
printf '%s\n' 'commit_time,commit,grammar_productions' >> "$TMP"

previous_count=
last_sha=
while IFS="$(printf '\t')" read -r commit_time commit; do
  [ -n "$commit" ] || continue
  count=$(parse_production_count "$commit")
  if [ "$count" != "$previous_count" ]; then
    printf '%s,%s,%s\n' "$commit_time" "$commit" "$count" >> "$TMP"
  fi
  previous_count=$count
  last_sha=$commit
done <<EOF
$HISTORY
EOF

HEAD_SHA=$(git rev-parse HEAD)
if [ "$HEAD_SHA" != "$last_sha" ]; then
  HEAD_TIME=$(git show -s --format='%cI' "$HEAD_SHA")
  HEAD_COUNT=$(parse_production_count "$HEAD_SHA")
  printf '%s,%s,%s\n' "$HEAD_TIME" "$HEAD_SHA" "$HEAD_COUNT" >> "$TMP"
fi

mv "$TMP" "$CSV"
printf 'Оновлено %s\n' "$CSV"
