#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# SPDX-FileCopyrightText: 2026 Vyshnia authors
#
# Тест, якого ніхто не кличе, не доводить нічого — і `tests/` цього не виняток.
#
# Три сторожі в дереві вже тримають досяжність своїх ділянок:
#   tests/make-selftest-executed.sh  — цілі *-selftest у Makefile;
#   tests/ui-selftest-referenced.sh  — ui/tests/*.lpr;
#   tests/check-scripts-referenced.sh — scripts/check-*.sh.
# Сама тека `tests/` лишалася поза ними: новий `tests/test-*.sh`, якого ніхто
# не кличе, компілюється, лежить і мовчить. Історія цього дерева така сама:
# двадцять чотири самотести `ui`, дев'ять цілей `*-selftest`, `check-os-layer` і
# `check-github-action-pins` жили саме так.
#
# Правило: кожен `tests/*.sh` досяжний із CI одним із трьох шляхів, і жодного
# четвертого:
#   1. ім'я файла стоїть у рядку `run:` якогось workflow;
#   2. ім'я стоїть у рецепті цілі Makefile, яку workflow кличе (сама ціль може
#      бути досяжною й через іншу ціль: `check-os-layer: $(MAKE) -C ui …`);
#   3. файл кличе інший файл, який уже досяжний (тест-довідник, спільний читач
#      на кшталт tests/komora-ref-reader.sh).
#
# Лише shell, sed, grep, sort і cut: політика межі шару забороняє додавати в
# запускачі виконання сторонніх текстових процесорів, тож розбір Makefile
# зроблено самим sh.
#
# ЧОГО СТОРОЖ НЕ ДОВОДИТЬ (свідомо, щоб не було ілюзії):
#   - що крок справді завершився успіхом — це доводять самі кроки в CI;
#   - що згадка є викликом: `echo tests/test-x.sh` у досяжному тесті теж
#     зарахується. Сторож піднімає ціну забуття, а не робить його неможливим;
#   - що крок не замаскований зовсім: маскування робить спільна
#     tests/lib/workflow-run-lines.sh, і з #3147 вона збирає крок у блок, тож
#     `if: false` / `continue-on-error: true` діють незалежно від порядку
#     ключів. Випадок 11 у --selftest тримає цю поведінку;
#   - що workflow узагалі запускається на PR: крок у workflow лише з
#     `workflow_dispatch` теж зарахується;
#   - каталог у збігу не розрізняється: `ui/tests/test-x.sh` зарахує
#     `tests/test-x.sh`. Двійників імен у дереві немає, але це припущення;
#   - передумови цілі (`check: check-alpha`) не обходяться, `include` у
#     Makefile не розбирається, MAKEFILES задано явно;
#   - підтеки `tests/` (напр. tests/lib) не бачаться: це бібліотеки, не тести;
#   - `WSM_SELFTEST_ROOT` перекриває корінь без перевірки — так само, як у
#     сусідніх сторожів; це важіль для --selftest, а не для `make check`.
#
# Борг живе в tests/tests-unwired.txt: `<файл> — <причина>`. Запис робить
# прогалину видимою, але не робить її виконаною: це не дозвіл, а названа
# причина. Застарілий запис (файла немає або його вже кличуть) — провал, тобто
# реєстр тримає в обидва боки: і від забутого тесту, і від забутого боргу.
# Сьогодні реєстр порожній, і це стан, якого тримаємо.
#
# --selftest доводить, що сторож відмовляє: будує тимчасові дерева й вимагає
# відмови на кожному з дванадцяти випадків, зокрема на цілі Makefile, яку не
# кличе жоден workflow, на кроці під `|| true`, на ключі маскування після
# `run:` і на імені, що є хвостом іншого.
set -eu

SELF=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)/$(basename -- "$0")
SELF_REL=$(basename -- "$0")
ROOT=${WSM_SELFTEST_ROOT:-$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)}
BASELINE=tests/tests-unwired.txt
MAKEFILES="Makefile ui/Makefile tools/pascal/Makefile"
TAB=$(printf '\t')

. "$(dirname "$0")/lib/workflow-run-lines.sh"

# Слово з межами з обох боків: `test-os-boundary.sh` не має збігатися з хвостом
# іншого імені й не має ловитися всередині `my-test-os-boundary.sh`.
word_in() {
  _word=$1
  _haystack=$2
  _re=$(printf '%s' "$_word" | sed 's/\./\\./g')
  printf '%s\n' "$_haystack" |
    grep -qE "(^|[^A-Za-z0-9_.-])${_re}([^A-Za-z0-9_.-]|\$)"
}

# Усі цілі з усіх Makefile-ів разом із їхніми рецептами: "<ціль><TAB><рядок>".
# Правило може оголошувати кілька цілей одразу (`a b: deps`), тому ліву частину
# розбираємо по словах. Рядок без двокрапки чи коментар закривають ціль, тож
# рецепт не приписується сусідньому правилу.
make_pairs() {
  _out=$1
  : >"$_out"
  for _makefile in $MAKEFILES; do
    [ -f "$ROOT/$_makefile" ] || continue
    _cur=""
    while IFS= read -r _line || [ -n "$_line" ]; do
      case $_line in
        '')
          _cur=""
          continue
          ;;
        '#'*)
          # Коментар make ігнорує: ціль лишається відкритою для рецепта.
          continue
          ;;
        "$TAB"*)
          [ -n "$_cur" ] || continue
          _body=$(printf '%s' "$_line" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')
          [ -n "$_body" ] || continue
          # Закоментована команда в рецепті — не виклик (та сама межа, що в body_of).
          case $_body in
            '#'*) continue ;;
          esac
          for _t in $_cur; do
            case $_t in
              ''|*[!A-Za-z0-9_.-]*) continue ;;
            esac
            printf '%s%s%s\n' "$_t" "$TAB" "$_body" >>"$_out"
          done
          continue
          ;;
      esac
      case $_line in
        *:*)
          _head=${_line%%:*}
          case $_head in
            ''|*'='*) _cur="" ;;
            *) _cur=$_head ;;
          esac
          ;;
        *) _cur="" ;;
      esac
    done <"$ROOT/$_makefile"
  done
}

# Тіло рецепта однієї цілі. Ріжемо по першій табуляції, а не по полях: у
# рецепті трапляються власні табуляції. Читаємо файл не самим sh: на дереві з
# трьох Makefile-ів цикл `read` по тисячах рядків робив сторож хвилинним.
recipe_of() {
  [ -f "$1" ] || return 0
  _re=$(printf '%s' "$2" | sed 's/\./\\./g')
  grep -E "^${_re}${TAB}" "$1" | cut -f2- || true
}

# Цілі, які справді кличе якийсь workflow, разом із цілями, досяжними через
# рецепт уже досяжної цілі (`check-os-layer: $(MAKE) -C ui check-os-layer`).
wired_targets() {
  _pairs=$1
  _runlines=$2
  _all=$(cut -f1 "$_pairs" | sort -u)
  _wired=""
  _changed=1
  while [ "$_changed" -eq 1 ]; do
    _changed=0
    # Тіла рецептів досяжних цілей рахуємо раз на прохід, а не раз на ціль:
    # інакше кожна ціль перечитує рецепти всіх інших.
    _text=$(wired_recipe_text "$_pairs" "$_wired")
    for _target in $_all; do
      case " $_wired " in
        *" $_target "*) continue ;;
      esac
      if word_in "$_target" "$_runlines" || word_in "$_target" "$_text"; then
        _wired="$_wired $_target"
        _changed=1
      fi
    done
  done
  printf '%s\n' $_wired
}

# Тіла рецептів досяжних цілей одним текстом.
wired_recipe_text() {
  _pairs=$1
  _wired=$2
  for _target in $_wired; do
    recipe_of "$_pairs" "$_target"
  done
}

entry_scripts() {
  (
    cd "$ROOT" || exit 1
    ls tests/*.sh 2>/dev/null || true
  ) | sort -u
}

# Тіло файла без рядків-коментарів: згадка імені в коментарі — не виклик.
body_of() {
  [ -f "$ROOT/$1" ] || return 0
  sed -e 's/^[[:space:]]*#.*$//' "$ROOT/$1"
}

baseline_entries() {
  [ -f "$ROOT/$BASELINE" ] || return 0
  sed -e 's/[[:space:]]*#.*$//' -e 's/[[:space:]]*$//' "$ROOT/$BASELINE" |
    grep -E '^[A-Za-z0-9_./-]+\.sh([[:space:]]|$)' |
    sed -n 's/^\([A-Za-z0-9_./-]*\.sh\).*/\1/p' | sort -u || true
}

check_tree() {
  tmp=$(mktemp -d /tmp/wsm-tests-reachable-tree.XXXXXX)
  trap 'rm -rf "$tmp"' 0 HUP INT TERM
  pairs="$tmp/pairs"
  make_pairs "$pairs"

  runlines=$(wsm_run_lines "$ROOT")
  wired=$(wired_targets "$pairs" "$runlines")
  recipe_text=$(wired_recipe_text "$pairs" "$wired")
  entries=$(entry_scripts)
  debt=$(baseline_entries)

  if [ -z "$entries" ]; then
    echo "TESTS_REACHABLE_FAIL: у дереві немає жодного tests/*.sh" >&2
    return 1
  fi

  # Замикання досяжності: сідаємо з рядків `run:` і рецептів досяжних цілей,
  # далі додаємо файли, які кличе вже досяжний файл, доки є що додавати.
  # Власне тіло не читаємо: у --selftest записані імена фікстур, і сторож не
  # має права робити досяжним файл, чиє ім'я просто стоїть у його тексті.
  reachable=""
  for _script in $entries; do
    _base=$(basename "$_script")
    if word_in "$_base" "$runlines" || word_in "$_base" "$recipe_text"; then
      reachable=$(printf '%s\n%s' "$reachable" "$_script")
    fi
  done
  changed=1
  while [ "$changed" -eq 1 ]; do
    changed=0
    for _script in $entries; do
      printf '%s\n' "$reachable" | grep -qxF "$_script" && continue
      [ "$_script" = "tests/$SELF_REL" ] && continue
      _base=$(basename "$_script")
      for _from in $reachable; do
        [ "$_from" = "tests/$SELF_REL" ] && continue
        if word_in "$_base" "$(body_of "$_from")"; then
          reachable=$(printf '%s\n%s' "$reachable" "$_script")
          changed=1
          break
        fi
      done
    done
  done

  failures=0
  total=0
  for _script in $entries; do
    total=$((total + 1))
    if printf '%s\n' "$reachable" | grep -qxF "$_script"; then
      continue
    fi
    if printf '%s\n' "$debt" | grep -qxF "$_script"; then
      continue
    fi
    echo "TESTS_REACHABLE_FAIL: $_script не кличе жоден workflow ні прямо, ні через ціль, ні через інший досяжний тест — додайте крок у workflow або рядок у $BASELINE з причиною." >&2
    failures=$((failures + 1))
  done

  # Борг має бути справжнім: файл існує й досі недосяжний.
  for _script in $debt; do
    if [ ! -f "$ROOT/$_script" ]; then
      echo "TESTS_REACHABLE_FAIL: $BASELINE згадує $_script, якого вже немає — приберіть рядок." >&2
      failures=$((failures + 1))
      continue
    fi
    if printf '%s\n' "$reachable" | grep -qxF "$_script"; then
      echo "TESTS_REACHABLE_FAIL: $BASELINE згадує $_script, який уже досяжний із CI — приберіть рядок, борг закрито." >&2
      failures=$((failures + 1))
    fi
  done

  if [ "$failures" -ne 0 ]; then
    echo "TESTS_REACHABLE_FAIL: $failures зауваг на $total тестів" >&2
    return 1
  fi
  echo "TESTS_REACHABLE_PASS: $total тестів у tests/, недосяжних із CI поза боргом немає (у боргу $(printf '%s\n' "$debt" | grep -c . || true))"
}

# --- самоперевірка -----------------------------------------------------------

fixture_tree() {
  rm -rf "$1"
  mkdir -p "$1/.github/workflows" "$1/tests/lib" "$1/ui"
  cp "$(dirname "$SELF")/lib/workflow-run-lines.sh" "$1/tests/lib/"
  printf '#!/bin/sh\nexit 0\n' >"$1/tests/test-wired.sh"
  printf '#!/bin/sh\nexit 0\n' >"$1/tests/test-orphan.sh"
  printf '#!/bin/sh\nsh tests/test-helper.sh\nsh tests/test-via.sh\n' >"$1/tests/test-indirect.sh"
  printf '#!/bin/sh\nexit 0\n' >"$1/tests/test-helper.sh"
  printf '#!/bin/sh\nexit 0\n' >"$1/tests/test-via.sh"
  printf '#!/bin/sh\nexit 0\n' >"$1/tests/test-by-target.sh"
  printf 'check-wired:\n\t# коментар між ціллю й рецептом\n\tsh tests/test-by-target.sh\n\ncheck-unwired:\n\tsh tests/test-nowhere.sh\n' \
    >"$1/Makefile"
  printf '#!/bin/sh\nexit 0\n' >"$1/tests/test-nowhere.sh"
  printf 'name: fixture\njobs:\n  guard:\n    steps:\n      - run: bash tests/test-wired.sh\n      - run: sh tests/test-indirect.sh\n      - run: make check-wired\n' \
    >"$1/.github/workflows/fixture.yml"
  printf '# борг\n' >"$1/$BASELINE"
}

# Шум, який інакше валив би дерево, щоб перевіряти саме одну відмову.
# tests/test-orphan.sh (ніде не кличеться) і tests/test-nowhere.sh (ціль
# check-unwired не кличе жоден workflow). tests/test-helper.sh у борг НЕ йде:
# його кличе і test-indirect.sh, і ціль check-wired.
debt_for_noise() {
  printf 'tests/test-orphan.sh — шум\ntests/test-nowhere.sh — шум\n' >>"$1/$BASELINE"
}

expect_reject() {
  if WSM_SELFTEST_ROOT="$2" sh "$SELF" >"$2/log" 2>&1; then
    echo "TESTS_REACHABLE_GUARD_SELFTEST_FAIL: сторож пропустив випадок «$1»" >&2
    return 1
  fi
  return 0
}

expect_accept() {
  if ! WSM_SELFTEST_ROOT="$2" sh "$SELF" >"$2/log" 2>&1; then
    echo "TESTS_REACHABLE_GUARD_SELFTEST_FAIL: сторож відмовив на справжньому випадку «$1»" >&2
    cat "$2/log" >&2
    return 1
  fi
  return 0
}

expect_names() {
  grep -q "$2" "$1/log" || {
    echo "TESTS_REACHABLE_GUARD_SELFTEST_FAIL: відмова не називає $2" >&2
    cat "$1/log" >&2
    return 1
  }
}

selftest() {
  tmp=$(mktemp -d /tmp/wsm-tests-reachable.XXXXXX)
  trap 'rm -rf "$tmp"' 0 HUP INT TERM
  tree="$tmp/tree"
  wf="$tree/.github/workflows/fixture.yml"

  # 1. Забутий тест, якого немає ні в боргу, ні в жодному рядку `run:`.
  fixture_tree "$tree"
  expect_reject 'забутий тест' "$tree" || return 1
  expect_names "$tree" 'tests/test-orphan.sh' || return 1

  # 2. Той самий тест, записаний у борг з причиною.
  debt_for_noise "$tree"
  expect_accept 'борг покриває забуте' "$tree" || return 1

  # 3. Борг на файл, якого вже немає.
  fixture_tree "$tree"
  debt_for_noise "$tree"
  printf 'tests/test-gone.sh — шум\n' >>"$tree/$BASELINE"
  expect_reject 'борг на неіснуючий файл' "$tree" || return 1
  expect_names "$tree" 'tests/test-gone.sh' || return 1

  # 4. Борг на файл, який уже досяжний: реєстр мусить коротшати.
  fixture_tree "$tree"
  debt_for_noise "$tree"
  printf 'tests/test-wired.sh — шум\n' >>"$tree/$BASELINE"
  expect_reject 'застарілий борг' "$tree" || return 1
  expect_names "$tree" 'борг закрито' || return 1

  # 5. Ціль Makefile, яку кличе workflow, справді робить тест досяжним.
  #    tests/test-by-target.sh не згаданий ні в жодному рядку `run:`, ні в
  #    тілі іншого тесту — лише в рецепті цілі check-wired. Якщо розбір
  #    Makefile зламається, цей випадок почервоніє першим.
  fixture_tree "$tree"
  debt_for_noise "$tree"
  printf 'tests/test-by-target.sh — шум\n' >>"$tree/$BASELINE"
  expect_reject 'ціль make робить тест досяжним' "$tree" || return 1
  expect_names "$tree" 'борг закрито' || return 1

  # 6. Ціль Makefile, якої не кличе жоден workflow, — не досяжність.
  fixture_tree "$tree"
  printf 'tests/test-orphan.sh — шум\n' >>"$tree/$BASELINE"
  expect_reject 'ціль make без workflow' "$tree" || return 1
  expect_names "$tree" 'tests/test-nowhere.sh' || return 1

  # 7. Досяжність через інший досяжний тест: tests/test-via.sh не згаданий ні в
  #    workflow, ні в Makefile — його кличе лише tests/test-indirect.sh.
  fixture_tree "$tree"
  debt_for_noise "$tree"
  printf 'tests/test-via.sh — шум\n' >>"$tree/$BASELINE"
  expect_reject 'транзитивна досяжність' "$tree" || return 1
  expect_names "$tree" 'борг закрито' || return 1

  # 8. Згадка в коментарі workflow — не виклик.
  fixture_tree "$tree"
  debt_for_noise "$tree"
  printf '      # колись тут буде bash tests/test-orphan.sh\n' >>"$wf"
  expect_accept 'коментар у workflow не додає досяжності' "$tree" || return 1

  # 9. Команда, замаскована || true, — не виклик.
  fixture_tree "$tree"
  debt_for_noise "$tree"
  printf '      - run: bash tests/test-orphan.sh || true\n' >>"$wf"
  expect_accept '|| true не додає досяжності' "$tree" || return 1

  # 10. Хвіст іншого імені — не збіг.
  fixture_tree "$tree"
  debt_for_noise "$tree"
  printf '      - run: bash my-test-orphan.sh\n' >>"$wf"
  expect_accept 'хвіст імені не додає досяжності' "$tree" || return 1

  # 11. Ключ маскування ПІСЛЯ `run:` — теж вимкнений крок. Поведінку тримає
  #     спільна tests/lib/workflow-run-lines.sh (з #3147 вона збирає крок у
  #     блок), і сторож не має права зарахувати такий крок виконаним.
  fixture_tree "$tree"
  debt_for_noise "$tree"
  printf '      - run: bash tests/test-orphan.sh\n        continue-on-error: true\n' >>"$wf"
  expect_accept 'continue-on-error після run:' "$tree" || return 1
  fixture_tree "$tree"
  debt_for_noise "$tree"
  printf '      - run: bash tests/test-orphan.sh\n        if: false\n' >>"$wf"
  expect_accept 'if: false після run:' "$tree" || return 1

  # 12. Вкладена ціль: workflow кличе `make top`, рецепт top кличе
  #     `$(MAKE) -C ui check-nested`, а вже той — тест. Саме на цьому в дереві
  #     тримаються check-kernel-clock, check-apt-sources, check-branch-freshness
  #     і check-narinfo. Перша редакція мала тут мертвий код: `word_in`
  #     перезаписував змінну з тілами рецептів, і вкладена ціль не знаходилась.
  fixture_tree "$tree"
  debt_for_noise "$tree"
  printf '#!/bin/sh\nexit 0\n' >"$tree/tests/test-nested.sh"
  printf 'top:\n\t$(MAKE) -C ui check-nested\n' >"$tree/Makefile"
  printf 'check-nested:\n\tsh tests/test-nested.sh\n' >"$tree/ui/Makefile"
  printf '      - run: make top\n' >>"$wf"
  printf 'tests/test-nested.sh — шум\n' >>"$tree/$BASELINE"
  expect_reject 'вкладена ціль через make -C' "$tree" || return 1
  expect_names "$tree" 'борг закрито' || return 1

  echo "TESTS_REACHABLE_GUARD_SELFTEST_PASS: 12 випадків"
}

case "${1:-}" in
  --selftest) selftest ;;
  "") check_tree ;;
  *)
    echo "usage: $0 [--selftest]" >&2
    exit 2
    ;;
esac
