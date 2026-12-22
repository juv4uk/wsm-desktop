#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Самотест графіків складності в окремому тимчасовому репозиторії.
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' 0 HUP INT TERM
REPO=$TMP/repo

fail() { echo "PACKAGE_COMPLEXITY_TEST_FAIL: $1" >&2; exit 1; }

mkdir -p "$REPO/tools/pascal" "$REPO/ui/src" "$REPO/docs/complexity" "$REPO/bazar"
cp "$ROOT/tools/pascal/package_complexity_history.sh" "$ROOT/tools/pascal/wsm_code_lines.pas" "$REPO/tools/pascal/"

cat > "$REPO/docs/complexity/packages.tsv" <<'EOF_REGISTRY'
# id|name|color|paths
tool|Інструмент|#2E8B57|tools/pascal/tool*.pas
ui|Інтерфейс|#C94B5B|ui/src
fpc|FPC|#D97706|-
EOF_REGISTRY
printf '%s\n' 'tool-1.0-aaaaaaa 1111.narinfo' 'fpc-3.3.1-bbbbbbb 2222.narinfo' > "$REPO/bazar/index.txt"
printf '%s\n' 'NarSize: 2049' > "$REPO/bazar/1111.narinfo"

# Чотири рядки коду: коментарі всіх трьох видів і порожні не рахуються.
cat > "$REPO/tools/pascal/tool.pas" <<'EOF_TOOL'
{ коментар { вкладений }
  на кілька рядків }
program tool; // хвіст

(* ще один
*)
const S = '{ це не коментар';
begin
end.
EOF_TOOL
printf '%s\n' 'unit tool_selftest;' > "$REPO/tools/pascal/tool_selftest.pas"
printf '%s\n' 'unit a;' > "$REPO/ui/src/a.pas"

git -C "$REPO" init -q
git -C "$REPO" config user.name "WSM package complexity test"
git -C "$REPO" config user.email "package-complexity-test@example.invalid"
commit_at() {
  git -C "$REPO" add -A
  GIT_AUTHOR_DATE="$1" GIT_COMMITTER_DATE="$1" git -C "$REPO" commit -q -m step
}
generate() { sh "$REPO/tools/pascal/package_complexity_history.sh" >/dev/null; }
CSV=$REPO/docs/complexity/package-lines.csv
PAGE=$REPO/docs/complexity/packages.md

commit_at '2026-12-01T12:00:00+02:00'
generate
grep -qx '2026-12-01,tool,4,1' "$CSV" || fail "рядки коду пораховано не так"
grep -qF '| Інструмент | 4 | 1 | 3 |' "$PAGE" || fail "рядок таблиці"
grep -qF '| FPC | — | — | — |' "$PAGE" || fail "пакет без свого коду"
! grep -q mermaid "$PAGE" || fail "графік з однієї точки"

printf '%s\n' 'x' >> "$REPO/ui/src/a.pas"
commit_at '2026-12-02T12:00:00+02:00'
printf '%s\n' 'y' >> "$REPO/ui/src/a.pas"
commit_at '2026-12-03T10:00:00+02:00'
printf '%s\n' 'z' >> "$REPO/ui/src/a.pas"
# Той самий день за Києвом, хоч за UTC ще попередній: береться останній коміт дня.
commit_at '2026-12-02T23:30:00+00:00'
generate
grep -qx '2026-12-03,ui,4,1' "$CSV" || fail "день за Києвом"
[ "$(grep -c ',ui,' "$CSV")" -eq 3 ] || fail "по точці на день"
grep -qF 'line [1,2,4]' "$PAGE" || fail "графік із трьох значень"
grep -qF 'x-axis ["01.12","02.12","03.12"]' "$PAGE" || fail "дати на осі"
! grep -qF 'title "Інструмент' "$PAGE" || fail "незмінний розмір не потребує графіка"

cp "$PAGE" "$TMP/first"
generate
cmp -s "$TMP/first" "$PAGE" || fail "повторний запуск дав інше"

printf '%s\n' 'unknown-1.0-1234567 7777.narinfo' >> "$REPO/bazar/index.txt"
if sh "$REPO/tools/pascal/package_complexity_history.sh" >"$TMP/stdout" 2>"$TMP/stderr"; then
  fail "незареєстрований пакет пройшов мовчки"
fi
grep -qF 'unknown-1.0-1234567' "$TMP/stderr" || fail "не названо пакет"

echo "PACKAGE_COMPLEXITY_TEST_PASS"
