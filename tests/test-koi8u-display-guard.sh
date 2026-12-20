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

cat > "$repo/.gitattributes" <<'EOF'
*.pas text eol=lf working-tree-encoding=KOI8-U
*.lpr text eol=lf working-tree-encoding=KOI8-U
utf8-all.pas text eol=lf -working-tree-encoding
invalid-utf8.pas text eol=lf -working-tree-encoding
EOF

mkdir -p "$repo/ui/src" "$repo/ui/tests"
cat > "$repo/ui/src/vy_wm.pas" <<'EOF'
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}
program WindowManagerSentinelFixture;
begin end.
EOF
cat > "$repo/ascii.pas" <<'EOF'
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}
program NativeAscii;
begin end.
EOF

koi_decl='{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}'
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

write_source "$koi_decl" "$repo/ui/tests/vy_cmd_selftest.lpr" "$native_bytes"
git -C "$repo" add .
write_source "$koi_decl" "$repo/native-all.pas" "$native_bytes"
write_source "$utf8_decl" "$repo/utf8-all.pas" "$utf8_bytes"
git -C "$repo" add native-all.pas utf8-all.pas
(cd "$repo" && sh scripts/check-koi8u-display.sh)

# A native KOI8-U source without the Git display mapping must be refused.
cp "$repo/.gitattributes" "$tmp/gitattributes.good"
cat > "$repo/.gitattributes" <<'EOF'
*.pas text eol=lf -working-tree-encoding
*.lpr text eol=lf working-tree-encoding=KOI8-U
utf8-all.pas text eol=lf -working-tree-encoding
invalid-utf8.pas text eol=lf -working-tree-encoding
EOF
if (cd "$repo" && sh scripts/check-koi8u-display.sh > "$tmp/out" 2>&1); then
  echo "KOI8U_DISPLAY_TEST_FAIL: native Pascal without Git display mapping passed" >&2
  exit 1
fi
grep -q 'lacks working-tree-encoding=KOI8-U' "$tmp/out" || {
  cat "$tmp/out" >&2
  exit 1
}

# A UTF-8 Pascal island must opt out of KOI8-U transcoding.
cat > "$repo/.gitattributes" <<'EOF'
*.pas text eol=lf working-tree-encoding=KOI8-U
*.lpr text eol=lf working-tree-encoding=KOI8-U
invalid-utf8.pas text eol=lf -working-tree-encoding
EOF
if (cd "$repo" && sh scripts/check-koi8u-display.sh > "$tmp/out" 2>&1); then
  echo "KOI8U_DISPLAY_TEST_FAIL: UTF-8 Pascal island with KOI8-U filter passed" >&2
  exit 1
fi
grep -q 'declares UTF-8 but Git would transcode it as KOI8-U' "$tmp/out" || {
  cat "$tmp/out" >&2
  exit 1
}
cp "$tmp/gitattributes.good" "$repo/.gitattributes"


# Every one of the eight wrong glyphs must be refused under both declarations.
for declaration in "$koi_decl" "$utf8_decl"; do
  cp "$tmp/gitattributes.good" "$repo/.gitattributes"
  if [ "$declaration" = "$utf8_decl" ]; then
    printf 'bad-all.pas text eol=lf -working-tree-encoding\\n' >> "$repo/.gitattributes"
  fi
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
  cp "$tmp/gitattributes.good" "$repo/.gitattributes"
done

# Nested .lpr files are scanned too: this mirrors ui/tests/vy_cmd_selftest.lpr.
write_source "$koi_decl" "$repo/ui/tests/vy_cmd_selftest.lpr" "$wrong_bytes"
git -C "$repo" add ui/tests/vy_cmd_selftest.lpr
if (cd "$repo" && sh scripts/check-koi8u-display.sh > "$tmp/out" 2>&1); then
  echo "KOI8U_DISPLAY_TEST_FAIL: corrupted nested .lpr passed" >&2
  exit 1
fi
for codepoint in $wrong_codes; do
  grep -Fq "$codepoint" "$tmp/out" || {
    cat "$tmp/out" >&2
    echo "KOI8U_DISPLAY_TEST_FAIL: nested .lpr did not identify $codepoint" >&2
    exit 1
  }
done
write_source "$koi_decl" "$repo/ui/tests/vy_cmd_selftest.lpr" "$native_bytes"
git -C "$repo" add ui/tests/vy_cmd_selftest.lpr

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
grep -q 'without an active codepage directive' "$tmp/out" || {
  cat "$tmp/out" >&2; exit 1;
}
echo "KOI8U_DISPLAY_TEST_PASS: all eight damaged glyphs and encoding mismatches rejected"
