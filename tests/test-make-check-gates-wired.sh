#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Гейт, якого ніхто не кличе, — це не гейт, а обіцянка.
#
# `make check` перелічує двадцять цілей. Частина з них біжить у CI не під своїм
# іменем, а під іменем скрипта чи цілі `make -C`, тому пошук за назвою цілі
# дає хибні сиріт. Цей сторож дивиться на те, що ціль справді робить:
#
#   1. бере список цілей із рядка `check:` у корені (разом із `\`-продовженнями);
#   2. для кожної цілі читає рецепт і збирає команди, які вона запускає;
#   3. ціль, рецепт якої кличе іншу ціль `make`, розкривається на один-два
#      рівні в тому Makefile, де ця ціль оголошена;
#   4. кожна знайдена команда мусить згадуватись у якомусь `.github/workflows/*.yml`.
#
# Ціль без жодної згадки в CI — червоний. Свідомі винятки живуть у
# `tests/make-check-gates-unwired.txt` з причиною; запис, який уже не потрібен
# (ціль знову в CI) або вказує на неіснуючу ціль, теж червоний — храповик
# тримає в обидва боки.
#
# Межа доказу названа чесно: сторож лексичний. Він бачить ім'я команди в
# тексті воркфлоу, а не факт її виконання; воркфлоу, що згадує скрипт лише в
# коментарі або в `paths:`, для нього теж доказ. Він ловить забуття — те, що
# вже сталося з `check-os-layer` і `check-github-action-pins`, — а не доводить,
# що гейт зелений.
LC_ALL=C; export LC_ALL
set -euo pipefail

root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)
cd "$root"

makefile=Makefile
allowlist=tests/make-check-gates-unwired.txt
makefiles="$makefile tools/pascal/Makefile ui/Makefile"

failures=0
fail() {
  printf 'MAKE_CHECK_GATES_FAIL: %s\n' "$1" >&2
  failures=$((failures + 1))
}

# Слова, які є командами оболонки, а не доказом виклику гейта.
readonly shell_words=' bash sh dash zsh ksh make mkdir rm cp mv echo printf test command uname cd exit true false git sudo env set unset export source . if then fi for do done case esac '

# 1. Список цілей із `check:`.
gate_list() {
  local line buf='' started=0
  while IFS= read -r line || [ -n "$line" ]; do
    if [ "$started" -eq 0 ]; then
      case "$line" in
        'check:'*) buf=${line#check:}; started=1 ;;
        *) continue ;;
      esac
    else
      buf="$buf $line"
    fi
    case "$buf" in
      *'\')
        buf=${buf%\\}
        ;;
      *)
        break
        ;;
    esac
  done < "$makefile"
  printf '%s\n' "$buf"
}

# 2. Рядки рецепта цілі у вказаному Makefile.
recipe_lines() {
  local file="$1" target="$2" line active=0
  while IFS= read -r line || [ -n "$line" ]; do
    if [ "$active" -eq 1 ]; then
      case "$line" in
        '	'*)
          printf '%s\n' "${line#	}"
          continue
          ;;
        '')
          continue
          ;;
        *)
          break
          ;;
      esac
    fi
    case "$line" in
      "$target":*) active=1 ;;
    esac
  done < "$file"
}

# 3. Команди з рядка рецепта: без прапорців, змінних make і слів оболонки.
line_commands() {
  local line="$1" word cleaned
  for word in $line; do
    case "$word" in
      -*) continue ;;
      '$('*|'@$('*|*'='*) continue ;;
      *'>'*|*'<'*|*'|'*|*';'*) continue ;;
    esac
    cleaned=${word#@}
    cleaned=${cleaned#+}
    cleaned=${cleaned%\\}
    cleaned=${cleaned#\"}
    cleaned=${cleaned%\"}
    cleaned=${cleaned#\'}
    cleaned=${cleaned%\'}
    case "$cleaned" in
      ''|\$*|'|'*) continue ;;
    esac
    case " $shell_words " in
      *" $cleaned "*) continue ;;
    esac
    # Шлях із слешем — доказ, лише якщо це наявний файл дерева. Тека чи шлях
    # збірки (`ui/build`, `-FUui/build`) згадується в кожному кроці з fpc і
    # нічого не доводить.
    case "$cleaned" in
      */*)
        [ -f "$cleaned" ] || continue
        printf '%s\n' "$cleaned"
        continue
        ;;
    esac
    case "$cleaned" in
      *-selftest|*-policy|*selftest*|check-*|*-gate|*-check)
        printf '%s\n' "$cleaned"
        ;;
    esac
  done
}

# 3b. Чи взагалі є в цілі рецепт (непорожній рядок із табуляцією).
gate_has_recipe() {
  local target="$1" file
  for file in $makefiles; do
    [ -f "$file" ] || continue
    if [ -n "$(recipe_lines "$file" "$target" | sed '/^[[:space:]]*$/d' | head -n 1)" ]; then
      return 0
    fi
  done
  return 1
}

# 4. Команди цілі з розкриттям вкладених цілей make (не глибше трьох рівнів).
target_commands() {
  local target="$1" depth="${2:-0}" file line command nested
  [ "$depth" -le 3 ] || return 0
  for file in $makefiles; do
    [ -f "$file" ] || continue
    if ! grep -qE "^$target:" "$file"; then
      continue
    fi
    while IFS= read -r line; do
      while IFS= read -r command; do
        [ -n "$command" ] || continue
        printf '%s\n' "$command"
        case "$command" in
          */*) continue ;;
        esac
        # Команда без слеша може бути ціллю make: розкриваємо її рецепт.
        nested=$(target_commands "$command" $((depth + 1)) 2>/dev/null || true)
        if [ -n "$nested" ]; then
          printf '%s\n' "$nested"
        fi
      done < <(printf '%s\n' "$line" | { while IFS= read -r l; do line_commands "$l"; done; })
    done < <(recipe_lines "$file" "$target")
    return 0
  done
}

shopt -s nullglob
workflows=(.github/workflows/*.yml .github/workflows/*.yaml)
shopt -u nullglob
if [ "${#workflows[@]}" -eq 0 ]; then
  fail 'no workflow files found — nothing to compare against'
fi

dedupe() {
  local seen=' ' item
  while IFS= read -r item; do
    [ -n "$item" ] || continue
    case "$seen" in
      *" $item "*) continue ;;
    esac
    seen="$seen$item "
    printf '%s\n' "$item"
  done
}

gates=$(gate_list | tr ' ' '\n' | sed '/^$/d' | sort -u)
if [ -z "$gates" ]; then
  fail 'the check: target lists no gates at all'
fi

# Свідомі винятки: "<ціль> — <причина>", порожні рядки й #-коментарі ігноруються.
allowlisted=''
if [ -f "$allowlist" ]; then
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in
      ''|'#'*) continue ;;
    esac
    allowed_gate=${line%%[[:space:]]*}
    case "$allowed_gate" in
      ''|*[!a-zA-Z0-9_-]*) fail "malformed allowlist line in $allowlist: $line" ;;
      *) allowlisted="$allowlisted $allowed_gate" ;;
    esac
  done < "$allowlist"
fi

total=0
wired=0
skipped=0

while IFS= read -r gate; do
  [ -n "$gate" ] || continue
  total=$((total + 1))

  # Ім'я цілі останнім: `make check-<ціль>` у воркфлоу — теж справжнє
  # закріплення, але конкретніша команда в лозі корисніша, тож вона перша.
  if ! gate_has_recipe "$gate"; then
    fail "$gate is listed in make check but has no recipe in any of: $makefiles"
    continue
  fi
  recipe_commands=$(target_commands "$gate" 0)
  if [ -z "$recipe_commands" ]; then
    fail "$gate has a recipe, but none of its commands can be evidence: it names no existing file and no make target — a gate whose command does not exist cannot run anywhere"
    continue
  fi
  commands=$(printf '%s\n%s\n' "$recipe_commands" "$gate" | dedupe)

  evidence=''
  matched_file=''
  while IFS= read -r command; do
    [ -n "$command" ] || continue
    matched_file=$(grep -Fl -- "$command" "${workflows[@]}" 2>/dev/null | head -n 1 || true)
    if [ -n "$matched_file" ]; then
      evidence="$command"
      break
    fi
  done <<EOF
$commands
EOF

  case " $allowlisted " in
    *" $gate "*)
      if [ -n "$evidence" ]; then
        fail "$gate is listed in $allowlist as not running in CI, but it does: $evidence in $matched_file"
      else
        skipped=$((skipped + 1))
        printf 'MAKE_CHECK_GATES_SKIP %s: allowlisted in %s\n' "$gate" "$allowlist"
      fi
      ;;
    *)
      if [ -n "$evidence" ]; then
        wired=$((wired + 1))
        printf 'MAKE_CHECK_GATES_OK %s: %s in %s\n' "$gate" "$evidence" "$matched_file"
      else
        fail "$gate runs nowhere in CI (commands tried: $(printf '%s' "$commands" | tr '\n' ' ')) — wire it into a workflow or list it in $allowlist with a reason"
      fi
      ;;
  esac
done <<EOF
$gates
EOF

# Запис у списку винятків, що вказує на неіснуючу ціль, — теж помилка.
for allowed_gate in $allowlisted; do
  if ! printf '%s\n' "$gates" | grep -Fxq -- "$allowed_gate"; then
    fail "$allowlist lists $allowed_gate, which is not a gate of make check"
  fi
done

if [ "$failures" -ne 0 ]; then
  printf 'MAKE_CHECK_GATES_FAIL total=%s\n' "$failures" >&2
  exit 1
fi

printf 'MAKE_CHECK_GATES_WIRED_PASS gates=%s wired=%s allowlisted=%s\n' \
  "$total" "$wired" "$skipped"
