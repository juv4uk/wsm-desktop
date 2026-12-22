#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# SPDX-FileCopyrightText: 2026 Vyshnia authors
#
# Самотест, якого ніхто не кличе, не доводить нічого.
#
# У tools/pascal/Makefile є цілі *-selftest, які запускають зібрані перевірки.
# Workflow кличе їх поіменно, тому ціль, яку ніхто не вписав у жоден workflow,
# просто не існує для CI: файл лежить, компілюється в інших цілях — і мовчить.
# Станом на 22.12 так жили дев'ять цілей, зокрема apchxi-selftest (сотні
# перевірок української розкладки) і kistochka-ddc-selftest.
#
# Правило: кожна ціль *-selftest має бути або викликана з якогось workflow,
# або записана в tests/make-selftest-unwired.txt з причиною. Список — це борг,
# а не дозвіл: запис у ньому не робить ціль виконаною, він лише робить борг
# видимим. Застарілі записи (цілі вже немає або її вже кличуть) теж провал.
#
# --selftest доводить, що сторож відмовляє: будує тимчасові дерева й вимагає
# відмови на забутій цілі та на застарілому записі, а проходження — на
# викликаній і на записаній у борг.
set -eu

SELF=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)/$(basename -- "$0")
ROOT=${WSM_SELFTEST_ROOT:-$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)}
WORKFLOWS=.github/workflows
MAKEFILE=tools/pascal/Makefile
BASELINE=tests/make-selftest-unwired.txt

targets() {
  sed -n 's/^\([a-z0-9_.-]*-selftest\):.*/\1/p' "$ROOT/$MAKEFILE" | sort -u
}

executed_targets() {
  for workflow in "$ROOT/$WORKFLOWS"/*.yml "$ROOT/$WORKFLOWS"/*.yaml; do
    [ -f "$workflow" ] || continue
    cat "$workflow"
  done | grep -oE '[a-z0-9_.-]+-selftest' | sort -u
}

baseline_targets() {
  [ -f "$ROOT/$BASELINE" ] || return 0
  sed -e 's/[[:space:]]*#.*$//' -e 's/[[:space:]]*$//' "$ROOT/$BASELINE" |
    grep -E '^[a-z0-9_.-]+-selftest([[:space:]]|$)' |
    sed -n 's/^\([a-z0-9_.-]*-selftest\).*/\1/p' | sort -u
}

check_tree() {
  [ -f "$ROOT/$MAKEFILE" ] || {
    echo "MAKE_SELFTEST_EXECUTED_FAIL: немає $MAKEFILE" >&2
    return 1
  }

  all=$(targets)
  [ -n "$all" ] || {
    echo "MAKE_SELFTEST_EXECUTED_FAIL: у $MAKEFILE немає жодної цілі *-selftest" >&2
    return 1
  }
  run=$(executed_targets)
  debt=$(baseline_targets)

  failures=0
  total=0
  for target in $all; do
    total=$((total + 1))
    if printf '%s\n' "$run" | grep -qx "$target"; then
      continue
    fi
    if printf '%s\n' "$debt" | grep -qx "$target"; then
      continue
    fi
    echo "MAKE_SELFTEST_EXECUTED_FAIL: $target ніде не викликається — додайте крок у workflow або рядок у $BASELINE з причиною." >&2
    failures=$((failures + 1))
  done

  # Борг має бути справжнім: ціль існує й досі не викликається.
  for target in $debt; do
    if ! printf '%s\n' "$all" | grep -qx "$target"; then
      echo "MAKE_SELFTEST_EXECUTED_FAIL: $BASELINE згадує $target, якої вже немає в $MAKEFILE — приберіть рядок." >&2
      failures=$((failures + 1))
      continue
    fi
    if printf '%s\n' "$run" | grep -qx "$target"; then
      echo "MAKE_SELFTEST_EXECUTED_FAIL: $BASELINE згадує $target, яку вже викликають із workflow — приберіть рядок, борг закрито." >&2
      failures=$((failures + 1))
    fi
  done

  if [ "$failures" -ne 0 ]; then
    echo "MAKE_SELFTEST_EXECUTED_FAIL: $failures зауваг на $total цілей" >&2
    return 1
  fi
  echo "MAKE_SELFTEST_EXECUTED_PASS: $total цілей *-selftest, у боргу $(printf '%s' "$debt" | grep -c . || true)"
}

# --- самоперевірка -----------------------------------------------------------

fixture_tree() {
  rm -rf "$1"
  mkdir -p "$1/.github/workflows" "$1/tools/pascal" "$1/tests"
  printf 'wired-selftest:\n\t@true\n\norphan-selftest:\n\t@true\n\n' >"$1/tools/pascal/Makefile"
  printf 'name: fixture\njobs:\n  build:\n    steps:\n      - run: make -C tools/pascal wired-selftest\n' \
    >"$1/.github/workflows/fixture.yml"
  printf '# борг\n' >"$1/tests/make-selftest-unwired.txt"
}

expect_reject() {
  if WSM_SELFTEST_ROOT="$2" sh "$SELF" >"$2/log" 2>&1; then
    echo "MAKE_SELFTEST_GUARD_SELFTEST_FAIL: сторож пропустив випадок «$1»" >&2
    return 1
  fi
  return 0
}

expect_accept() {
  if ! WSM_SELFTEST_ROOT="$2" sh "$SELF" >"$2/log" 2>&1; then
    echo "MAKE_SELFTEST_GUARD_SELFTEST_FAIL: сторож відмовив на справжньому випадку «$1»" >&2
    cat "$2/log" >&2
    return 1
  fi
  return 0
}

selftest() {
  tmp=$(mktemp -d /tmp/wsm-make-selftest.XXXXXX)
  trap 'rm -rf "$tmp"' 0 HUP INT TERM
  tree="$tmp/tree"

  # 1. Ціль, якої ніхто не кличе і якої немає в боргу.
  fixture_tree "$tree"
  expect_reject 'забута ціль' "$tree" || return 1
  grep -q 'orphan-selftest' "$tree/log" || {
    echo "MAKE_SELFTEST_GUARD_SELFTEST_FAIL: відмова не називає забуту ціль" >&2
    return 1
  }

  # 2. Та сама ціль, записана в борг з причиною.
  printf 'orphan-selftest — не викликається; причина вказана\n' >>"$tree/tests/make-selftest-unwired.txt"
  expect_accept 'ціль у боргу' "$tree" || return 1

  # 3. Застарілий борг: ціль уже викликають.
  printf 'wired-selftest — борг, якого вже немає\n' >>"$tree/tests/make-selftest-unwired.txt"
  expect_reject 'застарілий запис боргу' "$tree" || return 1

  # 4. Застарілий борг: цілі вже немає в Makefile.
  fixture_tree "$tree"
  printf 'gone-selftest — цілі не існує\n' >>"$tree/tests/make-selftest-unwired.txt"
  expect_reject 'борг на неіснуючу ціль' "$tree" || return 1

  # 5. Порожній Makefile без цілей *-selftest.
  fixture_tree "$tree"
  printf 'all:\n\t@true\n' >"$tree/tools/pascal/Makefile"
  expect_reject 'Makefile без цілей' "$tree" || return 1

  # 6. Усе викликане — борг порожній.
  fixture_tree "$tree"
  printf 'name: fixture\njobs:\n  build:\n    steps:\n      - run: make -C tools/pascal wired-selftest\n      - run: make -C tools/pascal orphan-selftest\n' \
    >"$tree/.github/workflows/fixture.yml"
  expect_accept 'усі цілі викликані' "$tree" || return 1

  echo "MAKE_SELFTEST_GUARD_SELFTEST=PASS: 6 випадків"
}

case ${1:-} in
  --selftest) selftest ;;
  '') check_tree ;;
  *) echo "вжиток: $0 [--selftest]" >&2; exit 2 ;;
esac
