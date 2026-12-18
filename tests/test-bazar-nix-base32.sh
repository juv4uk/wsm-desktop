#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# SPDX-FileCopyrightText: 2026 WSM Desktop authors
#
# Нативне перекодування SHA-256 у Nix base32.
#
# Цей файл викликає .github/workflows/bazar.yml («Verify native Nix base32
# command»), але його не було в репозиторії: крок падав з
# «cannot open tests/test-bazar-nix-base32.sh» на кожному прогоні.
#
# Перевіряємо не «щось запустилось», а два опубліковані вектори:
# SHA-256("") і SHA-256("abc") у Nix base32. Якщо перекодування зіпсується,
# Guix мовчки не знайде замінників, і ніхто не зрозуміє чому.

set -eu

repo=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)
cd "$repo"

fail() {
  echo "test-bazar-nix-base32: $*" >&2
  exit 1
}

make -C tools/pascal bazar-narinfo-selftest >/dev/null \
  || fail "самотест bazar_narinfo не збирається або падає"

out=$(./tools/pascal/bazar-narinfo-selftest) \
  || fail "самотест bazar_narinfo повернув помилку"

out_both="$out
$(printf '%s\n' "$out" | iconv -f koi8-u -t utf-8)"
case $out_both in
  *"усі перевірки пройдено"*) : ;;
  *) fail "самотест не підтвердив успіх: $out" ;;
esac

echo "test-bazar-nix-base32: OK"
