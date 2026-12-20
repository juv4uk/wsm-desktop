#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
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
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}
program WindowManagerSentinelFixture;
begin end.
EOF
cat > "$repo/ascii.pas" <<'EOF'
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}
program NativeAscii;
begin end.
EOF
git -C "$repo" add .
(cd "$repo" && sh scripts/check-koi8u-display.sh)
{ printf '%s\n' '{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}'; printf "const S='"; printf '\246'; printf "';\n"; } > "$repo/native.pas"
git -C "$repo" add native.pas
(cd "$repo" && sh scripts/check-koi8u-display.sh)

# A wrong box glyph must be rejected under both KOI8-U and UTF-8 declarations.
for declaration in '{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}' '{$mode objfpc}{$H+}{$CODEPAGE UTF8}'; do
  { printf '%s\n' "$declaration"; printf "const S='"; printf '\342\225\225'; printf "';\n"; } > "$repo/bad.pas"
  git -C "$repo" add bad.pas
  if (cd "$repo" && sh scripts/check-koi8u-display.sh > "$tmp/out" 2>&1); then
    echo "KOI8U_DISPLAY_TEST_FAIL: corrupted glyph passed" >&2; exit 1
  fi
  grep -q 'U+2555' "$tmp/out" || { cat "$tmp/out" >&2; exit 1; }
  rm "$repo/bad.pas"; git -C "$repo" add -u
done

cat > "$repo/utf8.pas" <<'EOF'
{$mode objfpc}{$H+}{$CODEPAGE UTF8}
program Utf8Boundary;
const S='і';
begin end.
EOF
git -C "$repo" add -A
(cd "$repo" && sh scripts/check-koi8u-display.sh)
printf '\377\n' >> "$repo/utf8.pas"; git -C "$repo" add utf8.pas
if (cd "$repo" && sh scripts/check-koi8u-display.sh > "$tmp/out" 2>&1); then
  echo "KOI8U_DISPLAY_TEST_FAIL: invalid UTF-8 passed" >&2; exit 1
fi

cat > "$repo/comment-only.pas" <<'EOF'
// {$CODEPAGE UTF8}
const S = 'і';
begin end.
EOF
git -C "$repo" add comment-only.pas
if (cd "$repo" && sh scripts/check-koi8u-display.sh > "$tmp/out" 2>&1); then
  echo "KOI8U_DISPLAY_TEST_FAIL: commented directive was accepted" >&2; exit 1
fi
grep -q 'without an active codepage directive' "$tmp/out" || { cat "$tmp/out" >&2; exit 1; }
echo "KOI8U_DISPLAY_TEST_PASS: corrupted glyphs and mixed encodings rejected"
