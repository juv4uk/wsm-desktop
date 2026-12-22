#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# SPDX-FileCopyrightText: 2026 Vyshnia authors
#
# Перевірка, яку обіцяє CONTRIBUTING.md, але якої не було: реєстрація перевірок.
#
# CONTRIBUTING.md каже: «`make check` доводить, що тести існують і що unittest
# їх збирає (`check-test-registration`)». Цілі `check-test-registration` у
# Makefile не було рецепта взагалі: `.PHONY` її оголошував, рецепта не було,
# `make check-test-registration` відповідав «Nothing to be done» і виходив з
# нулем. Оголошена перевірка без рецепта не доводить нічого.
#
# Правило цього сторожа просте: кожен `tests/*.sh` і `scripts/check-*.sh`
# досяжний із CI. Досяжний означає один із трьох шляхів, і жодного четвертого:
#   1. ім'я файла стоїть у рядку `run:` якогось workflow;
#   2. ім'я файла стоїть у рецепті цілі Makefile, яку кличе рядок `run:`
#      (сама ціль може бути досяжною й через іншу ціль: `$(MAKE) -C ui …`);
#   3. файл кличе інший файл, який уже досяжний (тест-довідник, спільний читач).
#
# Лише shell, sed, grep і sort: політика межі шару забороняє додавати в
# запускачі виконання сторонніх текстових процесорів, тож розбір Makefile
# зроблено самим sh.
#
# ЧОГО СТОРОЖ НЕ ДОВОДИТЬ (свідомо, щоб не було ілюзії):
#   - що крок справді завершився успіхом — це доводять самі кроки в CI;
#   - що згадка є викликом: `echo tests/test-x.sh` у досяжному тесті теж
#     зарахується. Сторож піднімає ціну забуття, а не робить його неможливим;
#   - що крок не замаскований: tests/lib/workflow-run-lines.sh маскує крок
#     лише тоді, коли `if: false` або `continue-on-error: true` стоять ПЕРЕД
#     `run:`; ключ після `run:` він не бачить. Це межа спільної бібліотеки
#     (вона ж обслуговує tests/make-selftest-executed.sh), а не цього сторожа;
#   - що workflow узагалі запускається на PR: крок у workflow лише з
#     `workflow_dispatch` теж зарахується;
#   - каталог у збігу не розрізняється: `ui/tests/test-x.sh` зарахує
#     `tests/test-x.sh`. Іменників-двійників у дереві немає, але це припущення;
#   - передумови цілі (`check: check-alpha`) не обходяться: ціль із самими
#     лише передумовами рецепта не має, тож `run: make check` не зробить
#     `check-alpha` досяжною. Це свідома межа: `make check` у CI не кличуть, і
#     якщо почнуть — сторож треба навчити передумов, а не обходити його;
#   - `include` у Makefile не розбирається; MAKEFILES задано явно.
#
# Борг живе в tests/checks-reachable-from-ci-unwired.txt: `<файл> — <причина>`.
# Запис робить прогалину видимою, але не робить її виконаною. Застарілий запис
# (файла немає або його вже кличуть) — теж провал: реєстр може лише коротшати.
#
# --selftest доводить, що сторож відмовляє: будує тимчасові дерева й вимагає
# відмови на кожному з тринадцяти випадків, зокрема на цілі Makefile, яку не
# кличе жоден workflow, на кроці під `|| true` і на імені, що є хвостом іншого.
set -eu

SELF=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)/$(basename -- "$0")
SELF_REL=$(basename -- "$0")
ROOT=${WSM_SELFTEST_ROOT:-$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)}
BASELINE=tests/checks-reachable-from-ci-unwired.txt
MAKEFILES="Makefile ui/Makefile tools/pascal/Makefile"
TAB=$(printf '\t')

. "$(dirname "$0")/lib/workflow-run-lines.sh"

# Слово з межами з обох боків: `check-domain-tables.sh` не має збігатися з
# хвостом іншого імені й не має ловитися всередині `my-check-domain-tables.sh`.
word_in() {
  _word=$1
  _text=$2
  _re=$(printf '%s' "$_word" | sed 's/\./\\./g')
  printf '%s\n' "$_text" |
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
        ''|'#'*)
          _cur=""
          continue
          ;;
        "$TAB"*)
          [ -n "$_cur" ] || continue
          _body=$(printf '%s' "$_line" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')
          [ -n "$_body" ] || continue
          # Команда в рецепті, закоментована, — не виклик (та сама межа, що в body_of).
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
# рецепті трапляються власні табуляції.
recipe_of() {
  [ -f "$1" ] || return 0
  while IFS=$TAB read -r _t _b; do
    if [ "$_t" = "$2" ]; then printf '%s\n' "$_b"; fi
  done <"$1"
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
    for _target in $_all; do
      case " $_wired " in
        *" $_target "*) continue ;;
      esac
      _hit=0
      if word_in "$_target" "$_runlines"; then
        _hit=1
      else
        for _other in $_wired; do
          if word_in "$_target" "$(recipe_of "$_pairs" "$_other")"; then
            _hit=1
            break
          fi
        done
      fi
      if [ "$_hit" -eq 1 ]; then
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
    ls scripts/check-*.sh 2>/dev/null || true
  ) | sort -u
}

# Тіло файла без рядків-коментарів: згадка імені в коментарі — не виклик.
# Це не педантизм: перша версія цього сторожа вважала досяжним
# scripts/check-domain-tables.sh лише тому, що його ім'я стояло в прикладі
# виклику всередині власного коментаря — тобто сторож обманювався власним
# описом (та сама діра, що в tests/ui-selftest-referenced.sh).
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
  tmp=$(mktemp -d /tmp/wsm-checks-reachable-tree.XXXXXX)
  trap 'rm -rf "$tmp"' 0 HUP INT TERM
  pairs="$tmp/pairs"
  make_pairs "$pairs"

  runlines=$(wsm_run_lines "$ROOT")
  wired=$(wired_targets "$pairs" "$runlines")
  recipe_text=$(wired_recipe_text "$pairs" "$wired")
  entries=$(entry_scripts)
  debt=$(baseline_entries)

  if [ -z "$entries" ]; then
    echo "CHECKS_REACHABLE_FAIL: у дереві немає жодного tests/*.sh чи scripts/check-*.sh" >&2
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
      printf '%s\n' "$reachable" | grep -qx "$_script" && continue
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
    if printf '%s\n' "$reachable" | grep -qx "$_script"; then
      continue
    fi
    if printf '%s\n' "$debt" | grep -qx "$_script"; then
      continue
    fi
    echo "CHECKS_REACHABLE_FAIL: $_script не кличе жоден workflow ні прямо, ні через ціль, ні через інший досяжний тест — додайте крок у workflow або рядок у $BASELINE з причиною." >&2
    failures=$((failures + 1))
  done

  # Борг має бути справжнім: файл існує й досі недосяжний.
  for _script in $debt; do
    if [ ! -f "$ROOT/$_script" ]; then
      echo "CHECKS_REACHABLE_FAIL: $BASELINE згадує $_script, якого вже немає — приберіть рядок." >&2
      failures=$((failures + 1))
      continue
    fi
    if printf '%s\n' "$reachable" | grep -qx "$_script"; then
      echo "CHECKS_REACHABLE_FAIL: $BASELINE згадує $_script, який уже досяжний із CI — приберіть рядок, борг закрито." >&2
      failures=$((failures + 1))
    fi
  done

  if [ "$failures" -ne 0 ]; then
    echo "CHECKS_REACHABLE_FAIL: $failures зауваг на $total перевірок" >&2
    return 1
  fi
  echo "CHECKS_REACHABLE_PASS: $total перевірок, недосяжних із CI поза боргом немає (у боргу $(printf '%s\n' "$debt" | grep -c . || true))"
}

# --- самоперевірка -----------------------------------------------------------

fixture_tree() {
  rm -rf "$1"
  mkdir -p "$1/.github/workflows" "$1/tests/lib" "$1/scripts" "$1/ui"
  cp "$(dirname "$SELF")/lib/workflow-run-lines.sh" "$1/tests/lib/"
  printf '#!/bin/sh\nexit 0\n' >"$1/tests/test-wired.sh"
  printf '#!/bin/sh\nexit 0\n' >"$1/tests/test-orphan.sh"
  printf '#!/bin/sh\nsh tests/test-helper.sh\n' >"$1/tests/test-indirect.sh"
  printf '#!/bin/sh\nexit 0\n' >"$1/tests/test-helper.sh"
  printf '#!/bin/sh\nexit 0\n' >"$1/scripts/check-orphan.sh"
  printf '#!/bin/sh\nexit 0\n' >"$1/scripts/check-nowhere.sh"
  printf 'check-wired:\n\tsh scripts/check-orphan.sh\n\ncheck-unwired:\n\tsh scripts/check-nowhere.sh\n' \
    >"$1/Makefile"
  printf 'name: fixture\njobs:\n  guard:\n    steps:\n      - run: bash tests/test-wired.sh\n      - run: sh tests/test-indirect.sh\n      - run: make check-wired\n' \
    >"$1/.github/workflows/fixture.yml"
  printf '# борг\n' >"$1/$BASELINE"
}

# Шум, який інакше валив би дерево, щоб перевіряти саме одну відмову.
# У борг ідуть лише справді недосяжні файли: tests/test-orphan.sh і
# scripts/check-nowhere.sh (ціль check-unwired не кличе жоден workflow).
# scripts/check-orphan.sh у борг НЕ йде: його кличе ціль check-wired, а борг на
# досяжний файл — сам по собі провал.
debt_for_noise() {
  printf 'tests/test-orphan.sh — шум\nscripts/check-nowhere.sh — шум\n' \
    >>"$1/$BASELINE"
}

expect_reject() {
  if WSM_SELFTEST_ROOT="$2" sh "$SELF" >"$2/log" 2>&1; then
    echo "CHECKS_REACHABLE_GUARD_SELFTEST_FAIL: сторож пропустив випадок «$1»" >&2
    return 1
  fi
  return 0
}

expect_accept() {
  if ! WSM_SELFTEST_ROOT="$2" sh "$SELF" >"$2/log" 2>&1; then
    echo "CHECKS_REACHABLE_GUARD_SELFTEST_FAIL: сторож відмовив на справжньому випадку «$1»" >&2
    cat "$2/log" >&2
    return 1
  fi
  return 0
}

expect_names() {
  grep -q "$2" "$1/log" || {
    echo "CHECKS_REACHABLE_GUARD_SELFTEST_FAIL: відмова не називає $2" >&2
    cat "$1/log" >&2
    return 1
  }
}

selftest() {
  tmp=$(mktemp -d /tmp/wsm-checks-reachable.XXXXXX)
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

  # 5. Досяжність через ціль Makefile, яку кличе workflow: check-wired кличе
  #    scripts/check-orphan.sh, тож борг на нього був би застарілим — це
  #    перевіряє випадок 4. Тут перевіряємо протилежне: ціль справді працює.
  fixture_tree "$tree"
  debt_for_noise "$tree"
  printf 'scripts/check-orphan.sh — шум\n' >>"$tree/$BASELINE"
  expect_reject 'ціль make робить скрипт досяжним' "$tree" || return 1
  expect_names "$tree" 'борг закрито' || return 1

  # 6. Ціль Makefile, якої не кличе жоден workflow, — не досяжність.
  fixture_tree "$tree"
  printf 'tests/test-orphan.sh — шум\n' >>"$tree/$BASELINE"
  expect_reject 'ціль make без workflow' "$tree" || return 1
  expect_names "$tree" 'scripts/check-nowhere.sh' || return 1

  # 7. Досяжність через інший досяжний тест.
  fixture_tree "$tree"
  debt_for_noise "$tree"
  printf 'tests/test-helper.sh — шум\n' >>"$tree/$BASELINE"
  expect_reject 'борг на файл, досяжний транзитивно' "$tree" || return 1
  expect_names "$tree" 'tests/test-helper.sh' || return 1

  # 8. Згадка в коментарі workflow — не виклик.
  fixture_tree "$tree"
  debt_for_noise "$tree"
  printf '      # колись тут буде bash tests/test-orphan.sh\n' >>"$wf"
  expect_accept 'коментар у workflow не додає досяжності' "$tree" || return 1

  # 9. Крок під if: false — не виклик.
  fixture_tree "$tree"
  debt_for_noise "$tree"
  printf '      - if: false\n        run: bash tests/test-orphan.sh\n' >>"$wf"
  expect_accept 'if: false не додає досяжності' "$tree" || return 1

  # 10. Команда, замаскована || true, — не виклик.
  fixture_tree "$tree"
  debt_for_noise "$tree"
  printf '      - run: bash tests/test-orphan.sh || true\n' >>"$wf"
  expect_accept '|| true не додає досяжності' "$tree" || return 1

  # 11. Згадка в коментарі скрипта — не виклик.
  #     Ціль check-wired лишається досяжною, але кличе скрипт лише в коментарі;
  #     scripts/check-orphan.sh у борг не записаний, тож мусить упасти.
  fixture_tree "$tree"
  debt_for_noise "$tree"
  printf '# колись тут буде sh scripts/check-orphan.sh\n' >>"$tree/tests/test-wired.sh"
  printf 'check-wired:\n\t# sh scripts/check-orphan.sh\n' >"$tree/Makefile"
  expect_reject 'згадка в коментарі скрипта' "$tree" || return 1
  expect_names "$tree" 'scripts/check-orphan.sh' || return 1

  # 12. Хвіст іншого імені — не збіг: my-test-orphan.sh не робить досяжним
  #     tests/test-orphan.sh.
  fixture_tree "$tree"
  debt_for_noise "$tree"
  printf '      - run: bash my-test-orphan.sh\n' >>"$wf"
  printf '      - run: bash pre-test-orphan.sh\n' >>"$wf"
  expect_accept 'хвіст імені не додає досяжності' "$tree" || return 1

  # 13. Досяжність через ціль Makefile, яку кличе інша досяжна ціль
  #     (`$(MAKE) -C ui …`). Саме на цьому в дереві тримаються check-os-layer,
  #     check-kernel-path, check-narinfo і check-wasi-imports.
  fixture_tree "$tree"
  debt_for_noise "$tree"
  printf 'top:\n\t$(MAKE) -C ui check-nested\n' >"$tree/Makefile"
  printf 'check-nested:\n\tsh scripts/check-nested.sh\n' >"$tree/ui/Makefile"
  printf '#!/bin/sh\nexit 0\n' >"$tree/scripts/check-nested.sh"
  printf '      - run: make top\n' >>"$wf"
  printf 'scripts/check-nested.sh — шум\n' >>"$tree/$BASELINE"
  expect_reject 'досяжність через вкладену ціль' "$tree" || return 1
  expect_names "$tree" 'борг закрито' || return 1

  echo "CHECKS_REACHABLE_GUARD_SELFTEST_PASS: 13 випадків"
}

case "${1:-}" in
  --selftest) selftest ;;
  "") check_tree ;;
  *)
    echo "usage: $0 [--selftest]" >&2
    exit 2
    ;;
esac
