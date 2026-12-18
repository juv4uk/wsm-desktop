#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# SPDX-FileCopyrightText: 2026 WSM Desktop authors
#
# Нативне перекодування SHA-256 у Nix base32.
#
# Цей файл виклика╓ .github/workflows/bazar.yml (~Verify native Nix base32
# command~), але його не було в репозитор╕╖: крок падав з
# ~cannot open tests/test-bazar-nix-base32.sh~ на кожному прогон╕.
#
# Перев╕ря╓мо не ~щось запустилось~, а два опубл╕кован╕ вектори:
# SHA-256("") ╕ SHA-256("abc") у Nix base32. Якщо перекодування з╕псу╓ться,
# Guix мовчки не знайде зам╕нник╕в, ╕ н╕хто не зрозум╕╓ чому.

set -eu

# KOI8-U: grep я┐ п╩п╬п╨п╟п╩я√ UTF-8 п╡п╡п╟п╤п╟я■ п╨п╦я─п╦п╩п╦я├я▌ п╢п╡я√п╧п╨п╬п╡п╦п╪ я┌п╣п╨я│я┌п╬п╪
# я√ п╢я─я┐п╨я┐я■ б╚binary file matchesб╩ п╥п╟п╪я√я│я┌я▄ п╥п╠я√пЁя┐. C-п╩п╬п╨п╟п╩я▄ я├я▄п╬пЁп╬ п╫п╣ я─п╬п╠п╦я┌я▄.
export LC_ALL=C

repo=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)
cd "$repo"

fail() {
  echo "test-bazar-nix-base32: $*" >&2
  exit 1
}

make -C tools/pascal bazar-narinfo-selftest >/dev/null \
  || fail "самотест bazar_narinfo не збира╓ться або пада╓"

out=$(./tools/pascal/bazar-narinfo-selftest) \
  || fail "самотест bazar_narinfo повернув помилку"

case $out in
  *"ус╕ перев╕рки пройдено"*) : ;;
  *) fail "самотест не п╕дтвердив усп╕х: $out" ;;
esac

echo "test-bazar-nix-base32: OK"
