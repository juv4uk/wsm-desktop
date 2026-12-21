#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Positive and negative fixtures for every protected Ukrainian display mapping.
set -eu
LC_ALL=C; export LC_ALL
root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT HUP INT TERM
repo="$tmp/repo"; mkdir -p "$repo/scripts" "$repo/tools/encoding/maps"
cp "$root/scripts/check-koi8u-display.sh" "$repo/scripts/"
cp "$root/tools/encoding/maps/koi8u-display-conflicts.tsv" "$repo/tools/encoding/maps/"
git -C "$repo" init -q
git -C "$repo" config user.name "WSM encoding test"
git -C "$repo" config user.email "encoding-test@example.invalid"

mkdir -p "$repo/ui/src"
cat > "$repo/ui/src/vy_wm.pas" <<'EOF'
{$mode objfpc}{$H+}{$CODEPAGE UTF8}
program WindowManagerSentinelFixture;
begin end.
EOF
cat > "$repo/ascii.pas" <<'EOF'
{$mode objfpc}{$H+}{$CODEPAGE UTF8}
program NativeAscii;
begin end.
EOF

koi_decl='{$mode objfpc}{$H+}{$CODEPAGE UTF8}'
utf8_decl='{$mode objfpc}{$H+}{$CODEPAGE UTF8}'
native_bytes=''
utf8_bytes=''
wrong_bytes=''
wrong_codes=''

while IFS=';' read -r byte good goodhex goodoct wrong wronghex wrongoct; do
  case "$byte" in ""|'#'*) continue;; esac
  value=$(printf '%d' "0x$byte")
  native_bytes="${native_bytes}\\$(printf '%03o' "$value")"
  utf8_bytes="${utf8_bytes}$goodoct"
  wrong_bytes="${wrong_bytes}$wrongoct"
  wrong_codes="$wrong_codes $wrong"
done < "$root/tools/encoding/maps/koi8u-display-conflicts.tsv"

write_source() {
  declaration=$1
  output=$2
  bytes=$3
  {
    printf '%s\n' "$declaration"
    printf "const S='"
    printf '%b' "$bytes"
    printf "';\n"
    printf 'begin end.\n'
  } > "$output"
}

git -C "$repo" add .
write_source "$koi_decl" "$repo/native-all.pas" "$native_bytes"
write_source "$utf8_decl" "$repo/utf8-all.pas" "$utf8_bytes"
git -C "$repo" add native-all.pas utf8-all.pas
# Після міграції 2026-12-21 KOI8-U-байти в джерелі — це відмова, а не норма.
if (cd "$repo" && sh scripts/check-koi8u-display.sh > "$tmp/out" 2>&1); then
  echo "KOI8U_DISPLAY_TEST_FAIL: KOI8-U fixture passed after the UTF-8 migration" >&2
  exit 1
fi
grep -Eq 'не читається як UTF-8|contains invalid bytes' "$tmp/out" || { cat "$tmp/out" >&2; exit 1; }
rm "$repo/native-all.pas"
git -C "$repo" add -u
(cd "$repo" && sh scripts/check-koi8u-display.sh)

# Every one of the eight wrong glyphs must be refused under both declarations.
for declaration in "$koi_decl" "$utf8_decl"; do
  write_source "$declaration" "$repo/bad-all.pas" "$wrong_bytes"
  git -C "$repo" add bad-all.pas
  if (cd "$repo" && sh scripts/check-koi8u-display.sh > "$tmp/out" 2>&1); then
    echo "KOI8U_DISPLAY_TEST_FAIL: corrupted glyphs passed" >&2
    exit 1
  fi
  for codepoint in $wrong_codes; do
    grep -Fq "$codepoint" "$tmp/out" || {
      cat "$tmp/out" >&2
      echo "KOI8U_DISPLAY_TEST_FAIL: guard did not identify $codepoint" >&2
      exit 1
    }
  done
  rm "$repo/bad-all.pas"
  git -C "$repo" add -u
done

# Invalid UTF-8 must not pass a source that explicitly declares UTF-8.
write_source "$utf8_decl" "$repo/invalid-utf8.pas" "plain-ascii"
printf '\377\n' >> "$repo/invalid-utf8.pas"
git -C "$repo" add invalid-utf8.pas
if (cd "$repo" && sh scripts/check-koi8u-display.sh > "$tmp/out" 2>&1); then
  echo "KOI8U_DISPLAY_TEST_FAIL: invalid UTF-8 passed" >&2; exit 1
fi
grep -q 'declares UTF-8 but contains invalid bytes' "$tmp/out" || {
  cat "$tmp/out" >&2; exit 1;
}
rm "$repo/invalid-utf8.pas"
git -C "$repo" add -u

# A codepage declaration hidden in a comment is not an active declaration.
{
  printf '%s\n' '// {$CODEPAGE UTF8}'
  printf "const S='"
  printf '\321\226'
  printf "';\nbegin end.\n"
} > "$repo/comment-only.pas"
git -C "$repo" add comment-only.pas
if (cd "$repo" && sh scripts/check-koi8u-display.sh > "$tmp/out" 2>&1); then
  echo "KOI8U_DISPLAY_TEST_FAIL: commented directive was accepted" >&2; exit 1
fi
failure_output=$(cat "$tmp/out")
case "$failure_output" in
  *"UTF8_SOURCE_FAIL: comment-only.pas has non-ASCII content without an active codepage directive"*) ;;
  *)
    cat "$tmp/out" >&2
    echo "KOI8U_DISPLAY_TEST_FAIL: comment-only diagnostic is missing or incorrect" >&2
    exit 1
    ;;
esac
echo "KOI8U_DISPLAY_TEST_PASS: UTF-8 accepted, KOI8-U and all eight damaged glyphs rejected"
