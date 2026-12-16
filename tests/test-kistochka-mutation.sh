#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
#
# Гейт, що охороняє гейт.
#
# Правило проєкту: «перевірка, яка не може впасти, гірша за відсутню».
# Тому цей тест НАВМИСНО ламає бекенд і вимагає, щоб
# tests/test-kistochka-native.sh це помітив.
#
# Якщо хоч одна мутація проходить незаміченою — нативний тест нічого не
# вартий, і це треба знати раніше, ніж він «позеленіє» на справжній
# помилці.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd -P)
SRC="$ROOT/tools/pascal/kistochka/kistochka_backend.pas"
NATIVE="$ROOT/tests/test-kistochka-native.sh"
USES="$ROOT/tests/test-kistochka-uses.sh"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

[ -f "$SRC" ] || { echo "FAIL: немає $SRC" >&2; exit 1; }
cp "$SRC" "$WORK/orig.pas"

# Кожна мутація: рядок-якір і заміна. Мутація мусить змінити файл —
# інакше вона нічого не перевіряє.
mutate() {
  local name=$1 anchor=$2 repl=$3
  cp "$WORK/orig.pas" "$SRC"
  if ! grep -qF -- "$anchor" "$SRC"; then
    echo "FAIL: мутація «$name» не знайшла якір — тест застарів" >&2
    cp "$WORK/orig.pas" "$SRC"
    exit 1
  fi
  python3 - "$SRC" "$anchor" "$repl" <<'PY'
import sys
path, anchor, repl = sys.argv[1], sys.argv[2], sys.argv[3]
t = open(path, encoding="utf-8").read()
open(path, "w", encoding="utf-8").write(t.replace(anchor, repl, 1))
PY
  echo "  мутація: $name"
}

# Мутацію мусить помітити ХОЧ ОДИН тест. Перевіряємо обидва: нативний
# не знає про «uses», і тому мутація в кодогенерації оголошень для
# нього невидима — це не робить її безпечною.
check_caught() {
  local name=$1 caught=0
  if ! bash "$NATIVE" >"$WORK/out.log" 2>&1; then caught=1; fi
  if ! bash "$USES" >"$WORK/uses.log" 2>&1; then caught=1; fi
  if [ "$caught" -eq 0 ]; then
    cp "$WORK/orig.pas" "$SRC"
    echo "FAIL: мутацію «$name» НЕ помітив жоден тест" >&2
    tail -3 "$WORK/out.log" >&2
    tail -3 "$WORK/uses.log" >&2
    exit 1
  fi
  echo "  спіймано: $name"
}

echo "Перевіряю, що нативний тест уміє падати:"

mutate "додавання стало відніманням" \
  "nkAdd: Op := '  add %rcx, %rax';" \
  "nkAdd: Op := '  sub %rcx, %rax';"
check_caught "додавання стало відніманням"

mutate "зсув поля ігнорується" \
  "        if Off > 0 then" \
  "        if False then"
check_caught "зсув поля ігнорується"

mutate "запис-параметр копіюється лише першим словом" \
  "    if Sz > 8 then" \
  "    if False then"
check_caught "запис-параметр копіюється лише першим словом"

mutate "нижня межа масиву ігнорується" \
  "        if N.IdxSet then" \
  "        if False then"
check_caught "нижня межа масиву ігнорується"

mutate "логічне not стало побітовим" \
  "        if N.Logical then" \
  "        if False then"
check_caught "логічне not стало побітовим"

mutate "знак числа губиться" \
  "  Emit(B, '  mov \$1, %r9d' + LineEnding);" \
  "  Emit(B, '  mov \$0, %r9d' + LineEnding);"
check_caught "знак числа губиться"

cp "$WORK/orig.pas" "$SRC"

# Після відкату тест мусить бути зеленим — інакше ми щось зламали самі.
if ! bash "$NATIVE" >"$WORK/final.log" 2>&1 || ! bash "$USES" >"$WORK/finalu.log" 2>&1; then
  echo "FAIL: після відкату тест не зелений" >&2
  tail -5 "$WORK/final.log" >&2
  exit 1
fi

echo "PASS: нативний тест ловить усі мутації й зелений після відкату"
