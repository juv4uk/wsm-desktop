#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Самотест зворотного перекодувача scripts/koi8u-to-utf8.sh.
#
# Перев╕ря╓мо не "iconv працю╓", а що саме наш скрипт робить те, що заявлено:
#   1) KOI8-U файл у stdout да╓ байт-у-байт оч╕куваний UTF-8;
#   2) чисто ASCII файл проходить без зм╕н;
#   3) --out склада╓ дв╕йник дерева, ╕ там усе чита╓ться як UTF-8.
set -eu

root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
script="$root/scripts/koi8u-to-utf8.sh"
[ -f "$script" ] || { echo "ПОМИЛКА: нема╓ $script" >&2; exit 2; }

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

cd "$tmp"
git init -q .
git config user.email selftest@example.invalid
git config user.name selftest
mkdir -p scripts
cp "$script" scripts/koi8u-to-utf8.sh
cp "$root/scripts/koi8u-boundaries.sh" scripts/

fails=0
pass() { echo "  PASS  $1"; }
fail() { echo "  FAIL  $1" >&2; fails=$((fails + 1)); }

# KOI8-U "тест" = D4 C5 D3 D4 (мал╕ л╕тери); у UTF-8 це D1 82 D0 B5 D1 81 D1 82.
printf '\324\305\323\324\n' > a.pas
printf 'plain ascii\n' > b.pas
git add -A && git commit -q -m base

# 1. stdout: байт-у-байт оч╕куваний UTF-8.
expected=$(printf '\321\202\320\265\321\201\321\202\n')
got=$(sh scripts/koi8u-to-utf8.sh a.pas)
if [ "$got" = "$expected" ]; then
  pass 'KOI8-U -> UTF-8 у stdout да╓ оч╕куван╕ байти'
else
  fail 'stdout не зб╕га╓ться з оч╕куваним UTF-8'
fi

# 2. ASCII проходить без зм╕н.
if [ "$(sh scripts/koi8u-to-utf8.sh b.pas)" = 'plain ascii' ]; then
  pass 'чисто ASCII файл не зм╕ню╓ться'
else
  fail 'ASCII файл з╕псовано'
fi

# 3. --out: дв╕йник дерева, усе вал╕дний UTF-8. Каталог поза репозитор╕╓м,
# ╕накше сам дв╕йник забрудню╓ git status.
out=$(mktemp -d)
if sh scripts/koi8u-to-utf8.sh --out "$out" > /dev/null 2>&1; then
  if [ "$(cat "$out/a.pas")" = "$expected" ] && [ "$(cat "$out/b.pas")" = 'plain ascii' ]; then
    pass '--out склада╓ дв╕йник ╕з тим самим вм╕стом'
  else
    fail '--out дав ╕нший вм╕ст'
  fi
else
  fail '--out завершився помилкою'
fi

# 4. Файли в репозитор╕╖ не зм╕нилися: перекодування лише назовн╕.
if [ "$(git status --porcelain)" = '' ]; then
  pass 'робоче дерево не зм╕нене'
else
  fail 'скрипт зм╕нив робоче дерево'
fi

if [ "$fails" -gt 0 ]; then
  echo "KOI8U_TO_UTF8_SELFTEST=FAIL ($fails)" >&2
  exit 1
fi
echo 'KOI8U_TO_UTF8_SELFTEST=PASS'
