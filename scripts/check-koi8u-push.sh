#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Гвард кодування: KOI8-U - типове кодування дерева, ╕ воно перев╕ря╓ться на
# push. Unicode у репозитор╕й не вносять; коли в╕н потр╕бен зовн╕, його
# д╕стають конвертером scripts/koi8u-to-utf8.sh.
#
# Що перев╕ря╓ться: УС╤ текстов╕ файли, як╕ зм╕нюють ком╕ти в цьому push, а не
# т╕льки Pascal. Файл порушу╓ правило, якщо в╕н:
#   1) м╕стить символ зам╕ни U+FFFD - сл╕д з╕рваного перекодування;
#   2) м╕стить керуюч╕ байти, кр╕м табуляц╕╖ та переносу рядка;
#   3) у UTF-8, хоч увесь його текст ╓ в таблиц╕ KOI8-U (стандарт: KOI8-U -
#      перший виб╕р, UTF-8 - лише коли символу в KOI8-U нема╓ або формат
#      прямо вимага╓ UTF-8).
#
# Вм╕ст беремо через "git cat-file --filters", тобто в тому вигляд╕, у якому
# файл лежить у робочому дерев╕. Це важливо для .md: у git в╕н збер╕га╓ться як
# UTF-8 (working-tree-encoding=KOI8-U у .gitattributes), а в дерев╕ - KOI8-U.
# Без ф╕льтр╕в гвард скаржився б на кожен укра╖нський документ.
#
# Меж╕ (що не судиться взагал╕) - в одному м╕сц╕: scripts/koi8u-boundaries.sh,
# його ж чита╓ перекодувач scripts/koi8u-convert.sh. Причини там же: машинн╕
# формати, тексти л╕ценз╕й ╕ про╓кц╕╖, як╕ за задумом читають UTF-8.
#
# Використання:
#   sh scripts/check-koi8u-push.sh                 # як pre-push: чита╓ stdin
#   sh scripts/check-koi8u-push.sh БАЗА [ГОЛОВА]   # явний д╕апазон, так робить CI
#
# Код виходу: 0 - чисто, 1 - ╓ порушення, 2 - перев╕рити не вдалося.
set -eu

root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
cd "$root"

. "$root/scripts/koi8u-boundaries.sh"

zero=0000000000000000000000000000000000000000
is_zero() { [ "$1" = "$zero" ]; }

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

bad=0
checked=0

violation() {
  printf 'ПОРУШЕННЯ: %s (%s) %s\n' "$1" "$(git rev-parse --short "$2")" "$3" >&2
  bad=$((bad + 1))
}

check_blob() {
  commit=$1
  path=$2
  koi8u_boundary_path "$path" && return 0
  # Вм╕ст як у робочому дерев╕: з ф╕льтрами .gitattributes.
  git cat-file --filters "$commit:$path" > "$tmp/blob" 2>/dev/null || return 0

  # Дв╕йков╕ файли не судимо: NUL у перших 8 КБ означа╓ "це не текст".
  nul=$(LC_ALL=C head -c 8192 "$tmp/blob" | LC_ALL=C tr -dc '\000' | wc -c)
  [ "$nul" -eq 0 ] || return 0

  checked=$((checked + 1))

  # 1. Символ зам╕ни U+FFFD: на екран╕ це ромбик, ╕нформац╕╖ в╕н не несе.
  if LC_ALL=C grep -qF "$(printf '\357\277\275')" "$tmp/blob"; then
    violation "$path" "$commit" 'м╕стить символ зам╕ни U+FFFD'
    return 0
  fi

  # 2. Керуюч╕ байти, кр╕м табуляц╕╖ та переносу рядка: сум╕ш тексту з╕ см╕ттям.
  if LC_ALL=C tr -d '\11\12\15' < "$tmp/blob" | LC_ALL=C grep -q '[[:cntrl:]]'; then
    violation "$path" "$commit" 'м╕стить нев╕дображуван╕ керуюч╕ байти'
    return 0
  fi

  # 3. Не-ASCII, який чита╓ться як UTF-8: файл у UTF-8. Дал╕ - за стандартом
  #    docs/encoding/ENCODING-STANDARD.md: KOI8-U перший виб╕р, UTF-8 - останн╕й
  #    вар╕ант. Тому судимо не саме кодування, а можлив╕сть: якщо весь текст
  #    файлу ╓ в таблиц╕ KOI8-U, то UTF-8 тут не ма╓ виправдання.
  LC_ALL=C grep -q '[^ -~	]' "$tmp/blob" 2>/dev/null || return 0
  iconv -f UTF-8 -t UTF-8 < "$tmp/blob" > /dev/null 2>&1 || return 0
  if iconv -f UTF-8 -t KOI8-U < "$tmp/blob" > /dev/null 2>&1; then
    violation "$path" "$commit" 'у UTF-8, хоч увесь текст ╓ в KOI8-U - перекодуй'
  fi
}

check_range() {
  base=$1
  head=$2
  [ -n "$base" ] || return 0
  git diff --name-only --diff-filter=ACMR "$base" "$head" > "$tmp/list" 2>/dev/null || return 0
  while IFS= read -r path; do
    [ -n "$path" ] || continue
    check_blob "$head" "$path"
  done < "$tmp/list"
}

# База для ново╖ г╕лки: точка розходження з main. Якщо ╕стор╕╖ нема╓ (глибокий
# клон не тягнули), кажемо про це вголос ╕ не блоку╓мо push - CI перев╕рить PR.
new_branch_base() {
  git merge-base "$1" origin/main 2>/dev/null ||
    git merge-base "$1" main 2>/dev/null ||
    true
}

if [ "$#" -gt 0 ]; then
  base=$1
  head=${2:-HEAD}
  if is_zero "$base"; then
    base=$(new_branch_base "$head")
    if [ -z "$base" ]; then
      echo 'УВАГА: базовий ком╕т нев╕домий - локальну перев╕рку пропущено, CI перев╕рить PR.' >&2
      exit 0
    fi
  fi
  if ! git cat-file -e "$base^{commit}" 2>/dev/null; then
    echo "ПОМИЛКА: нема╓ базового ком╕та $base - спершу git fetch" >&2
    exit 2
  fi
  check_range "$base" "$head"
else
  # Протокол pre-push: локальний ref, локальний sha, в╕ддалений ref, в╕ддалений sha.
  while read -r local_ref local_sha remote_ref remote_sha; do
    [ -n "${local_sha:-}" ] || continue
    is_zero "$local_sha" && continue
    if is_zero "${remote_sha:-$zero}"; then
      base=$(new_branch_base "$local_sha")
      if [ -z "$base" ]; then
        echo "УВАГА: нова г╕лка $local_ref, базу не знайдено - локальну перев╕рку пропущено, CI перев╕рить PR." >&2
        continue
      fi
    else
      base=$remote_sha
    fi
    check_range "$base" "$local_sha"
  done
fi

if [ "$bad" -gt 0 ]; then
  printf 'ГВАРД KOI8-U: %d порушення(нь). Перекодуй: sh scripts/koi8u-convert.sh --write <шлях>\n' "$bad" >&2
  exit 1
fi
printf 'ГВАРД KOI8-U: чисто (перев╕рено текстових файл╕в: %d)\n' "$checked"
