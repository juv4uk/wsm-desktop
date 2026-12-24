#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Regression test for timestamp ordering, second-level labels and HEAD snapshots.
set -eu
LC_ALL=C
export LC_ALL

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
REPO=$TMP/repo
PARSER=tools/pascal/kistochka/kistochka_parser.pas
EXPRESSION=tools/pascal/kistochka/kistochka_expression_parser.pas
GENERATOR=tools/pascal/kistochka/tests/complexity_history.sh

mkdir -p "$REPO/tools/pascal/kistochka/tests" "$REPO/docs/complexity"
cp "$ROOT/$GENERATOR" "$REPO/$GENERATOR"
git -C "$REPO" init -q
git -C "$REPO" config user.name "WSM complexity test"
git -C "$REPO" config user.email "complexity-test@example.invalid"

write_parser() {
  {
    printf '%s\n' 'unit kistochka_parser;'
    printf '%s\n' 'interface'
    printf '%s\n' "$1"
    printf '%s\n' 'implementation' 'end.'
  } > "$REPO/$PARSER"
}

write_expression() {
  {
    printf '%s\n' 'unit kistochka_expression_parser;'
    printf '%s\n' 'interface'
    printf '%s\n' "$1"
    printf '%s\n' 'implementation' 'end.'
  } > "$REPO/$EXPRESSION"
}

commit_at() {
  timestamp=$1
  message=$2
  git -C "$REPO" add -- .
  GIT_AUTHOR_DATE="$timestamp" GIT_COMMITTER_DATE="$timestamp" \
    git -C "$REPO" commit -q -m "$message"
}

# Same ParseAlpha name in two parser units is one grammar production.
write_parser 'procedure ParseAlpha;'
write_expression 'procedure ParseAlpha;'
commit_at '2026-12-16T17:40:46+02:00' 'initial parser'
sha1=$(git -C "$REPO" rev-parse HEAD)

# Two commits in the same minute must keep distinct second-level labels.
write_parser 'procedure ParseAlpha;
procedure ParseBeta;'
commit_at '2026-12-16T18:41:04+02:00' 'add beta'
sha2=$(git -C "$REPO" rev-parse HEAD)

write_parser 'procedure ParseAlpha;
procedure ParseBeta;
procedure ParseGamma;'
commit_at '2026-12-16T18:41:13+02:00' 'add gamma'
sha3=$(git -C "$REPO" rev-parse HEAD)

# The following UTC timestamp sorts before 18:41+02:00 as text, but is later
# as an absolute instant. The generator must sort using the Unix timestamp.
write_parser 'procedure ParseAlpha;
procedure ParseBeta;
procedure ParseGamma;
procedure ParseDelta;'
commit_at '2026-12-16T17:42:09Z' 'add delta'
sha4=$(git -C "$REPO" rev-parse HEAD)

# A non-parser HEAD must still appear as an explicit unchanged checkpoint.
printf '%s\n' 'documentation-only head' > "$REPO/README.md"
commit_at '2026-12-16T17:43:10Z' 'documentation checkpoint'
head_sha=$(git -C "$REPO" rev-parse HEAD)

sh "$REPO/$GENERATOR"

ts1=$(git -C "$REPO" show -s --format=%cI "$sha1")
ts2=$(git -C "$REPO" show -s --format=%cI "$sha2")
ts3=$(git -C "$REPO" show -s --format=%cI "$sha3")
ts4=$(git -C "$REPO" show -s --format=%cI "$sha4")
ts_head=$(git -C "$REPO" show -s --format=%cI "$head_sha")
{
  printf '%s\n' '# SPDX-License-Identifier: LicenseRef-VOLNOSTI'
  printf '%s\n' 'commit_time,commit,grammar_productions'
  printf '%s,%s,1\n' "$ts1" "$sha1"
  printf '%s,%s,2\n' "$ts2" "$sha2"
  printf '%s,%s,3\n' "$ts3" "$sha3"
  printf '%s,%s,4\n' "$ts4" "$sha4"
  printf '%s,%s,4\n' "$ts_head" "$head_sha"
} > "$TMP/expected.csv"

if ! cmp -s "$TMP/expected.csv" "$REPO/docs/complexity/history.csv"; then
  echo "COMPLEXITY_HISTORY_TEST_FAIL: rows are not chronologically sorted or HEAD checkpoint is missing" >&2
  diff -u "$TMP/expected.csv" "$REPO/docs/complexity/history.csv" >&2 || :
  exit 1
fi

axis='    x-axis ["16.12 17:40:46+02:00", "16.12 18:41:04+02:00", "16.12 18:41:13+02:00", "16.12 17:42:09", "16.12 17:43:10"]'
grep -F "$axis" "$REPO/docs/complexity/chart.md" >/dev/null || {
  echo "COMPLEXITY_HISTORY_TEST_FAIL: chart labels lost seconds, timezone offsets or chronological order" >&2
  printf 'expected: %s\\n' "$axis" >&2
  printf 'actual:   ' >&2
  grep -F '    x-axis ' "$REPO/docs/complexity/chart.md" >&2 || :
  exit 1
}
grep -F '    line [1, 2, 3, 4, 4]' "$REPO/docs/complexity/chart.md" >/dev/null || {
  echo "COMPLEXITY_HISTORY_TEST_FAIL: chart series differs from CSV" >&2
  exit 1
}

cp "$REPO/docs/complexity/history.csv" "$TMP/first.csv"
cp "$REPO/docs/complexity/chart.md" "$TMP/first.chart.md"
sh "$REPO/$GENERATOR" >/dev/null
cmp -s "$TMP/first.csv" "$REPO/docs/complexity/history.csv" || {
  echo "COMPLEXITY_HISTORY_TEST_FAIL: CSV generation is not deterministic" >&2
  exit 1
}
cmp -s "$TMP/first.chart.md" "$REPO/docs/complexity/chart.md" || {
  echo "COMPLEXITY_HISTORY_TEST_FAIL: chart generation is not deterministic" >&2
  exit 1
}

echo "COMPLEXITY_HISTORY_TEST_PASS: absolute-time order, timezone-aware second labels, HEAD checkpoint, deduplication and deterministic output"
