#!/bin/sh
# âÁÊÔÉ, Á ÎÅ ÌÏËÁÌØ: ÄÖÅÒÅÌÁ Ê ÄÏËÕÍÅÎÔÉ - KOI8-U, ¦ grep Õ UTF-8
# ÌÏËÁÌ¦ ××ÁÖÁ× ÂÉ §È Ä×¦ÊËÏ×ÉÍÉ (docs/encoding/KOI8U-MIGRATION-MAP.md).
LC_ALL=C; export LC_ALL
# C is used only by this shell for raw-byte KOI8-U pattern matching.
# Bazar and the FPC child process keep the hosted runner locale.
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# SPDX-FileCopyrightText: 2026 WSM Desktop authors
#
# bazar build ¦ bazar install --variants --source: ÌÏËÁÌØÎÁ ÚÂ¦ÒËÁ ÐÁËÅÔÁ Ð¦Ä
# ÁÐÁÒÁÔÎÉÊ ËÌÁÓ (#1399). ðÅÒÅ×¦ÒÑ¤ ÓÐÒÁ×ÖÎ¦Ê Â¦ÎÁÒÎÉË bazar ¦ ÓÐÒÁ×ÖÎ¦Ê fpc
# ÎÁ ÔÉÍÞÁÓÏ×ÉÈ ÔÅËÁÈ: ÚÂ¦ÒËÁ, ËÅÛ, ×¦ÄËÁÔ ÆÁÊÌ¦× Õ ÄÖÅÒÅÌÁÈ, ×¦ÄÍÏ×É.
#
# èÏÓÔ-ÚÁÌÅÖÎÅ (Ò¦×ÅÎØ ISA ÃØÏÇÏ CPU) ÎÅ ÐÅÒÅ×¦ÒÑ¤ÔØÓÑ: ÐÁËÅÔ ÚÂÉÒÁ¤ÔØÓÑ Ð¦Ä v1,
# ÑËÉÊ Ð¦ÄÔÒÉÍÕ¤ ÂÕÄØ-ÑËÉÊ x86-64.
#
# úÁÐÕÓË: sh tests/test-bazar-build-cli.sh   (ÐÏÔÒ¦ÂÅÎ fpc; ÚÍ¦ÎÎÁ FPC ÚÁÄÁ¤ ¦ÎÛÉÊ)

set -eu

repo=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)
cd "$repo"

bin=./tools/pascal/bazar
fpc=${FPC:-fpc}
fails=0
checks=0

pass() { checks=$((checks + 1)); echo "  PASS  $*"; }
fail() { checks=$((checks + 1)); fails=$((fails + 1)); echo "  FAIL  $*" >&2; }

command -v "$fpc" >/dev/null 2>&1 || { echo "ÐÏÔÒ¦ÂÅÎ fpc (ÚÍ¦ÎÎÁ FPC)" >&2; exit 1; }
[ -x "$bin" ] || env -u LC_ALL make -C tools/pascal bazar >/dev/null

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

command -v iconv >/dev/null 2>&1 || { echo "iconv is required for readable KOI8-U logs" >&2; exit 1; }

# bazar ¦ ÃÅÊ ÆÁÊÌ ÔÅÐÅÒ ÏÂÉÄ×Á KOI8-U, ÔÏÍÕ ×É×¦Ä Ú×¦ÒÑ¤ÍÏ ÄÏÓÌ¦×ÎÏ: ÍÅÖÁ
# ÐÅÒÅËÏÄÕ×ÁÎÎÑ ÔÕÔ Â¦ÌØÛÅ ÎÅ ÐÏÔÒ¦ÂÎÁ Ê ÌÉÛÅ ÒÏÚ×ÏÄÉÌÁ Â ÛÁÂÌÏÎ ¦Ú ×É×ÏÄÏÍ.
# ëÏÄ ×ÉÈÏÄÕ ËÏÍÁÎÄÉ ÚÂÅÒ¦ÇÁ¤ÔØÓÑ, ¦ÎÁËÛÅ `if out=$(...)` ÚÁ×ÖÄÉ ÂÁÞÉ× ÂÉ ÕÓÐ¦È.
run() {
  RC=0
  env -u LC_ALL "$@" >"$work/.last" 2>&1 || RC=$?
  if iconv -f KOI8-U -t UTF-8 <"$work/.last" >"$work/.display"; then
    cat "$work/.display" >&2
  else
    printf 'KOI8U_LOG_DECODE_FAILED\n' >&2
  fi
  cat "$work/.last"
  return $RC
}
src="$work/src"
mkdir -p "$src" "$work/variants"

cat > "$src/package.card" <<'EOF'
card=2
id=cli-smoke
version=1.0
title=CLI Smoke
licence=LicenseRef-VOLNOSTI
system=0.1
icon=icon.txt
run=smoke-app
hw=v1
EOF
# úÎÁÞÏË 32x32.
row=................................
: > "$src/icon.txt"
i=0
while [ "$i" -lt 32 ]; do printf '%s\n' "$row" >> "$src/icon.txt"; i=$((i + 1)); done
printf 'program smoke;\nbegin\n  WriteLn(1);\nend.\n' > "$src/smoke.lpr"

# èÅÛ ÄÖÅÒÅÌ ÄÏ ÚÂ¦ÒÏË: build ÎÅ ÍÁ¤ ÌÉÛÁÔÉ Î¦ÞÏÇÏ × ÔÅÃ¦ ÄÖÅÒÅÌ.
before=$(ls -A "$src" | tr '\n' ' ')

# 1. build ÚÂÉÒÁ¤, ÐÁËÕ¤, ÓÔÁ×ÉÔØ.
store="$work/store"
if out=$(run "$bin" build "$src" smoke.lpr --fpc "$fpc" --root "$store"); then
  pass 'build: ÕÓÐ¦È'
else
  fail "build ÚÁ×ÅÒÛÉ×ÓÑ ÐÏÍÉÌËÏÀ: $out"
fi
case $out in
  *'Ú¦ÂÒÁÎÏ: cli-smoke-1.0 ÄÌÑ x86-64-v1'*) pass 'build: ÐÏ×¦ÄÏÍÌÑ¤ ËÌÁÓ v1' ;;
  *) fail "build: ÎÅÍÁ¤ ÒÑÄËÁ ÐÒÏ ËÌÁÓ v1: $out" ;;
esac
ls -d "$store"/cli-smoke-1.0-* >/dev/null 2>&1 && pass 'build: ÐÁËÅÔ Õ ÓÈÏ×ÉÝ¦' ||
  fail 'build: ÐÁËÅÔÁ ÎÅÍÁ × ÓÈÏ×ÉÝ¦'
ls "$store"/.build-cache/v1-*.nar >/dev/null 2>&1 && pass 'build: NAR Õ .build-cache' ||
  fail 'build: ÎÅÍÁ NAR Õ .build-cache'
after=$(ls -A "$src" | tr '\n' ' ')
[ "$before" = "$after" ] && pass 'build: ÔÅËÁ ÄÖÅÒÅÌ ÂÅÚ ÚÁÌÉÛË¦× (Â¦ÎÁÒÎÉË, meta)' ||
  fail "build: Õ ÄÖÅÒÅÌÁÈ ÌÉÛÉÌÏÓØ ÚÁÊ×Å: ÄÏ=[$before] Ð¦ÓÌÑ=[$after]"

# 2. ðÏ×ÔÏÒÎÁ ÚÂ¦ÒËÁ ÂÅÒÅ ËÅÛ.
if out=$(run "$bin" build "$src" smoke.lpr --fpc "$fpc" --root "$store"); then
  case $out in
    *'ËÅÛ: v1-'*) pass 'build: ÐÏ×ÔÏÒÎÉÊ ÚÁÐÕÓË ÂÅÒÅ ËÅÛ' ;;
    *) fail "build: ÐÏ×ÔÏÒÎÉÊ ÚÁÐÕÓË ÎÅ Ú ËÅÛÕ: $out" ;;
  esac
  case $out in
    *'FPC'*'ËÏÍÐ¦ÌÑÃ'*|*'Compiling'*) fail "build: ÐÏ×ÔÏÒÎÉÊ ÚÁÐÕÓË ÚÎÏ×Õ ËÏÍÐ¦ÌÀ¤: $out" ;;
    *) pass 'build: ÐÏ×ÔÏÒÎÉÊ ÚÁÐÕÓË ÎÅ ×ÉËÌÉËÁ¤ ËÏÍÐ¦ÌÑÔÏÒ' ;;
  esac
else
  fail "ÐÏ×ÔÏÒÎÉÊ build ÚÁ×ÅÒÛÉ×ÓÑ ÐÏÍÉÌËÏÀ: $out"
fi

# 3. install --variants: ÂÅÚ ÇÏÔÏ×ÏÇÏ ×ÁÒ¦ÁÎÔÁ ¦ ÂÅÚ ÄÖÅÒÅÌ ÃÅ ×¦ÄÍÏ×Á, ÓÈÏ×ÉÝÅ ÎÅ ÓÔ×ÏÒÀ¤ÔØÓÑ.
store2="$work/store2"
if out=$(run "$bin" install --variants "$work/variants" cli-smoke-1.0 --root "$store2"); then
  fail "install --variants ÂÅÚ ×ÁÒ¦ÁÎÔÁ Ê ÄÖÅÒÅÌ ÍÁ× ×¦ÄÍÏ×ÉÔÉ: $out"
else
  pass 'install --variants: ÂÅÚ ×ÁÒ¦ÁÎÔÁ Ê ÄÖÅÒÅÌ ×¦ÄÍÏ×Á'
fi
[ ! -e "$store2" ] && pass 'install --variants: ×¦ÄÍÏ×Á Î¦ÞÏÇÏ ÎÅ ÓÔ×ÏÒÉÌÁ' ||
  fail 'install --variants: ×¦ÄÍÏ×Á ÓÔ×ÏÒÉÌÁ ÓÈÏ×ÉÝÅ'

# 4. ú --source/--project ÚÂÉÒÁ¤ Ú ÄÖÅÒÅÌ.
store3="$work/store3"
if out=$(run "$bin" install --variants "$work/variants" cli-smoke-1.0 \
    --source "$src" --project smoke.lpr --fpc "$fpc" --root "$store3"); then
  case $out in
    *'ÌÏËÁÌØÎÁ ÚÂ¦ÒËÁ Ú ÄÖÅÒÅÌ ÄÌÑ cli-smoke-1.0'*) pass 'install --variants: ÚÂÉÒÁ¤ Ú ÄÖÅÒÅÌ' ;;
    *) fail "install --variants: ÎÅÍÁ¤ ÏÚÎÁËÉ ÌÏËÁÌØÎÏ§ ÚÂ¦ÒËÉ: $out" ;;
  esac
  ls -d "$store3"/cli-smoke-1.0-* >/dev/null 2>&1 && pass 'install --variants: ÐÁËÅÔ Õ ÓÈÏ×ÉÝ¦' ||
    fail 'install --variants: ÐÁËÅÔÁ ÎÅÍÁ × ÓÈÏ×ÉÝ¦'
else
  fail "install --variants --source ÚÁ×ÅÒÛÉ×ÓÑ ÐÏÍÉÌËÏÀ: $out"
fi

# 4a. ìÏËÁÌØÎÏ Ú¦ÂÒÁÎÉÊ NAR ÎÅ ÍÁ¤ Ð¦ÄÐÉÓÕ ×ÉÄÁ×ÃÑ: --require-signature ¦ --hash ×¦ÄÈÉÌÑÀÔØÓÑ
#     ÄÏ ËÏÍÐ¦ÌÑÃ¦§, Î¦ÞÏÇÏ ÎÅ ÓÔÁ×ÉÔØÓÑ.
mkdir "$work/keys"
rc=0
out=$(run "$bin" install --variants "$work/variants" cli-smoke-1.0 --source "$src" --project smoke.lpr \
  --fpc "$fpc" --trusted-keys "$work/keys" --require-signature --root "$work/store8") || rc=$?
[ "$rc" -ne 0 ] && pass 'install --variants --require-signature: ÌÏËÁÌØÎÁ ÚÂ¦ÒËÁ ×¦ÄÈÉÌÅÎÁ' ||
  fail "ÌÏËÁÌØÎÁ ÚÂ¦ÒËÁ ÂÅÚ Ð¦ÄÐÉÓÕ ÐÒÏÊÛÌÁ ÐÏÐÒÉ --require-signature: $out"
case $out in
  *'×¦ÄÍÏ×Á ÞÅÒÅÚ --require-signature'*) pass 'ÌÏËÁÌØÎÁ ÚÂ¦ÒËÁ: ÐÒÉÞÉÎÁ ÐÒÏ Ð¦ÄÐÉÓ' ;;
  *) fail "ÌÏËÁÌØÎÁ ÚÂ¦ÒËÁ: ÐÒÉÞÉÎÁ ÎÅ ÐÒÏ Ð¦ÄÐÉÓ: $out" ;;
esac
[ ! -e "$work/store8" ] && pass '×¦ÄÍÏ×Á ÞÅÒÅÚ Ð¦ÄÐÉÓ Î¦ÞÏÇÏ ÎÅ ÓÔ×ÏÒÉÌÁ' || fail '×¦ÄÍÏ×Á ÞÅÒÅÚ Ð¦ÄÐÉÓ ÓÔ×ÏÒÉÌÁ ÓÈÏ×ÉÝÅ'
rc=0
out=$(run "$bin" install --variants "$work/variants" cli-smoke-1.0 --source "$src" --project smoke.lpr \
  --fpc "$fpc" --hash abcdef0 --root "$work/store9") || rc=$?
[ "$rc" -ne 0 ] && pass 'install --variants --hash: ÌÏËÁÌØÎÁ ÚÂ¦ÒËÁ ×¦ÄÈÉÌÅÎÁ' ||
  fail "ÌÏËÁÌØÎÁ ÚÂ¦ÒËÁ ÐÒÏÊÛÌÁ ÐÏÐÒÉ --hash: $out"
[ ! -e "$work/store9" ] && pass '×¦ÄÍÏ×Á ÞÅÒÅÚ --hash Î¦ÞÏÇÏ ÎÅ ÓÔ×ÏÒÉÌÁ' || fail '×¦ÄÍÏ×Á ÞÅÒÅÚ --hash ÓÔ×ÏÒÉÌÁ ÓÈÏ×ÉÝÅ'

# 5. ¶ÎÛÅ ¦Í'Ñ ÐÁËÅÔÁ, Î¦Ö Õ ÄÖÅÒÅÌÁÈ: ×¦ÄÍÏ×Á.
if out=$(run "$bin" install --variants "$work/variants" other-pkg-1.0 \
    --source "$src" --project smoke.lpr --fpc "$fpc" --root "$work/store4"); then
  fail "install --variants: ÞÕÖ¦ ÄÖÅÒÅÌÁ ÄÌÑ ¦ÎÛÏÇÏ ÐÁËÅÔÁ ÍÁÌÉ ×¦ÄÍÏ×ÉÔÉ: $out"
else
  case $out in
    *'ÏÞ¦ËÕ×Á×ÓÑ other-pkg-1.0'*) pass 'install --variants: ÄÖÅÒÅÌÁ ¦ÎÛÏÇÏ ÐÁËÅÔÁ ×¦ÄÈÉÌÅÎÏ' ;;
    *) fail "install --variants: ×¦ÄÍÏ×Á ÂÅÚ ÐÒÉÞÉÎÉ ÐÒÏ ÐÁËÅÔ: $out" ;;
  esac
fi

# 6. èÉÂÎ¦ ÐÏ¤ÄÎÁÎÎÑ ÐÁÒÁÍÅÔÒ¦×: ËÏÄ 2 (Usage) ÁÂÏ ÐÏÍÉÌËÁ, ¦ Î¦ÞÏÇÏ ÎÅ ÂÕÄÕ¤ÔØÓÑ.
expect_usage() {
  name=$1
  shift
  rc=0
  env -u LC_ALL "$bin" "$@" >/dev/null 2>&1 || rc=$?
  [ "$rc" -eq 2 ] && pass "$name: ËÏÄ 2" || fail "$name: ÏÞ¦ËÕ×Á×ÓÑ ËÏÄ 2, ÏÔÒÉÍÁÎÏ $rc"
}
expect_failure() {
  name=$1
  shift
  rc=0
  "$bin" "$@" >/dev/null 2>&1 || rc=$?
  [ "$rc" -ne 0 ] && pass "$name: ×¦ÄÍÏ×Á" || fail "$name: ÍÁ× ×¦ÄÍÏ×ÉÔÉ"
}
expect_usage '--source ÂÅÚ --variants' install x.nar --source "$src" --project smoke.lpr --root "$work/s5"
expect_usage '--fpc ÄÌÑ install ÂÅÚ --variants' install x.nar --fpc "$fpc" --root "$work/s5"
expect_usage 'build --hash' build "$src" smoke.lpr --hash abcdef0 --root "$work/s5"
expect_usage 'list --cpu-level' list --cpu-level v1 --root "$store"
expect_failure '--source ÂÅÚ --project' install --variants "$work/variants" p-1.0 --source "$src" --root "$work/s5"
expect_failure '×¦ÄÓÕÔÎ¦Ê ËÏÍÐ¦ÌÑÔÏÒ' build "$src" smoke.lpr --fpc "$work/ÎÅÍÁ/fpc" --root "$work/s6"
expect_failure 'ÐÒÏ¤ËÔ Ú¦ ÛÌÑÈÏÍ' build "$src" ../smoke.lpr --fpc "$fpc" --root "$work/s6"
# ëÌÁÓ v2, Á package.card ËÁÖÅ v1: Ã¦ÌØ ÍÁ¤ ÚÂ¦ÇÁÔÉÓÑ Ú ËÁÒÔËÏÀ.
rc=0
out=$(run "$bin" build "$src" smoke.lpr --cpu-level v2 --fpc "$fpc" --root "$work/s7") || rc=$?
[ "$rc" -ne 0 ] && pass 'build --cpu-level v2 ÄÌÑ hw=v1: ×¦ÄÍÏ×Á' || fail "build --cpu-level v2 ÄÌÑ hw=v1 ÍÁ× ×¦ÄÍÏ×ÉÔÉ: $out"
case $out in
  *'ÎÅ ÚÂ¦ÇÁ¤ÔØÓÑ Ú ×ÉÂÒÁÎÏÀ Ã¦ÌÌÀ'*) pass 'build: ×¦ÄÍÏ×Á ÓÁÍÅ ÞÅÒÅÚ ÒÏÚÂ¦ÖÎ¦ÓÔØ ËÌÁÓÕ Ú ËÁÒÔËÏÀ' ;;
  *) fail "build --cpu-level v2: ÐÒÉÞÉÎÁ ÎÅ ÐÒÏ ÒÏÚÂ¦ÖÎ¦ÓÔØ ËÌÁÓÕ: $out" ;;
esac
[ ! -e "$work/s7"/cli-smoke-1.0-* ] 2>/dev/null && pass 'build: ×¦ÄÍÏ×Á ÎÅ ÐÏÓÔÁ×ÉÌÁ ÐÁËÅÔ' ||
  fail 'build: ÐÁËÅÔ ÐÏÓÔÁ×ÌÅÎÏ ÐÏÐÒÉ ×¦ÄÍÏ×Õ'

after=$(ls -A "$src" | tr '\n' ' ')
[ "$before" = "$after" ] && pass 'Ð¦ÓÌÑ ×Ó¦È ÚÁÐÕÓË¦× ÔÅËÁ ÄÖÅÒÅÌ ÂÅÚ ÚÍ¦Î' ||
  fail "ÔÅËÁ ÄÖÅÒÅÌ ÚÍ¦ÎÉÌÁÓØ: ÄÏ=[$before] Ð¦ÓÌÑ=[$after]"

echo "ÐÅÒÅ×¦ÒÏË: $checks, ÎÅ×ÄÁÞ: $fails"
[ "$fails" -eq 0 ] || exit 1
echo BAZAR_BUILD_CLI_OK
