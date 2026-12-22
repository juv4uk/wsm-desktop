#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# SPDX-FileCopyrightText: 2026 Vyshnia authors
#
# Самотест доводить щось лише тоді, коли його виконують.
#
# Крок «Build every program» у fpc-build.yml компілює кожен *.lpr у дереві.
# Через це забутий самотест дає зелений CI: файл збирається, а його перевірки
# не біжать жодного разу. Так kernel/tests/wsm_heap_selftest.lpr (52 перевірки
# купи) прожив без виконання, і жоден крок цього не показав.
#
# Сторож тримає одне правило: для кожного kernel/tests/*.lpr у якомусь
# workflow має бути рядок, що запускає зібраний двійковий файл. Компіляція не
# рахується: рядок компіляції починається з компілятора (fpc, $FPC), а запуск —
# з шляху до двійкового файла (build/...). Тому перевіряємо саме другий.
#
# --selftest доводить, що сторож відмовляє, а не світиться зеленим: будує
# тимчасове дерево з самотестом, якого ніхто не запускає, вимагає відмови,
# потім додає запуск і вимагає проходження, і окремо вимагає відмови на
# порожньому каталозі самотестів.
set -eu

SELF=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)/$(basename -- "$0")
ROOT=${WSM_SELFTEST_ROOT:-$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)}
WORKFLOWS=.github/workflows
TESTS=kernel/tests

# Імена, які справді запускаються. Беремо рядки, що після відкидання відступів
# і префікса `run:` починаються з `build/` — це і `run: build/fpc/x`, і виклик
# усередині `run: |`. Дефіс і підкреслення зводимо до одного вигляду, бо
# kernel-power.yml кличе `build/kernel/wsm-power-selftest`, а fpc-build.yml —
# `build/fpc/wsm_power_selftest`.
collect_executed() {
  sed -n 's/^[[:space:]]*//; s/^run:[[:space:]]*//; s/^\(build\/[^[:space:]]*\).*/\1/p' \
    "$ROOT/$WORKFLOWS"/*.yml |
    while IFS= read -r binary; do
      base=${binary##*/}
      printf '%s\n' "$base" | tr '-' '_'
    done |
    sort -u
}

check_tree() {
  executed=$(collect_executed)

  set -- "$ROOT/$TESTS"/*.lpr
  if [ ! -e "$1" ]; then
    echo "KERNEL_SELFTEST_EXECUTED_FAIL: у $TESTS немає жодного самотесту" >&2
    return 1
  fi

  failures=0
  total=0
  for source in "$@"; do
    name=$(sed -n 's/^[[:space:]]*program[[:space:]][[:space:]]*\([A-Za-z_][A-Za-z0-9_]*\).*/\1/p' "$source" | head -1)
    if [ -z "$name" ]; then
      echo "KERNEL_SELFTEST_EXECUTED_FAIL: ${source#"$ROOT"/} не оголошує program" >&2
      failures=$((failures + 1))
      continue
    fi
    total=$((total + 1))
    if printf '%s\n' "$executed" | grep -qx "$name"; then
      continue
    fi
    echo "KERNEL_SELFTEST_EXECUTED_FAIL: ${source#"$ROOT"/} ($name) ніде не виконується — збирається, а перевірки не біжать. Додайте крок із запуском build/fpc/$name." >&2
    failures=$((failures + 1))
  done

  if [ "$failures" -ne 0 ]; then
    echo "KERNEL_SELFTEST_EXECUTED_FAIL: $failures з $total самотестів не виконуються" >&2
    return 1
  fi
  echo "KERNEL_SELFTEST_EXECUTED_PASS: $total самотестів ядра виконуються"
}

selftest() {
  tmp=$(mktemp -d /tmp/wsm-kernel-selftest.XXXXXX)
  trap 'rm -rf "$tmp"' 0 HUP INT TERM
  mkdir -p "$tmp/.github" "$tmp/kernel/tests"
  cp -R "$ROOT/$WORKFLOWS" "$tmp/.github/workflows"

  printf 'program wsm_orphan_selftest;\nbegin\nend.\n' >"$tmp/kernel/tests/wsm_orphan_selftest.lpr"
  if WSM_SELFTEST_ROOT="$tmp" sh "$SELF" >"$tmp/first.log" 2>&1; then
    echo "KERNEL_SELFTEST_GUARD_SELFTEST_FAIL: сторож пропустив самотест, якого ніхто не запускає" >&2
    cat "$tmp/first.log" >&2
    return 1
  fi
  if ! grep -q 'wsm_orphan_selftest' "$tmp/first.log"; then
    echo "KERNEL_SELFTEST_GUARD_SELFTEST_FAIL: відмова є, але не називає винуватий самотест" >&2
    cat "$tmp/first.log" >&2
    return 1
  fi

  printf '      - name: fixture\n        run: build/fpc/wsm_orphan_selftest\n' \
    >"$tmp/.github/workflows/guard-fixture.yml"
  if ! WSM_SELFTEST_ROOT="$tmp" sh "$SELF" >"$tmp/second.log" 2>&1; then
    echo "KERNEL_SELFTEST_GUARD_SELFTEST_FAIL: сторож не прийняв самотест, який запускають" >&2
    cat "$tmp/second.log" >&2
    return 1
  fi

  rm -f "$tmp/kernel/tests/wsm_orphan_selftest.lpr"
  if WSM_SELFTEST_ROOT="$tmp" sh "$SELF" >"$tmp/third.log" 2>&1; then
    echo "KERNEL_SELFTEST_GUARD_SELFTEST_FAIL: сторож пропустив порожній каталог самотестів" >&2
    return 1
  fi

  echo "KERNEL_SELFTEST_GUARD_SELFTEST=PASS"
}

case ${1:-} in
  --selftest) selftest ;;
  '') check_tree ;;
  *) echo "вжиток: $0 [--selftest]" >&2; exit 2 ;;
esac
