#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Isolated regression test for package complexity histories, colors and registry guard.
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' 0 HUP INT TERM
REPO=$TMP/repo

mkdir -p "$REPO/tools/pascal" "$REPO/kernel/src" "$REPO/ui/src" \
  "$REPO/ui/packages/hodynnyk" "$REPO/ui/packages/vyshneva-theme" \
  "$REPO/docs/complexity" "$REPO/bazar"
cp "$ROOT/tools/pascal/package_complexity_history.sh" "$REPO/tools/pascal/"

cat > "$REPO/docs/complexity/packages.tsv" <<'EOF_REGISTRY'
# id|name|color|metric|unit|source|method
bazar|Bazar|#3685D6|pascal-files|власні Pascal-модулі|tools/pascal|Файли bazar*.pas без *_selftest.pas.
fpc|FPC 3.3.1|#D97706|external|не вимірюється|external|Зовнішній бінарний пакет.
hodynnyk|Годинник|#0F9D8A|config-entries|активні декларації картки|ui/packages/hodynnyk/package.card|Активні рядки key=value.
kernel|Ядро|#8064C2|pascal-files|Pascal-модулі ядра|kernel|Pascal-файли ядра без самотестів.
vyshneva-theme|Вишнева тема|#C45D9B|config-entries|активні налаштування теми|ui/packages/vyshneva-theme/theme.conf|Активні рядки key=value.
vyshnia|Вишня|#C94B5B|pascal-files|Pascal-модулі інтерфейсу|ui/src|Pascal-файли інтерфейсу.
tool|Інструмент|#2E8B57|pascal-lines|рядки Pascal|tools/pascal/tool.pas tools/pascal/tool_unit.pas|Рядки без порожніх.
EOF_REGISTRY

cat > "$REPO/bazar/index.txt" <<'EOF_INDEX'
bazar-0.1.0-aaaaaaa 11111111111111111111111111111111.narinfo
fpc-3.3.1-bbbbbbb 22222222222222222222222222222222.narinfo
hodynnyk-1.0-ccccccc 33333333333333333333333333333333.narinfo
kernel-0.1.0-ddddddd 44444444444444444444444444444444.narinfo
vyshneva-theme-0.1.0-eeeeeee 55555555555555555555555555555555.narinfo
vyshnia-0.1.0-fffffff 66666666666666666666666666666666.narinfo
EOF_INDEX

printf '%s\n' 'unit bazar;' > "$REPO/tools/pascal/bazar.pas"
printf '%s\n' 'unit bazar_manager;' > "$REPO/tools/pascal/bazar_manager.pas"
printf '%s\n' 'unit bazar_selftest;' > "$REPO/tools/pascal/bazar_selftest.pas"
printf 'program tool;\n\nbegin\nend.\n' > "$REPO/tools/pascal/tool.pas"
printf '%s\n' 'unit tool_unit;' > "$REPO/tools/pascal/tool_unit.pas"
printf '%s\n' 'unit wsm_entry;' > "$REPO/kernel/src/wsm.entry.pas"
printf '%s\n' 'unit vy_core;' > "$REPO/ui/src/vy_core.pas"
cat > "$REPO/ui/packages/hodynnyk/package.card" <<'EOF_CARD'
card=1
title=Clock
# comment is not an active setting
rights.clock=read
EOF_CARD
printf '%s\n' 'title=Cherry' > "$REPO/ui/packages/vyshneva-theme/theme.conf"

git -C "$REPO" init -q
git -C "$REPO" config user.name "WSM package complexity test"
git -C "$REPO" config user.email "package-complexity-test@example.invalid"

commit_at() {
  timestamp=$1
  message=$2
  git -C "$REPO" add -- .
  GIT_AUTHOR_DATE="$timestamp" GIT_COMMITTER_DATE="$timestamp" \
    git -C "$REPO" commit -q -m "$message"
}

commit_at '2026-12-22T01:00:00Z' 'initial package inventory'
first_sha=$(git -C "$REPO" rev-parse HEAD)
sh "$REPO/tools/pascal/package_complexity_history.sh"

grep -F ",$first_sha,2" "$REPO/docs/complexity/package-history/bazar.csv" >/dev/null
grep -F ",$first_sha,1" "$REPO/docs/complexity/package-history/kernel.csv" >/dev/null
grep -F ",$first_sha,1" "$REPO/docs/complexity/package-history/vyshnia.csv" >/dev/null
grep -F ",$first_sha,3" "$REPO/docs/complexity/package-history/hodynnyk.csv" >/dev/null
grep -F ",$first_sha,1" "$REPO/docs/complexity/package-history/vyshneva-theme.csv" >/dev/null
grep -F 'plotColorPalette: "#3685D6"' "$REPO/docs/complexity/packages/bazar.md" >/dev/null
grep -F 'Немає власного дерева вихідного коду' "$REPO/docs/complexity/packages/fpc.md" >/dev/null
test ! -e "$REPO/docs/complexity/package-history/fpc.csv"
# Три непорожні рядки програми й один рядок її модуля.
grep -F ",$first_sha,4" "$REPO/docs/complexity/package-history/tool.csv" >/dev/null

printf '%s\n' 'unit bazar_trust;' > "$REPO/tools/pascal/bazar_trust.pas"
printf '%s\n' 'window.1.resize=yes' >> "$REPO/ui/packages/hodynnyk/package.card"
printf '%s\n' 'background=#202020' >> "$REPO/ui/packages/vyshneva-theme/theme.conf"
commit_at '2026-12-22T02:00:00Z' 'grow selected package structures'
second_sha=$(git -C "$REPO" rev-parse HEAD)
sh "$REPO/tools/pascal/package_complexity_history.sh"

grep -F ",$first_sha,2" "$REPO/docs/complexity/package-history/bazar.csv" >/dev/null
grep -F ",$second_sha,3" "$REPO/docs/complexity/package-history/bazar.csv" >/dev/null
grep -F ",$second_sha,4" "$REPO/docs/complexity/package-history/hodynnyk.csv" >/dev/null
grep -F ",$second_sha,2" "$REPO/docs/complexity/package-history/vyshneva-theme.csv" >/dev/null
if grep -F "$second_sha" "$REPO/docs/complexity/package-history/kernel.csv" >/dev/null || \
   grep -F "$second_sha" "$REPO/docs/complexity/package-history/vyshnia.csv" >/dev/null; then
  echo "PACKAGE_COMPLEXITY_TEST_FAIL: unchanged package received a point" >&2
  exit 1
fi
grep -F 'line [2, 3]' "$REPO/docs/complexity/packages/bazar.md" >/dev/null
grep -F 'line [3, 4]' "$REPO/docs/complexity/packages/hodynnyk.md" >/dev/null
grep -F 'line [1, 2]' "$REPO/docs/complexity/packages/vyshneva-theme.md" >/dev/null
# A source edit that leaves the package file count unchanged must add no point.
printf '%s\n' '{ comment-only source edit; file count is unchanged }' >> "$REPO/tools/pascal/bazar.pas"
commit_at '2026-12-22T02:30:00Z' 'edit package source without changing its metric'
third_sha=$(git -C "$REPO" rev-parse HEAD)
sh "$REPO/tools/pascal/package_complexity_history.sh"
for package in bazar hodynnyk kernel vyshneva-theme vyshnia; do
  if grep -F "$third_sha" "$REPO/docs/complexity/package-history/$package.csv" >/dev/null; then
    echo "PACKAGE_COMPLEXITY_TEST_FAIL: unchanged metric added a point to $package" >&2
    exit 1
  fi
done
test "$(grep -c '^[0-9]' "$REPO/docs/complexity/package-history/bazar.csv")" -eq 2
grep -F '## Як читати' "$REPO/docs/complexity/packages.md" >/dev/null
grep -F 'коміти без зміни метрики не додають штучних точок' "$REPO/docs/complexity/packages.md" >/dev/null
# A commit outside package sources must not create a false history point.
mkdir -p "$REPO/docs/other"
printf '%s\n' 'independent documentation update' > "$REPO/docs/other/unrelated.md"
commit_at '2026-12-22T02:45:00Z' 'unrelated documentation update'
foreign_sha=$(git -C "$REPO" rev-parse HEAD)
sh "$REPO/tools/pascal/package_complexity_history.sh"
for package in bazar hodynnyk kernel vyshneva-theme vyshnia; do
  if grep -F "$foreign_sha" "$REPO/docs/complexity/package-history/$package.csv" >/dev/null; then
    echo "PACKAGE_COMPLEXITY_TEST_FAIL: unrelated commit added a point to $package" >&2
    exit 1
  fi
done


cp -R "$REPO/docs/complexity" "$TMP/first-output"
sh "$REPO/tools/pascal/package_complexity_history.sh" >/dev/null
diff -r "$TMP/first-output" "$REPO/docs/complexity" >/dev/null

# Generated output is tracked before the CI-style freshness comparison.
sh "$REPO/tools/pascal/package_complexity_history.sh" >/dev/null
git -C "$REPO" add -N docs/complexity/packages.md docs/complexity/packages docs/complexity/package-history
git -C "$REPO" diff --check
if ! git -C "$REPO" diff --exit-code -- docs/complexity/packages.md docs/complexity/packages docs/complexity/package-history >/dev/null; then
  echo "PACKAGE_COMPLEXITY_TEST_FAIL: committed graphs differ from regenerated output" >&2
  exit 1
fi

printf '%s\n' 'unknown-1.0-1234567 77777777777777777777777777777777.narinfo' \
  >> "$REPO/bazar/index.txt"
commit_at '2026-12-22T03:00:00Z' 'add unregistered package'
if sh "$REPO/tools/pascal/package_complexity_history.sh" >"$TMP/stdout" 2>"$TMP/stderr"; then
  echo "PACKAGE_COMPLEXITY_TEST_FAIL: an unregistered package was silently omitted" >&2
  exit 1
fi
grep -F 'Немає кольору й графіка для пакета unknown-1.0-1234567' "$TMP/stderr" >/dev/null

echo "PACKAGE_COMPLEXITY_TEST_PASS: per-package metrics, stable colors, metric-change history, deterministic output and missing-package guard"
