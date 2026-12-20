#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# 5@52V@OT LF C Git index V @>1>G><C 45@52V; 40=V D09;V2 =5 ?5@5:>4>2CT.
set -eu

root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd -P)
cd "$root"
export LC_ALL=C

fail() {
  printf 'LF_LINE_ENDINGS_FAIL: %s\n' "$1" >&2
  exit 1
}

[ -f .gitattributes ] || fail ".gitattributes is missing"
[ -f .editorconfig ] || fail ".editorconfig is missing"
grep -Fqx '* text=auto eol=lf' .gitattributes \
  || fail ".gitattributes must force LF for text files"
grep -Fqx 'end_of_line = lf' .editorconfig \
  || fail ".editorconfig must require LF"

bad=$(git ls-files --eol | grep -E '(^|[[:space:]])(i|w)/(crlf|mixed)([[:space:]]|$)' || true)
[ -z "$bad" ] || {
  printf '%s\n' 'LF_LINE_ENDINGS_FAIL: CRLF or mixed line endings found:' >&2
  printf '%s\n' "$bad" >&2
  exit 1
}

printf '%s\n' 'LF_LINE_ENDINGS_PASS: tracked text files use LF in the index and working tree'
