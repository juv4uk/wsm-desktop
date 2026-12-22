#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# SPDX-FileCopyrightText: 2026 Vyshnia authors
#
# Гейт, який є в CI, але не в `make check`, — це гейт, якого локально немає.
#
# Наявний `tests/test-make-check-gates-wired.sh` перевіряє один бік:
# кожна ціль `check:` мусить згадуватись у CI. Зворотного боку не було, і саме
# тому `scripts/check-pascal-comment-nesting.sh` роками біг лише в раннері:
# локальний `make check` був зелений, коли в дереві вже лежала вада
# (вкладений коментар доїхав до `main`).
#
# Правило: кожен `scripts/check-*.sh` має бути досяжним із `make check` —
# через ціль, її рецепт або `$(MAKE) <ціль>` у тому ж Makefile — або стояти в
# tests/ci-gates-not-in-make-check.txt із причиною. Застарілий запис (сторож
# уже в `make check` або його вже немає) теж провал: храповик тримає в обидва
# боки.
#
# Вжиток:
#   tests/test-ci-gates-in-make-check.sh            перевірити дерево
#   tests/test-ci-gates-in-make-check.sh --selftest довести, що сторож відмовляє
set -eu
LC_ALL=C; export LC_ALL

SELF=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)/$(basename -- "$0")
ROOT=${WSM_SELFTEST_ROOT:-$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)}
BASELINE=tests/ci-gates-not-in-make-check.txt
MAKEFILE=Makefile

candidates() {
  (cd "$ROOT" && ls scripts/check-*.sh 2>/dev/null || true) |
    sed 's|^scripts/||' | sort -u
}

check_targets() {
  [ -f "$ROOT/$MAKEFILE" ] || return 0
  sed -n 's/^check:[[:space:]]*//p' "$ROOT/$MAKEFILE" |
    tr ' \t' '\n\n' | grep -E '^[A-Za-z0-9_.-]+$' | sort -u || true
}

# Рецепт цілі: рядки з відступом одразу під оголошенням (без текстового
# процесора — політика межі забороняє нові виклики такого роду).
recipe_of() {
  [ -f "$ROOT/$MAKEFILE" ] || return 0
  sed -n "/^$1[[:space:]]*:/,/^[^[:space:]]/p" "$ROOT/$MAKEFILE" |
    grep -E '^[[:space:]]' || true
}

# Текст, який виконує `make check`: рецепти цілей із `check:` плюс цілі, які
# вони кличуть через $(MAKE).
check_pool() {
  todo=$(check_targets)
  seen=' '
  pool=''
  round=0
  while [ "$round" -lt 6 ]; do
    round=$((round + 1))
    next=''
    for target in $todo; do
      case "$seen" in
        *" $target "*) continue ;;
      esac
      seen="$seen$target "
      body=$(recipe_of "$target")
      pool="$pool
$body"
      for called in $(printf '%s\n' "$body" | grep -o '\$(MAKE)[^;&|]*' | tr ' \t' '\n\n' | grep -E '^[A-Za-z0-9_.-]+$' || true); do
        next="$next $called"
      done
    done
    [ -n "$next" ] || break
    todo=$next
  done
  printf '%s' "$pool"
}

baseline_entries() {
  [ -f "$ROOT/$BASELINE" ] || return 0
  sed -e 's/[[:space:]]*#.*$//' -e 's/[[:space:]]*$//' "$ROOT/$BASELINE" |
    grep -E '^scripts/check-[A-Za-z0-9_.-]+\.sh([[:space:]]|$)' |
    sed -n 's|^\(scripts/check-[A-Za-z0-9_.-]*\.sh\).*|\1|p' | sort -u || true
}

check_tree() {
  all=$(candidates)
  if [ -z "$all" ]; then
    echo "CI_GATES_IN_MAKE_CHECK_FAIL: у scripts/ немає жодного check-*.sh" >&2
    return 1
  fi
  pool=$(check_pool)
  baseline=" $(printf '%s' "$(baseline_entries)" | tr '\n' ' ') "
  bad=0
  count=0
  for name in $all; do
    count=$((count + 1))
    case "$pool" in
      *"$name"*) continue ;;
    esac
    case "$baseline" in
      *" scripts/$name "*) continue ;;
    esac
    printf '%s\n' "scripts/$name: біжить у CI, але не в \`make check\` — локальна перевірка його не бачить" >&2
    bad=$((bad + 1))
  done
  for entry in $(baseline_entries); do
    name=${entry#scripts/}
    case "$pool" in
      *"$name"*)
        printf '%s\n' "$entry: запис боргу застарів — сторож уже в \`make check\`" >&2
        bad=$((bad + 1))
        ;;
    esac
    [ -f "$ROOT/$entry" ] || {
      printf '%s\n' "$entry: запис боргу застарів — файла немає" >&2
      bad=$((bad + 1))
    }
  done
  if [ "$bad" -gt 0 ]; then
    echo "CI_GATES_IN_MAKE_CHECK_FAIL: $bad проблем із $count сторожів" >&2
    echo "Або додайте ціль у \`check:\`, або запишіть причину в $BASELINE." >&2
    return 1
  fi
  echo "CI_GATES_IN_MAKE_CHECK_PASS: $count сторожів, кожен у \`make check\` або в боргу з причиною"
}

selftest() {
  work=$(mktemp -d)
  trap 'rm -rf "$work"' EXIT INT TERM
  mkdir -p "$work/scripts" "$work/tests"
  printf '#!/bin/sh\nexit 0\n' > "$work/scripts/check-in-check.sh"
  printf '#!/bin/sh\nexit 0\n' > "$work/scripts/check-orphan.sh"
  chmod +x "$work/scripts/"*.sh
  printf '# борг порожній\n' > "$work/tests/ci-gates-not-in-make-check.txt"
  cat > "$work/Makefile" <<'MK'
check:check-one
check-one:
	sh scripts/check-in-check.sh
MK
  run() { WSM_SELFTEST_ROOT="$work" sh "$SELF" >"$work/out" 2>&1; }

  if run; then
    echo "CI_GATES_IN_MAKE_CHECK_SELFTEST_FAIL: забутий сторож не зловлений" >&2
    exit 1
  fi
  grep -q 'check-orphan.sh' "$work/out" || { echo "SELFTEST_FAIL: у звіті немає забутого сторожа" >&2; exit 1; }
  echo "PASS забутий сторож зловлений"

  printf 'scripts/check-orphan.sh — потребує зовнішніх даних\n' > "$work/tests/ci-gates-not-in-make-check.txt"
  if run; then echo "PASS запис боргу дозволяє сторож"; else cat "$work/out" >&2; echo "SELFTEST_FAIL: борг не діє" >&2; exit 1; fi

  cat > "$work/Makefile" <<'MK'
check:check-one
check-one:
	sh scripts/check-in-check.sh
	sh scripts/check-orphan.sh
MK
  if run; then
    echo "CI_GATES_IN_MAKE_CHECK_SELFTEST_FAIL: застарілий запис боргу не зловлений" >&2
    exit 1
  fi
  grep -q 'застарів' "$work/out" || { echo "SELFTEST_FAIL: у звіті немає слова «застарів»" >&2; exit 1; }
  echo "PASS застарілий запис боргу зловлений"

  echo "CI_GATES_IN_MAKE_CHECK_SELFTEST_PASS"
}

case ${1:-} in
  --selftest) selftest ;;
  '') check_tree ;;
  *) echo "вжиток: $0 [--selftest]" >&2; exit 2 ;;
esac
