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
# Сторож тримає одне правило: для кожного самотесту ядра — kernel/tests/*.lpr
# і kernel/*_selftest.lpr — у якомусь workflow має бути рядок, що запускає
# зібраний двійковий файл.
#
# Що він ловить: самотест, якого ніхто не кличе; крок під `if: false` або
# `continue-on-error: true`; запуск, замаскований `|| true`; двійковий файл, що
# згаданий лише в `path:` артефакту (це не запуск); дві програми з одним ім'ям
# (тоді рядок запуску виконує інший двійковий файл, ніж здається).
#
# Чого він не доводить: що запуск справді відбувся й завершився успіхом. Це
# доводять самі кроки в CI, а не текстовий розбір YAML. Сторож — дешева
# перешкода забуттю, не заміна виконанню.
#
# --selftest доводить, що сторож відмовляє, а не світиться зеленим: будує
# тимчасові дерева з восьми випадків (забутий самотест, запуск під if: false,
# запуск у path: артефакту, замаскований || true, збіг імен, inline `- run:`,
# справжній запуск, порожній каталог) і вимагає відповіді на кожен.
set -eu

SELF=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)/$(basename -- "$0")
ROOT=${WSM_SELFTEST_ROOT:-$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)}
WORKFLOWS=.github/workflows
TESTS=kernel/tests

# Імена, які справді запускаються. Рядок запуску починається з шляху до
# двійкового файла (build/...), а не з компілятора; дефіс і підкреслення
# зводимо до одного вигляду, бо kernel-power.yml кличе
# `build/kernel/wsm-power-selftest`, а fpc-build.yml — `build/fpc/wsm_power_selftest`.
collect_executed() {
  for workflow in "$ROOT/$WORKFLOWS"/*.yml "$ROOT/$WORKFLOWS"/*.yaml; do
    [ -f "$workflow" ] || continue
    in_path=0
    path_indent=0
    masked=0
    while IFS= read -r line || [ -n "$line" ]; do
      indent=${line%%[! ]*}
      body=${line#"$indent"}

      # Блок `path:` перелічує файли для артефакту — це не запуск.
      if [ "$in_path" -eq 1 ]; then
        if [ "${#indent}" -gt "$path_indent" ]; then
          continue
        fi
        in_path=0
      fi
      case $body in
        path:*)
          in_path=1
          path_indent=${#indent}
          continue
          ;;
      esac

      # Новий елемент списку — новий крок: маска попереднього кроку не діє.
      case $body in
        '- '*) masked=0; body=${body#- } ;;
        '-') masked=0; body=''; continue ;;
      esac
      case $body in
        'if:'*false*|'if: false'*) masked=1; continue ;;
        'continue-on-error:'*true*) masked=1; continue ;;
        'run:'*) body=${body#run:} ;;
      esac

      # Замаскована відмова: крок зеленіє, навіть коли самотест упав.
      case $body in
        *'|| true'*|*'|| :'*) masked=1; continue ;;
      esac
      [ "$masked" -eq 0 ] || continue

      # Перший токен, що вказує на двійковий файл. Префікси на кшталт `env X=1`
      # чи `timeout 60` не заважають: шукаємо будь-який токен із build/.
      for word in $body; do
        case $word in
          build/*|./build/*)
            word=${word#./}
            printf '%s\n' "${word##*/}" | tr '-' '_'
            break
            ;;
        esac
      done
    done <"$workflow"
  done | sort -u
}

check_tree() {
  executed=$(collect_executed)

  failures=0
  total=0
  seen=''
  # Незібраний glob лишається літералом, тому беремо лише наявні файли.
  for source in "$ROOT/$TESTS"/*.lpr "$ROOT"/kernel/*_selftest.lpr; do
    [ -f "$source" ] || continue
    total=$((total + 1))
    relative=${source#"$ROOT"/}
    # `program` шукаємо лише на початку рядка: коментарі починаються з {, (* або //.
    name=$(sed -n 's/^[[:space:]]*[Pp][Rr][Oo][Gg][Rr][Aa][Mm][[:space:]][[:space:]]*\([A-Za-z_][A-Za-z0-9_]*\).*/\1/p' "$source" | head -1)
    if [ -z "$name" ]; then
      echo "KERNEL_SELFTEST_EXECUTED_FAIL: $relative не оголошує program" >&2
      failures=$((failures + 1))
      continue
    fi

    # Два самотести з одним ім'ям ділять один двійковий файл: рядок запуску
    # виконував би не той, що здається.
    case " $seen " in
      *" $name "*)
        echo "KERNEL_SELFTEST_EXECUTED_FAIL: $relative повторює ім'я $name — двійковий файл у build/fpc один" >&2
        failures=$((failures + 1))
        continue
        ;;
    esac
    seen="$seen $name"

    if printf '%s\n' "$executed" | grep -qx "$name"; then
      continue
    fi
    echo "KERNEL_SELFTEST_EXECUTED_FAIL: $relative ($name) ніде не виконується — збирається, а перевірки не біжать. Додайте крок із запуском build/fpc/$name." >&2
    failures=$((failures + 1))
  done

  if [ "$total" -eq 0 ]; then
    echo "KERNEL_SELFTEST_EXECUTED_FAIL: у $TESTS і kernel/ немає жодного самотесту" >&2
    return 1
  fi
  if [ "$failures" -ne 0 ]; then
    echo "KERNEL_SELFTEST_EXECUTED_FAIL: $failures з $total самотестів не виконуються" >&2
    return 1
  fi
  echo "KERNEL_SELFTEST_EXECUTED_PASS: $total самотестів ядра виконуються"
}

# --- самоперевірка -----------------------------------------------------------

fixture_tree() {
  rm -rf "$1"
  mkdir -p "$1/.github/workflows" "$1/kernel/tests"
  printf 'program wsm_orphan_selftest;\nbegin\nend.\n' >"$1/kernel/tests/wsm_orphan_selftest.lpr"
  printf 'name: fixture\njobs:\n  build:\n    steps:\n      - name: compile\n        run: fpc -FEbuild/fpc kernel/tests/wsm_orphan_selftest.lpr\n' \
    >"$1/.github/workflows/fixture.yml"
}

expect_reject() {
  label=$1
  tree=$2
  if WSM_SELFTEST_ROOT="$tree" sh "$SELF" >"$tree/log" 2>&1; then
    echo "KERNEL_SELFTEST_GUARD_SELFTEST_FAIL: сторож пропустив випадок «$label»" >&2
    return 1
  fi
  return 0
}

expect_accept() {
  label=$1
  tree=$2
  if ! WSM_SELFTEST_ROOT="$tree" sh "$SELF" >"$tree/log" 2>&1; then
    echo "KERNEL_SELFTEST_GUARD_SELFTEST_FAIL: сторож відмовив на справжньому випадку «$label»" >&2
    cat "$tree/log" >&2
    return 1
  fi
  return 0
}

selftest() {
  tmp=$(mktemp -d /tmp/wsm-kernel-selftest.XXXXXX)
  trap 'rm -rf "$tmp"' 0 HUP INT TERM
  tree="$tmp/tree"

  # 1. Самотест, якого ніхто не кличе: лише компіляція.
  fixture_tree "$tree"
  expect_reject 'лише компіляція' "$tree" || return 1
  grep -q 'wsm_orphan_selftest' "$tree/log" || {
    echo "KERNEL_SELFTEST_GUARD_SELFTEST_FAIL: відмова є, але не називає винуватий самотест" >&2
    return 1
  }

  # 2. Справжній запуск окремим рядком.
  printf '      - name: run\n        run: build/fpc/wsm_orphan_selftest\n' >>"$tree/.github/workflows/fixture.yml"
  expect_accept 'рядок запуску' "$tree" || return 1

  # 3. Запуск під if: false — крок не виконується, отже не доказ.
  fixture_tree "$tree"
  printf '      - name: run\n        if: false\n        run: build/fpc/wsm_orphan_selftest\n' >>"$tree/.github/workflows/fixture.yml"
  expect_reject 'if: false' "$tree" || return 1

  # 4. Запуск під continue-on-error: true.
  fixture_tree "$tree"
  printf '      - name: run\n        continue-on-error: true\n        run: build/fpc/wsm_orphan_selftest\n' >>"$tree/.github/workflows/fixture.yml"
  expect_reject 'continue-on-error' "$tree" || return 1

  # 5. Двійковий файл лише в path: артефакту — це не запуск.
  fixture_tree "$tree"
  printf '      - name: artifact\n        uses: actions/upload-artifact@x\n        with:\n          path: |\n            build/fpc/wsm_orphan_selftest\n' >>"$tree/.github/workflows/fixture.yml"
  expect_reject 'path: артефакту' "$tree" || return 1

  # 6. Замаскована відмова: || true.
  fixture_tree "$tree"
  printf '      - name: run\n        run: build/fpc/wsm_orphan_selftest || true\n' >>"$tree/.github/workflows/fixture.yml"
  expect_reject '|| true' "$tree" || return 1

  # 7. Збіг імен: другий самотест із тим самим program.
  fixture_tree "$tree"
  printf '      - name: run\n        run: build/fpc/wsm_orphan_selftest\n' >>"$tree/.github/workflows/fixture.yml"
  printf 'program wsm_orphan_selftest;\nbegin\nend.\n' >"$tree/kernel/tests/wsm_twin_selftest.lpr"
  expect_reject 'збіг імен' "$tree" || return 1

  # 8. Inline-форма списку: `- run: build/...` — справжній запуск.
  fixture_tree "$tree"
  printf '      - run: build/fpc/wsm_orphan_selftest\n' >>"$tree/.github/workflows/fixture.yml"
  expect_accept 'inline - run:' "$tree" || return 1

  # 9. Порожній каталог самотестів.
  fixture_tree "$tree"
  rm -f "$tree/kernel/tests/wsm_orphan_selftest.lpr"
  expect_reject 'порожній каталог' "$tree" || return 1

  echo "KERNEL_SELFTEST_GUARD_SELFTEST=PASS: 9 випадків"
}

case ${1:-} in
  --selftest) selftest ;;
  '') check_tree ;;
  *) echo "вжиток: $0 [--selftest]" >&2; exit 2 ;;
esac
