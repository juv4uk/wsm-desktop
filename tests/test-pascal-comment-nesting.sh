#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Самотест сторожа вкладених блокових коментарів: сторож мусить ловити новий
# випадок, поважати храповик і валити застарілий запис. Без цих трьох випадків
# сторож або тихо пропускає все, або тихо дозволяє все - і те, і те виглядає
# зеленим.
set -eu
LC_ALL=C; export LC_ALL

root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)
guard="$root/scripts/check-pascal-comment-nesting.sh"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT INT TERM

fail() { echo "PASCAL-COMMENT-NESTING-SELFTEST-FAIL: $*" >&2; exit 1; }
pass() { echo "PASS $*"; }

tree="$work/tree"
mkdir -p "$tree/tests"
git -C "$tree" init -q
git -C "$tree" config user.email selftest@example.invalid
git -C "$tree" config user.name selftest

cat > "$tree/clean.pas" <<'PAS'
{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Коментар без дужок усередині: рядок із "дужкою" тут не рахується. }
program clean;
begin
end.
PAS

known="$tree/tests/pascal-comment-nesting-known.txt"
printf '# порожній храповик\n' > "$known"
git -C "$tree" add -A >/dev/null
git -C "$tree" commit -qm base

run() { PASCAL_NESTING_KNOWN="$known" sh "$guard" "$tree" >"$work/out" 2>&1; }

if run; then pass 'чисте дерево проходить'; else cat "$work/out" >&2; fail 'чисте дерево не проходить'; fi

# 1. Новий вкладений коментар мусить валити сторож.
cat > "$tree/nested.pas" <<'PAS'
{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Діаграма: { A } повторюється }
program nested;
begin
end.
PAS
git -C "$tree" add -A >/dev/null
git -C "$tree" commit -qm nested
if run; then fail 'новий вкладений коментар не зловлено'; fi
grep -q 'nested.pas' "$work/out" || fail 'у звіті немає файла з вкладеним коментарем'
pass 'новий вкладений коментар зловлено'

# 2. Той самий файл, внесений у храповик, проходить.
printf 'nested.pas  # навмисна фікстура\n' >> "$known"
git -C "$tree" add -A >/dev/null
git -C "$tree" commit -qm ratchet
if run; then pass 'запис храповика дозволяє відомий файл'; else cat "$work/out" >&2; fail 'храповик не діє'; fi

# 3. Застарілий запис валить сторож: файл виправили, а запис лишили.
cat > "$tree/nested.pas" <<'PAS'
{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Діаграма: ⟨ A ⟩ повторюється }
program nested;
begin
end.
PAS
git -C "$tree" add -A >/dev/null
git -C "$tree" commit -qm fixed
if run; then fail 'застарілий запис храповика не зловлено'; fi
grep -q 'застарів' "$work/out" || fail 'у звіті немає слова «застарів»'
pass 'застарілий запис храповика зловлено'

echo 'PASCAL-COMMENT-NESTING-SELFTEST-PASS'
