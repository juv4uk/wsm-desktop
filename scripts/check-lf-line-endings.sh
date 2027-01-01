#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Check LF in the Git index and working tree without rewriting file content.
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

grep -Fqx 'bazar/** text eol=lf' .gitattributes \
  || fail "Bazar text metadata must use LF"
grep -Fqx 'bazar/nar/** -text' .gitattributes \
  || fail "Bazar NAR archives must remain binary"

bad_bazar=$(git ls-files --eol -- bazar |
  grep -vE '(^|[[:space:]])bazar/nar/[^[:space:]]+\.nar\.xz$' |
  grep -E '(^|[[:space:]])(i|w)/-text([[:space:]]|$)' || true)
[ -z "$bad_bazar" ] || {
  printf '%s\n' 'LF_LINE_ENDINGS_FAIL: Bazar text metadata is marked binary:' >&2
  printf '%s\n' "$bad_bazar" >&2
  exit 1
}

bad=$(git ls-files --eol | grep -E '(^|[[:space:]])(i|w)/(crlf|mixed)([[:space:]]|$)' || true)
[ -z "$bad" ] || {
  printf '%s\n' 'LF_LINE_ENDINGS_FAIL: CRLF or mixed line endings found:' >&2
  printf '%s\n' "$bad" >&2
  exit 1
}

printf '%s\n' 'LF_LINE_ENDINGS_PASS: tracked text files use LF in the index and working tree'
