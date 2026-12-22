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
# Викликано — це рядок `run:`, у якому справді є `make` і ціль. Згадка імені в
# коментарі, у тригері `paths:`, у `name:` кроку або в замаскованому кроці
# (`if: false`, `continue-on-error`, `|| true`) викликом не вважається: інакше
# сторож обманювався б власним описом. Розбір workflow — lib/workflow-run-lines.sh.
#
# Чого сторож не вміє: ціль, оголошену через змінну (`$(NAME):`), він не
# побачить. Таку ціль треба писати явно.
#
# --selftest доводить, що сторож відмовляє: будує тимчасові дерева й вимагає
# відмови на забутій цілі, на згадці в коментарі, у `paths:`, у `name:`, під
# `if: false`, під `continue-on-error`, із `|| true`, на другій цілі складено-
# го правила та на застарілому боргу в обидва боки.
set -eu

SELF=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)/$(basename -- "$0")
ROOT=${WSM_SELFTEST_ROOT:-$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)}
BASELINE=tests/make-selftest-unwired.txt
MAKEFILES="tools/pascal/Makefile ui/Makefile"

. "$(dirname "$0")/lib/workflow-run-lines.sh"

# Цілі *-selftest з усіх Makefile-ів. Правило може оголошувати кілька цілей
# одразу (`a-selftest b-selftest:`), тому розбираємо ліву частину до двокрапки.
targets() {
  for makefile in $MAKEFILES; do
    [ -f "$ROOT/$makefile" ] || continue
    sed -n 's/^\([^[:space:]#][^:=]*\):.*/\1/p' "$ROOT/$makefile" |
      tr ' ' '\n' |
      grep -E '^[A-Za-z0-9_.-]+-selftest$' || true
  done | sort -u
}

# Викликані цілі: лише справжні команди `make` в рядках `run:`.
executed_targets() {
  wsm_run_lines "$ROOT" |
    while IFS= read -r body; do
      case " $body " in
        *[[:space:]]make[[:space:]]*) ;;
        *) continue ;;
      esac
      for word in $body; do
        case $word in
          *-selftest) printf '%s\n' "$word" ;;
        esac
      done
    done |
    sort -u
}

baseline_targets() {
  [ -f "$ROOT/$BASELINE" ] || return 0
  sed -e 's/[[:space:]]*#.*$//' -e 's/[[:space:]]*$//' "$ROOT/$BASELINE" |
    grep -E '^[a-z0-9_.-]+-selftest([[:space:]]|$)' |
    sed -n 's/^\([a-z0-9_.-]*-selftest\).*/\1/p' | sort -u || true
}

check_tree() {
  all=$(targets)
  if [ -z "$all" ]; then
    echo "MAKE_SELFTEST_EXECUTED_FAIL: у $MAKEFILES немає жодної цілі *-selftest" >&2
    return 1
  fi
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
    echo "MAKE_SELFTEST_EXECUTED_FAIL: $target ніде не викликається — додайте крок make ... $target у workflow або рядок у $BASELINE з причиною." >&2
    failures=$((failures + 1))
  done

  # Борг має бути справжнім: ціль існує й досі не викликається.
  for target in $debt; do
    if ! printf '%s\n' "$all" | grep -qx "$target"; then
      echo "MAKE_SELFTEST_EXECUTED_FAIL: $BASELINE згадує $target, якої вже немає в $MAKEFILES — приберіть рядок." >&2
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
  echo "MAKE_SELFTEST_EXECUTED_PASS: $total цілей *-selftest, у боргу $(printf '%s\n' "$debt" | grep -c . || true)"
}

# --- самоперевірка -----------------------------------------------------------

fixture_tree() {
  rm -rf "$1"
  mkdir -p "$1/.github/workflows" "$1/tools/pascal" "$1/tests"
  {
    printf 'wired-selftest:\n\t@true\n\n'
    printf 'orphan-selftest:\n\t@true\n\n'
    printf 'first-selftest second-selftest:\n\t@true\n\n'
  } >"$1/tools/pascal/Makefile"
  printf 'name: fixture\njobs:\n  build:\n    steps:\n      - run: make -C tools/pascal wired-selftest\n' \
    >"$1/.github/workflows/fixture.yml"
  printf '# борг\n' >"$1/tests/make-selftest-unwired.txt"
}

# Додає борг на цілі, які інакше валили б дерево, щоб перевіряти саме відмову.
debt_for_noise() {
  printf 'orphan-selftest — шум\nfirst-selftest — шум\nsecond-selftest — шум\n' \
    >>"$1/tests/make-selftest-unwired.txt"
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

expect_names() {
  grep -q "$2" "$1/log" || {
    echo "MAKE_SELFTEST_GUARD_SELFTEST_FAIL: відмова не називає $2" >&2
    cat "$1/log" >&2
    return 1
  }
}

selftest() {
  tmp=$(mktemp -d /tmp/wsm-make-selftest.XXXXXX)
  trap 'rm -rf "$tmp"' 0 HUP INT TERM
  tree="$tmp/tree"
  wf="$tree/.github/workflows/fixture.yml"

  # 1. Ціль, якої ніхто не кличе і якої немає в боргу.
  fixture_tree "$tree"
  expect_reject 'забута ціль' "$tree" || return 1
  expect_names "$tree" 'orphan-selftest' || return 1

  # 2. Та сама ціль, записана в борг з причиною.
  debt_for_noise "$tree"
  expect_accept 'цілі в боргу' "$tree" || return 1

  # 3. Згадка в коментарі workflow — не виклик (саме ця дірка була в першій версії).
  fixture_tree "$tree"
  printf '      # крок із make -C tools/pascal orphan-selftest колись буде\n' >>"$wf"
  expect_reject 'згадка в коментарі' "$tree" || return 1
  expect_names "$tree" 'orphan-selftest' || return 1

  # 4. Згадка в тригері paths: — не виклик.
  fixture_tree "$tree"
  printf '  push:\n    paths:\n      - "tools/pascal/orphan-selftest"\n' >>"$wf"
  expect_reject 'згадка в paths:' "$tree" || return 1

  # 5. Згадка в name: кроку — не виклик.
  fixture_tree "$tree"
  printf '      - name: orphan-selftest колись\n        run: echo hi\n' >>"$wf"
  expect_reject 'згадка в name:' "$tree" || return 1

  # 6. Крок під if: false.
  fixture_tree "$tree"
  printf '      - if: false\n        run: make -C tools/pascal orphan-selftest\n' >>"$wf"
  expect_reject 'if: false' "$tree" || return 1

  # 7. Крок під continue-on-error: true.
  fixture_tree "$tree"
  printf '      - continue-on-error: true\n        run: make -C tools/pascal orphan-selftest\n' >>"$wf"
  expect_reject 'continue-on-error' "$tree" || return 1

  # 8. Замаскована відмова.
  fixture_tree "$tree"
  printf '      - run: make -C tools/pascal orphan-selftest || true\n' >>"$wf"
  expect_reject '|| true' "$tree" || return 1

  # 9. Справжній виклик — приймається, і борг із цією ціллю стає застарілим.
  fixture_tree "$tree"
  debt_for_noise "$tree"
  printf '      - run: make -C tools/pascal orphan-selftest\n' >>"$wf"
  expect_reject 'борг, який уже закрито' "$tree" || return 1
  expect_names "$tree" 'orphan-selftest' || return 1

  # 10. Складене правило: друга ціль не стає викликаною разом із першою.
  fixture_tree "$tree"
  printf 'orphan-selftest — шум\n' >>"$tree/tests/make-selftest-unwired.txt"
  printf '      - run: make -C tools/pascal first-selftest\n' >>"$wf"
  expect_reject 'друга ціль складеного правила' "$tree" || return 1
  expect_names "$tree" 'second-selftest' || return 1

  # 11. Борг на ціль, якої вже немає в Makefile.
  fixture_tree "$tree"
  printf 'gone-selftest — цілі не існує\n' >>"$tree/tests/make-selftest-unwired.txt"
  expect_reject 'борг на неіснуючу ціль' "$tree" || return 1

  # 12. Makefile без цілей *-selftest.
  fixture_tree "$tree"
  printf 'all:\n\t@true\n' >"$tree/tools/pascal/Makefile"
  expect_reject 'Makefile без цілей' "$tree" || return 1

  # 13. Усе викликане — борг порожній.
  fixture_tree "$tree"
  {
    printf '      - run: make -C tools/pascal wired-selftest\n'
    printf '      - run: make -C tools/pascal orphan-selftest first-selftest second-selftest\n'
  } >>"$wf"
  expect_accept 'усі цілі викликані' "$tree" || return 1

  # 14. Порядок ключів у кроці вільний: `run:` вище за `if: false` — той самий
  #     вимкнений крок. Перша версія сторожа цього не бачила.
  fixture_tree "$tree"
  printf '      - run: make -C tools/pascal orphan-selftest\n        if: false\n' >>"$wf"
  expect_reject 'if: false після run:' "$tree" || return 1
  expect_names "$tree" 'orphan-selftest' || return 1

  # 15. Рядок `- ` у літеральному блоці вимкненого кроку не робить його живим.
  fixture_tree "$tree"
  printf '      - if: false\n        env:\n          NOTE: |\n            - приклад\n        run: make -C tools/pascal orphan-selftest\n' >>"$wf"
  expect_reject 'дефіс списку в env: вимкненого кроку' "$tree" || return 1
  expect_names "$tree" 'orphan-selftest' || return 1

  # 16. Job під if: false не виконує жодного свого кроку.
  fixture_tree "$tree"
  printf 'name: masked\njobs:\n  build:\n    if: false\n    steps:\n      - run: make -C tools/pascal orphan-selftest\n' \
    >"$tree/.github/workflows/masked-job.yml"
  expect_reject 'job під if: false' "$tree" || return 1
  expect_names "$tree" 'orphan-selftest' || return 1

  # 17. Те саме без маски — живий крок із літералом у env: зараховується.
  #     Інакше виправлення просто перестало б бачити справжні кроки: борг на
  #     цю ціль стає закритим, і сторож мусить це назвати.
  fixture_tree "$tree"
  debt_for_noise "$tree"
  printf '      - env:\n          NOTE: |\n            - приклад\n        run: make -C tools/pascal orphan-selftest\n' >>"$wf"
  expect_reject 'живий крок із літералом у env:' "$tree" || return 1
  expect_names "$tree" 'orphan-selftest' || return 1

  echo "MAKE_SELFTEST_GUARD_SELFTEST=PASS: 17 випадків"
}

case ${1:-} in
  --selftest) selftest ;;
  '') check_tree ;;
  *) echo "вжиток: $0 [--selftest]" >&2; exit 2 ;;
esac
