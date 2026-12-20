#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Гвард KOI8-U: не да╓ запушити Pascal-джерело, яке ще в UTF-8 (вказ╕вка #2506).
#
# Що перев╕ря╓ться: файли .pas, .lpr, .pp, .inc у тих ком╕тах, як╕ зараз п╕дуть
# у push. Файл порушу╓ правило, якщо в╕н (а) м╕стить байти поза ASCII ╕ (б)
# чита╓ться як UTF-8. Справжн╓ KOI8-U як UTF-8 не чита╓ться, тож у л╕чильник не
# потрапля╓. Це та сама м╕ра, що в ратчет╕ scripts/check-koi8u-tree.sh, т╕льки
# не по всьому дереву, а по зм╕нах, як╕ людина зараз пушить.
#
# Чому не вс╕ текстов╕ файли: .md у цьому репозитор╕╖ лежить у git як UTF-8
# (working-tree-encoding=KOI8-U у .gitattributes), а .json/.yml - машинн╕
# формати, як╕ GitHub чита╓ як UTF-8. ╥х гвард не судить, щоб не давати
# хибних в╕дмов.
#
# Використання:
#   sh scripts/check-koi8u-push.sh                 # як pre-push: чита╓ stdin
#   sh scripts/check-koi8u-push.sh БАЗА [ГОЛОВА]   # явний д╕апазон, так робить CI
#
# Код виходу: 0 - чисто, 1 - ╓ порушення, 2 - перев╕рити не вдалося.
set -eu

root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
cd "$root"

zero=0000000000000000000000000000000000000000
is_zero() { [ "$1" = "$zero" ]; }

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

bad=0
checked=0

# Один файл у конкретному ком╕т╕: беремо блоб ╕з git, а не з робочого дерева,
# бо хук ма╓ бачити саме те, що п╕де на сервер.
violation() {
  printf 'ПОРУШЕННЯ: %s (%s) %s\n' "$1" "$(git rev-parse --short "$2")" "$3" >&2
  bad=$((bad + 1))
}

check_blob() {
  commit=$1
  path=$2
  git show "$commit:$path" > "$tmp/blob" 2>/dev/null || return 0

  # 1. Символ зам╕ни U+FFFD: сл╕д з╕рваного перекодування або вставки з чужого
  #    джерела. Такий байт не несе ╕нформац╕╖ - його видно як ромбик.
  if LC_ALL=C grep -qF "$(printf '\357\277\275')" "$tmp/blob"; then
    violation "$path" "$commit" 'м╕стить символ зам╕ни U+FFFD'
    return 0
  fi

  # 2. Керуюч╕ байти, кр╕м табуляц╕╖ та переносу рядка: джерело мусить бути
  #    текстом, який видно на екран╕, а не сум╕шшю з дв╕йковим см╕ттям.
  if LC_ALL=C tr -d '\11\12\15' < "$tmp/blob" | LC_ALL=C grep -q '[[:cntrl:]]'; then
    violation "$path" "$commit" 'м╕стить нев╕дображуван╕ керуюч╕ байти'
    return 0
  fi

  # 3. Не-ASCII, який чита╓ться як UTF-8: джерело ще в UTF-8. Справжн╓ KOI8-U
  #    як UTF-8 не чита╓ться, тож ця перев╕рка його не зач╕па╓.
  LC_ALL=C grep -q '[^ -~	]' "$tmp/blob" 2>/dev/null || return 0
  iconv -f UTF-8 -t UTF-8 < "$tmp/blob" > /dev/null 2>&1 || return 0
  violation "$path" "$commit" 'ще в UTF-8'
}

check_range() {
  base=$1
  head=$2
  [ -n "$base" ] || return 0
  git diff --name-only --diff-filter=ACMR "$base" "$head" \
    -- '*.pas' '*.lpr' '*.pp' '*.inc' > "$tmp/list" 2>/dev/null || return 0
  while IFS= read -r path; do
    [ -n "$path" ] || continue
    checked=$((checked + 1))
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
  printf 'ГВАРД KOI8-U: %d файл(╕в) у UTF-8. Перекодуй: sh scripts/koi8u-convert.sh --write <шлях>\n' "$bad" >&2
  exit 1
fi
printf 'ГВАРД KOI8-U: чисто (перев╕рено файл╕в: %d)\n' "$checked"
