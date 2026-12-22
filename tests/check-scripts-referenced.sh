#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# SPDX-FileCopyrightText: 2026 Vyshnia authors
#
# Сторож, якого ніхто не кличе, не доводить нічого.
#
# Це та сама хвороба, що й у tests/make-selftest-executed.sh, лише на рівень
# вище: `scripts/check-*.sh` — готові перевірки, і кожна з них або біжить із
# workflow, або не існує для CI. Приклад із дерева: `check-pascal-comment-nesting.sh`
# роками лежав червоним і ніхто цього не бачив, бо жоден workflow його не кликав.
#
# Правило: кожен `scripts/check-*.sh` має бути досяжним із CI — прямо з рядка
# `run:`, через ціль Makefile, яку кличе workflow, або через інший досяжний
# скрипт/тест (транзитивно). Інакше він мусить бути в
# tests/check-scripts-unwired.txt із причиною. Список — це борг, а не дозвіл:
# застарілий запис (сторож уже біжить або його вже немає) теж провал.
#
# Згадка в коментарі, у `paths:`, у `name:` кроку чи в замаскованому кроці
# викликом не вважається: розбір workflow — tests/lib/workflow-run-lines.sh.
#
# Вжиток:
#   tests/check-scripts-referenced.sh            перевірити дерево
#   tests/check-scripts-referenced.sh --selftest довести, що сторож відмовляє
set -eu
LC_ALL=C; export LC_ALL

SELF=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)/$(basename -- "$0")
ROOT=${WSM_SELFTEST_ROOT:-$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)}
BASELINE=tests/check-scripts-unwired.txt
MAKEFILES="Makefile tools/pascal/Makefile ui/Makefile"

. "$(dirname "$0")/lib/workflow-run-lines.sh"

# Усі сторожа, які взагалі є в дереві.
candidates() {
  (cd "$ROOT" && ls scripts/check-*.sh 2>/dev/null || true) |
    sed 's|^scripts/||' | sort -u
}

# Цілі Makefile, які справді кличе workflow (лише ті, що оголошені явно).
invoked_targets() {
  wsm_run_lines "$ROOT" |
    tr ' \t' '\n\n' |
    grep -E '^[A-Za-z0-9_.-]+$' |
    sort -u |
    while IFS= read -r word; do
      for makefile in $MAKEFILES; do
        [ -f "$ROOT/$makefile" ] || continue
        if grep -qE "^$word[[:space:]]*:" "$ROOT/$makefile"; then
          printf '%s\n' "$word"
          break
        fi
      done
    done |
    sort -u
}

# Тіло правила цілі: рядки з відступом одразу під оголошенням. Текстового
# процесора тут немає навмисно: політика межі (scripts/check-integration-boundary.sh)
# забороняє нові виклики такого роду, тож діапазон бере sed — від оголошення
# цілі до першого рядка, що починається не з пробілу.
recipe_of() {
  for makefile in $MAKEFILES; do
    [ -f "$ROOT/$makefile" ] || continue
    sed -n "/^$1[[:space:]]*:/,/^[^[:space:]]/p" "$ROOT/$makefile" |
      grep -E "^[[:space:]]" || true
  done
}

# Текст, який CI справді виконує.
executed_text() {
  wsm_run_lines "$ROOT"
  for target in $(invoked_targets); do
    recipe_of "$target"
  done
}

# Транзитивне замикання: скрипт, згаданий у виконуваному тексті, тягне свій
# вміст у пул — і так доки є що додавати. Ланцюг буває довгий:
# workflow -> tests/test-ecosystem-pins.sh -> scripts/check-ecosystem-pins.sh,
# тож у пул додаються не лише сторожа, а й тести, які їх кличуть.
reachable_set() {
  pool=$(executed_text)
  loaded=' '
  round=0
  while [ "$round" -lt 10 ]; do
    round=$((round + 1))
    grew=0
    for file in "$ROOT"/tests/*.sh "$ROOT"/scripts/*.sh; do
      [ -f "$file" ] || continue
      base=${file##*/}
      case "$loaded" in
        *" $base "*) continue ;;
      esac
      case "$pool" in
        *"$base"*) ;;
        *) continue ;;
      esac
      loaded="$loaded$base "
      pool="$pool
$(cat "$file")"
      grew=1
    done
    [ "$grew" -eq 1 ] || break
  done
  reachable=' '
  for name in $(candidates); do
    case "$pool" in
      *"$name"*) reachable="$reachable$name " ;;
    esac
  done
  printf '%s' "$reachable"
}

baseline_entries() {
  [ -f "$ROOT/$BASELINE" ] || return 0
  sed -e 's/[[:space:]]*#.*$//' -e 's/[[:space:]]*$//' "$ROOT/$BASELINE" |
    grep -E '^scripts/check-[A-Za-z0-9_.-]+\.sh([[:space:]]|$)' |
    sed -n 's|^\(scripts/check-[A-Za-z0-9_.-]*\.sh\).*|\1|p' |
    sort -u || true
}

check_tree() {
  all=$(candidates)
  if [ -z "$all" ]; then
    echo "CHECK_SCRIPTS_REFERENCED_FAIL: у scripts/ немає жодного check-*.sh" >&2
    return 1
  fi
  reachable=$(reachable_set)
  baseline=$(baseline_entries)
  bad=0
  count=0
  for name in $all; do
    count=$((count + 1))
    case "$reachable" in
      *" $name "*) ;;
      *)
        case " $(printf '%s' "$baseline" | tr '\n' ' ') " in
          *" scripts/$name "*) ;;
          *)
            printf '%s\n' "scripts/$name: сторож є, але його не кличе жоден workflow (ні прямо, ні через Makefile, ні через інший скрипт)" >&2
            bad=$((bad + 1))
            ;;
        esac
        ;;
    esac
  done
  for entry in $baseline; do
    name=${entry#scripts/}
    case "$reachable" in
      *" $name "*)
        printf '%s\n' "$entry: запис боргу застарів — сторож уже біжить із CI" >&2
        bad=$((bad + 1))
        ;;
    esac
    if [ ! -f "$ROOT/$entry" ]; then
      printf '%s\n' "$entry: запис боргу застарів — файла немає" >&2
      bad=$((bad + 1))
    fi
  done
  if [ "$bad" -gt 0 ]; then
    echo "CHECK_SCRIPTS_REFERENCED_FAIL: $bad проблем із $count сторожів" >&2
    echo "Або під'єднайте крок у workflow, або запишіть причину в $BASELINE." >&2
    return 1
  fi
  echo "CHECK_SCRIPTS_REFERENCED_PASS: $count сторожів, кожен досяжний із CI або в боргу з причиною"
}

selftest() {
  work=$(mktemp -d)
  trap 'rm -rf "$work"' EXIT INT TERM
  mkdir -p "$work/.github/workflows" "$work/scripts" "$work/tests/lib"
  cp "$ROOT/tests/lib/workflow-run-lines.sh" "$work/tests/lib/"
  printf '# порожній борг\n' > "$work/tests/check-scripts-unwired.txt"
  printf '#!/bin/sh\nexit 0\n' > "$work/scripts/check-wired.sh"
  printf '#!/bin/sh\nexit 0\n' > "$work/scripts/check-orphan.sh"
  chmod +x "$work/scripts/"*.sh

  run() { WSM_SELFTEST_ROOT="$work" sh "$SELF" >"$work/out" 2>&1; }

  # 1. Сторож без виклику — провал.
  cat > "$work/.github/workflows/a.yml" <<'YML'
on: push
jobs:
  a:
    runs-on: ubuntu-24.04
    steps:
      - name: Нічого не робить
        run: sh scripts/check-wired.sh
YML
  if run; then
    echo "CHECK_SCRIPTS_REFERENCED_SELFTEST_FAIL: забутий сторож не зловлений" >&2
    exit 1
  fi
  grep -q 'check-orphan.sh' "$work/out" || { echo "SELFTEST_FAIL: у звіті немає забутого сторожа" >&2; exit 1; }
  echo "PASS забутий сторож зловлений"

  # 2. Згадка в коментарі та в paths: не вважається викликом.
  cat > "$work/.github/workflows/a.yml" <<'YML'
on:
  push:
    paths:
      - 'scripts/check-orphan.sh'
jobs:
  a:
    runs-on: ubuntu-24.04
    steps:
      # sh scripts/check-orphan.sh
      - name: check-orphan.sh
        run: sh scripts/check-wired.sh
YML
  if run; then
    echo "CHECK_SCRIPTS_REFERENCED_SELFTEST_FAIL: згадка в коментарі чи paths: зарахована як виклик" >&2
    exit 1
  fi
  echo "PASS згадка в коментарі та paths: не зараховується"

  # 3. Запис у боргу з причиною дозволяє сторож.
  printf 'scripts/check-orphan.sh — потребує зовнішніх даних, у CI немає\n' > "$work/tests/check-scripts-unwired.txt"
  if run; then echo "PASS запис боргу дозволяє сторож"; else cat "$work/out" >&2; echo "SELFTEST_FAIL: борг не діє" >&2; exit 1; fi

  # 4. Застарілий запис боргу — провал.
  printf '#!/bin/sh\nexit 0\n' > "$work/scripts/check-orphan2.sh"
  printf 'scripts/check-orphan2.sh — зайвий\nscripts/check-orphan.sh — потребує зовнішніх даних, у CI немає\n' > "$work/tests/check-scripts-unwired.txt"
  cat > "$work/.github/workflows/a.yml" <<'YML'
on: push
jobs:
  a:
    runs-on: ubuntu-24.04
    steps:
      - name: Кличе обидва
        run: |
          sh scripts/check-wired.sh
          sh scripts/check-orphan2.sh
YML
  if run; then
    echo "CHECK_SCRIPTS_REFERENCED_SELFTEST_FAIL: застарілий запис боргу не зловлений" >&2
    exit 1
  fi
  grep -q 'застарів' "$work/out" || { echo "SELFTEST_FAIL: у звіті немає слова «застарів»" >&2; exit 1; }
  echo "PASS застарілий запис боргу зловлений"

  # 5. Порожній рядок усередині `run: |` не ховає команду під ним. Це була
  # справжня вада спільного проходу: блок обривався на першій порожній строці,
  # і виклик `check-fpc-encoding-policy.sh` у fpc-wasi-build.yml вважався
  # забутим.
  printf '#!/bin/sh\nexit 0\n' > "$work/scripts/check-after-blank.sh"
  printf '# борг порожній\n' > "$work/tests/check-scripts-unwired.txt"
  rm -f "$work/scripts/check-orphan.sh" "$work/scripts/check-orphan2.sh"
  cat > "$work/.github/workflows/a.yml" <<'YML'
on: push
jobs:
  a:
    runs-on: ubuntu-24.04
    steps:
      - name: Кличе після порожнього рядка
        run: |
          sh scripts/check-wired.sh

          sh scripts/check-after-blank.sh
YML
  if run; then
    echo "PASS порожній рядок у run-блоці не ховає команду"
  else
    cat "$work/out" >&2
    echo "CHECK_SCRIPTS_REFERENCED_SELFTEST_FAIL: команда після порожнього рядка в run-блоці не зарахована" >&2
    exit 1
  fi

  echo "CHECK_SCRIPTS_REFERENCED_SELFTEST_PASS"
}

case ${1:-} in
  --selftest) selftest ;;
  '') check_tree ;;
  *) echo "вжиток: $0 [--selftest]" >&2; exit 2 ;;
esac
