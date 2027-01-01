#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Test UTF-8 boundaries, mixed encodings, corruption signatures, and stale trees.
set -eu
LC_ALL=C
export LC_ALL
root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
repo="$tmp/repo"
mkdir -p "$repo/scripts" "$repo/tools/pascal" "$repo/tools/encoding/maps"
cp "$root/scripts/check-encoding-tree.sh" "$repo/scripts/"
cp "$root/tools/pascal/wsm_encoding_scan.pas" "$repo/tools/pascal/"
cp "$root/tools/encoding/maps/koi8u-to-unicode.tsv" "$repo/tools/encoding/maps/"
cp "$root/tools/encoding/maps/koi8u-display-conflicts.tsv" "$repo/tools/encoding/maps/"
git -C "$repo" init -q
git -C "$repo" config user.name "WSM encoding test"
git -C "$repo" config user.email "encoding-test@example.invalid"
# The FPC KOI8-U wrapper materializes this compiler map in the current directory.
printf '21866.txt\ntools/pascal/21866.txt\n' > "$repo/.gitignore"
printf '\320\237\321\200\320\270\320\262\321\226\321\202\n' > "$repo/good.opaque"
printf 'good.md text eol=lf working-tree-encoding=KOI8-U\n' > "$repo/.gitattributes"
printf '\360\305\322\305\327\246\322\313\301\040\125\124\106\055\070\040\325\040\115\141\162\153\144\157\167\156\n' > "$repo/good.md"
printf 'additional UTF-8 text\n' > "$repo/good-opaque.opaque"
git -C "$repo" add .
(cd "$repo" && sh scripts/check-encoding-tree.sh)

# Every text blob must be UTF-8, even when its extension is not a known boundary.
printf '\362\305\244\323\324\322\n' > "$repo/raw-koi8u.opaque"
git -C "$repo" add raw-koi8u.opaque
if (cd "$repo" && sh scripts/check-encoding-tree.sh > "$tmp/out" 2>&1); then
  echo "ENCODING_SCAN_TEST_FAIL: raw KOI8-U in text file passed" >&2; exit 1
fi
grep -Fq 'UTF8_BOUNDARY_NON_UTF8 raw-koi8u.opaque:1' "$tmp/out" || { cat "$tmp/out" >&2; exit 1; }
git -C "$repo" rm --cached -q raw-koi8u.opaque
rm -f "$repo/raw-koi8u.opaque"

# GitHub and interchange formats require UTF-8 blobs, never raw KOI8-U bytes.
printf '\362\305\244\323\324\322\n' > "$repo/bad-boundary.json"
git -C "$repo" add bad-boundary.json
if (cd "$repo" && sh scripts/check-encoding-tree.sh > "$tmp/out" 2>&1); then
  echo "ENCODING_SCAN_TEST_FAIL: raw KOI8-U in JSON boundary passed" >&2; exit 1
fi
grep -Fq 'UTF8_BOUNDARY_NON_UTF8 bad-boundary.json:1' "$tmp/out" || { cat "$tmp/out" >&2; exit 1; }
git -C "$repo" rm --cached -q bad-boundary.json
rm -f "$repo/bad-boundary.json"
printf '\303\262\303\205\302\244\303\223\303\224\303\222\n' > "$repo/bad-mojibake.txt"
git -C "$repo" add bad-mojibake.txt
if (cd "$repo" && sh scripts/check-encoding-tree.sh > "$tmp/out" 2>&1); then
  echo "ENCODING_SCAN_TEST_FAIL: Latin-1 mojibake passed" >&2; exit 1
fi
grep -Fq 'KOI8U_AS_LATIN1_MOJIBAKE bad-mojibake.txt:1' "$tmp/out" || { cat "$tmp/out" >&2; exit 1; }
git -C "$repo" rm --cached -q bad-mojibake.txt
rm -f "$repo/bad-mojibake.txt"

# A mixed file must inspect UTF-8-mojibake and raw KOI8-U lines independently.
printf '\303\262\303\205\302\244\303\223\303\224\303\222\n\362\305\244\323\324\322\n' > "$repo/mixed.txt"
git -C "$repo" add mixed.txt
if (cd "$repo" && sh scripts/check-encoding-tree.sh > "$tmp/out" 2>&1); then
  echo "ENCODING_SCAN_TEST_FAIL: mixed UTF-8/KOI8-U file passed" >&2; exit 1
fi
grep -Fq 'KOI8U_AS_LATIN1_MOJIBAKE mixed.txt:1' "$tmp/out" || { cat "$tmp/out" >&2; exit 1; }
grep -Fq 'raw_non_utf8=1' "$tmp/out" || { cat "$tmp/out" >&2; exit 1; }
git -C "$repo" rm --cached -q mixed.txt
rm -f "$repo/mixed.txt"

# UTF-8 Cyrillic embedded in a raw KOI8-U line must also be rejected.
printf '\320\237\321\200\320\270\320\262\321\226\321\202\362\305\244\323\324\322\n' > "$repo/mixed-same-line.txt"
git -C "$repo" add mixed-same-line.txt
if (cd "$repo" && sh scripts/check-encoding-tree.sh > "$tmp/out" 2>&1); then
  echo "ENCODING_SCAN_TEST_FAIL: same-line UTF-8 fragment passed" >&2; exit 1
fi
grep -Fq 'UTF8_FRAGMENT_IN_KOI8U_LINE mixed-same-line.txt:1' "$tmp/out" || { cat "$tmp/out" >&2; exit 1; }
git -C "$repo" rm --cached -q mixed-same-line.txt
rm -f "$repo/mixed-same-line.txt"

# UTF-8 mojibake caused by decoding the original UTF-8 bytes as Windows-1252.
printf '\303\220\342\200\235\303\220\302\276\303\220\302\262\303\220\302\276\303\220\302\264\303\220\302\270\303\220\302\274\303\220\302\276\n' > "$repo/bad-Windows1252.txt"
git -C "$repo" add bad-Windows1252.txt
if (cd "$repo" && sh scripts/check-encoding-tree.sh > "$tmp/out" 2>&1); then
  echo "ENCODING_SCAN_TEST_FAIL: Windows1252 mojibake passed" >&2; exit 1
fi
grep -Fq 'UTF8_MOJIBAKE_AS_Windows1252 bad-Windows1252.txt:1' "$tmp/out" || { cat "$tmp/out" >&2; exit 1; }
git -C "$repo" rm --cached -q bad-Windows1252.txt
rm -f "$repo/bad-Windows1252.txt"

# UTF-8 mojibake caused by decoding the original UTF-8 bytes as Windows-1251.
printf '\320\240\321\237\320\241\320\202\320\240\321\221\320\240\320\206\320\241\342\200\223\320\241\342\200\232\n' > "$repo/bad-Windows1251.txt"
git -C "$repo" add bad-Windows1251.txt
if (cd "$repo" && sh scripts/check-encoding-tree.sh > "$tmp/out" 2>&1); then
  echo "ENCODING_SCAN_TEST_FAIL: Windows1251 mojibake passed" >&2; exit 1
fi
grep -Fq 'UTF8_MOJIBAKE_AS_Windows1251 bad-Windows1251.txt:1' "$tmp/out" || { cat "$tmp/out" >&2; exit 1; }
git -C "$repo" rm --cached -q bad-Windows1251.txt
rm -f "$repo/bad-Windows1251.txt"
printf '\342\225\223\n\342\225\225\n\342\225\226\n\342\225\234\n\342\225\242\n\342\225\244\n\342\225\245\n\342\225\253\n' > "$repo/bad-glyph.txt"
git -C "$repo" add bad-glyph.txt
if (cd "$repo" && sh scripts/check-encoding-tree.sh > "$tmp/out" 2>&1); then
  echo "ENCODING_SCAN_TEST_FAIL: pseudo-graphic substitutions passed" >&2; exit 1
fi
grep -Fq 'KOI8U_PSEUDOGRAPHIC_SUBSTITUTE bad-glyph.txt:1' "$tmp/out" || { cat "$tmp/out" >&2; exit 1; }
grep -Fq 'KOI8U_PSEUDOGRAPHIC_SUBSTITUTE bad-glyph.txt:8' "$tmp/out" || { cat "$tmp/out" >&2; exit 1; }
grep -Fq 'findings=8 finding_lines=8' "$tmp/out" || { cat "$tmp/out" >&2; exit 1; }
git -C "$repo" rm --cached -q bad-glyph.txt
rm -f "$repo/bad-glyph.txt"

# U+FFFD replacement data is always rejected; keep the fixture as explicit bytes.
printf '\357\277\275\n' > "$repo/bad-replacement.txt"
git -C "$repo" add bad-replacement.txt
if (cd "$repo" && sh scripts/check-encoding-tree.sh > "$tmp/out" 2>&1); then
  echo "ENCODING_SCAN_TEST_FAIL: replacement character passed" >&2; exit 1
fi
grep -Fq 'UNICODE_REPLACEMENT_CHARACTER bad-replacement.txt:1' "$tmp/out" || { cat "$tmp/out" >&2; exit 1; }
git -C "$repo" rm --cached -q bad-replacement.txt
rm -f "$repo/bad-replacement.txt"

# Known binary formats are not UTF-8 text:
# - SENS .sens is physical T5M bytes, unlike human-readable .lisp source.
# - .binary is an explicit binary payload.
# - .pbm P4 stores a binary raster.
# - an extensionless ELF executable is identified by its magic bytes.
printf '\000\377\002\001' > "$repo/physical.sens"
printf '\000\377\002\001' > "$repo/archive.binary"
printf 'P4\n2 2\n\000\377' > "$repo/image.pbm"
printf 'P1\n2 2\n0 1 1 0\n' > "$repo/ascii-image.pbm"
printf '\177ELF\002\001\001\000' > "$repo/selftest-executable"
printf '(define (hello) "UTF-8 source")\n' > "$repo/source.lisp"
git -C "$repo" add physical.sens archive.binary image.pbm ascii-image.pbm selftest-executable source.lisp
(cd "$repo" && sh scripts/check-encoding-tree.sh)
git -C "$repo" rm --cached -q physical.sens archive.binary image.pbm ascii-image.pbm selftest-executable source.lisp
rm -f "$repo/physical.sens" "$repo/archive.binary" "$repo/image.pbm" "$repo/ascii-image.pbm" "$repo/selftest-executable" "$repo/source.lisp"

# SENS .lisp is text: the same raw bytes must still fail under this extension.
printf '\362\305\244\323\324\322\n' > "$repo/bad-source.lisp"
git -C "$repo" add bad-source.lisp
if (cd "$repo" && sh scripts/check-encoding-tree.sh > "$tmp/out" 2>&1); then
  echo "ENCODING_SCAN_TEST_FAIL: non-UTF-8 SENS Lisp source passed" >&2; exit 1
fi
grep -Fq 'UTF8_BOUNDARY_NON_UTF8 bad-source.lisp:1' "$tmp/out" || { cat "$tmp/out" >&2; exit 1; }
git -C "$repo" rm --cached -q bad-source.lisp
rm -f "$repo/bad-source.lisp"

# NUL bytes in a text-looking file must be reported, never counted as a skip.
printf 'text\000with\000NUL\n' > "$repo/bad-nul.txt"
git -C "$repo" add bad-nul.txt
if (cd "$repo" && sh scripts/check-encoding-tree.sh > "$tmp/out" 2>&1); then
  echo "ENCODING_SCAN_TEST_FAIL: NUL-containing text file was skipped" >&2; exit 1
fi
grep -Fq 'NUL_BYTE_IN_TEXT_FILE bad-nul.txt:0' "$tmp/out" || { cat "$tmp/out" >&2; exit 1; }
grep -Fq 'unscannable=1' "$tmp/out" || { cat "$tmp/out" >&2; exit 1; }
git -C "$repo" rm --cached -q bad-nul.txt
rm -f "$repo/bad-nul.txt"

# An oversized text blob must fail closed instead of disappearing from the scan.
dd if=/dev/zero of="$repo/oversized.txt" bs=1 count=0 seek=67108865 2>/dev/null
git -C "$repo" add oversized.txt
if (cd "$repo" && sh scripts/check-encoding-tree.sh > "$tmp/out" 2>&1); then
  echo "ENCODING_SCAN_TEST_FAIL: oversized text file was skipped" >&2; exit 1
fi
grep -Fq 'TEXT_FILE_TOO_LARGE oversized.txt:0' "$tmp/out" || { cat "$tmp/out" >&2; exit 1; }
git -C "$repo" rm --cached -q oversized.txt
rm -f "$repo/oversized.txt"

# A long replacement run must be detected in any text file, not only GRAMMAR.md.
: > "$repo/bad-question-placeholder.txt"
question_count=0
while [ "$question_count" -lt 8 ]; do
  printf '?' >> "$repo/bad-question-placeholder.txt"
  question_count=$((question_count + 1))
done
printf '\n' >> "$repo/bad-question-placeholder.txt"
git -C "$repo" add bad-question-placeholder.txt
if (cd "$repo" && sh scripts/check-encoding-tree.sh > "$tmp/out" 2>&1); then
  echo "ENCODING_SCAN_TEST_FAIL: replacement question marks passed" >&2; exit 1
fi
grep -Fq 'QUESTION_MARK_PLACEHOLDER bad-question-placeholder.txt:1' "$tmp/out" || { cat "$tmp/out" >&2; exit 1; }
git -C "$repo" rm --cached -q bad-question-placeholder.txt
rm -f "$repo/bad-question-placeholder.txt"

# Cyrillic interleaved with box/block glyphs is common mojibake after a bad code-page decode.
printf '\320\277\342\225\247\320\277\342\226\222\320\277\302\267\320\277\342\226\223\320\277\342\225\247\320\277\342\226\222\320\277\302\267\320\277\342\226\223\320\277\342\225\247\320\277\342\226\222\320\277\302\267\320\277\342\226\223\n' > "$repo/bad-interleaved-mojibake.txt"
git -C "$repo" add bad-interleaved-mojibake.txt
if (cd "$repo" && sh scripts/check-encoding-tree.sh > "$tmp/out" 2>&1); then
  echo "ENCODING_SCAN_TEST_FAIL: interleaved pseudo-graphic mojibake passed" >&2; exit 1
fi
grep -Fq 'INTERLEAVED_PSEUDOGRAPHIC_MOJIBAKE bad-interleaved-mojibake.txt:1' "$tmp/out" || { cat "$tmp/out" >&2; exit 1; }
git -C "$repo" rm --cached -q bad-interleaved-mojibake.txt
rm -f "$repo/bad-interleaved-mojibake.txt"

# Git stores a symlink target as a blob; its bytes must be checked as text.
ln -s "$(printf '\362\305\244\323\324\322')" "$repo/bad-symlink.png"
git -C "$repo" add bad-symlink.png
if (cd "$repo" && sh scripts/check-encoding-tree.sh > "$tmp/out" 2>&1); then
  echo "ENCODING_SCAN_TEST_FAIL: damaged symlink target was skipped" >&2; exit 1
fi
grep -Fq 'UTF8_BOUNDARY_NON_UTF8 wsm-symlink-targets/bad-symlink.png.target.txt:1' "$tmp/out" || { cat "$tmp/out" >&2; exit 1; }
git -C "$repo" rm --cached -q bad-symlink.png
rm -f "$repo/bad-symlink.png"

# Git LFS pointers do not contain the underlying text blob; fail rather than scan the pointer.
printf 'version https://git-lfs.github.com/spec/v1\noid sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\nsize 12\n' > "$repo/bad-lfs.txt"
git -C "$repo" add bad-lfs.txt
if (cd "$repo" && sh scripts/check-encoding-tree.sh > "$tmp/out" 2>&1); then
  echo "ENCODING_SCAN_TEST_FAIL: text Git LFS pointer was treated as scanned content" >&2; exit 1
fi
grep -Fq 'GIT_LFS_OBJECT_NOT_IN_GIT_BLOB bad-lfs.txt:1' "$tmp/out" || { cat "$tmp/out" >&2; exit 1; }
git -C "$repo" rm --cached -q bad-lfs.txt
rm -f "$repo/bad-lfs.txt"

# A binary-looking filename does not make a Git LFS text pointer scan-safe.
printf 'version https://git-lfs.github.com/spec/v1\noid sha256:bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb\nsize 12\n' > "$repo/bad-lfs.png"
git -C "$repo" add bad-lfs.png
if (cd "$repo" && sh scripts/check-encoding-tree.sh > "$tmp/out" 2>&1); then
  echo "ENCODING_SCAN_TEST_FAIL: binary-named Git LFS pointer was skipped" >&2; exit 1
fi
grep -Fq 'GIT_LFS_OBJECT_NOT_IN_GIT_BLOB bad-lfs.png:1' "$tmp/out" || { cat "$tmp/out" >&2; exit 1; }
git -C "$repo" rm --cached -q bad-lfs.png
rm -f "$repo/bad-lfs.png"

# Hidden text blobs are still text and must be scanned.
printf '\362\305\244\323\324\322\n' > "$repo/.hidden-corrupt.txt"
git -C "$repo" add .hidden-corrupt.txt
if (cd "$repo" && sh scripts/check-encoding-tree.sh > "$tmp/out" 2>&1); then
  echo "ENCODING_SCAN_TEST_FAIL: corrupted hidden text file was skipped" >&2; exit 1
fi
grep -Fq 'UTF8_BOUNDARY_NON_UTF8 .hidden-corrupt.txt:1' "$tmp/out" || { cat "$tmp/out" >&2; exit 1; }
git -C "$repo" rm --cached -q .hidden-corrupt.txt
rm -f "$repo/.hidden-corrupt.txt"

# Unicode filenames must survive Git tree listing without shell-quoted paths.
printf '\362\305\244\323\324\322\n' > "$repo/пошкоджене-кодування.opaque"
git -C "$repo" add -- "пошкоджене-кодування.opaque"
if (cd "$repo" && sh scripts/check-encoding-tree.sh > "$tmp/out" 2>&1); then
  echo "ENCODING_SCAN_TEST_FAIL: damaged UTF-8 filename entry passed" >&2; exit 1
fi
grep -Fq 'UTF8_BOUNDARY_NON_UTF8 пошкоджене-кодування.opaque:1' "$tmp/out" || { cat "$tmp/out" >&2; exit 1; }
git -C "$repo" rm --cached -q -- "пошкоджене-кодування.opaque"
rm -f "$repo/пошкоджене-кодування.opaque"

# Refuse a stale snapshot with unstaged tracked changes.
printf 'modified\n' >> "$repo/good.opaque"
if git -C "$repo" diff --quiet --; then
  echo "ENCODING_SCAN_TEST_FAIL: tracked fixture was not dirty" >&2; exit 1
fi
if (cd "$repo" && sh scripts/check-encoding-tree.sh > "$tmp/out" 2>&1); then
  echo "ENCODING_SCAN_TEST_FAIL: unstaged tracked change was not rejected" >&2; exit 1
fi
git -C "$repo" checkout -- good.opaque
git -C "$repo" diff --quiet -- || {
  echo "ENCODING_SCAN_TEST_FAIL: tracked fixture was not restored" >&2; exit 1
}

# Untracked source files must not silently disappear from the scan.
printf 'untracked\n' > "$repo/new-source.opaque"
[ -n "$(git -C "$repo" ls-files --others --exclude-standard)" ] || {
  echo "ENCODING_SCAN_TEST_FAIL: untracked fixture is not visible to Git" >&2; exit 1
}
if (cd "$repo" && sh scripts/check-encoding-tree.sh > "$tmp/out" 2>&1); then
  echo "ENCODING_SCAN_TEST_FAIL: untracked file was not rejected" >&2; exit 1
fi
rm -f "$repo/new-source.opaque"

# A gitlink is a foreign repository: the pin and the cleanliness of the checkout
# are ours to enforce, the bytes are not.
subrepo="$tmp/submodule"
mkdir -p "$subrepo"
git -C "$subrepo" init -q
git -C "$subrepo" config user.name "WSM submodule test"
git -C "$subrepo" config user.email "submodule-test@example.invalid"
printf 'submodule text\n' > "$subrepo/source.txt"
git -C "$subrepo" add source.txt
git -C "$subrepo" commit -qm "fixture"
git -c protocol.file.allow=always -C "$repo" submodule add -q "$subrepo" external-submodule
git -C "$repo" add .gitmodules external-submodule
(cd "$repo" && sh scripts/check-encoding-tree.sh)

# Damaged bytes inside the pinned foreign tree must NOT be reported: that tree is
# not ours to re-encode, and upstream keeps its own encoding policy.
git -C "$repo/external-submodule" config user.name "WSM submodule test"
git -C "$repo/external-submodule" config user.email "submodule-test@example.invalid"
printf '\362\305\244\323\324\322\n' > "$repo/external-submodule/bad-raw.opaque"
git -C "$repo/external-submodule" add bad-raw.opaque
git -C "$repo/external-submodule" commit -qm "damaged encoding fixture"
git -C "$repo" add external-submodule

# Foreign content that is not valid UTF-8 must NOT fail our scan: it is not
# ours to re-encode, and upstream keeps its own encoding policy.
if ! (cd "$repo" && sh scripts/check-encoding-tree.sh > "$tmp/out" 2>&1); then
  echo "ENCODING_SCAN_TEST_FAIL: pinned foreign content must not fail the scan" >&2
  cat "$tmp/out" >&2
  exit 1
fi
if grep -Fq 'bad-raw.opaque' "$tmp/out"; then
  echo "ENCODING_SCAN_TEST_FAIL: foreign blob was reported" >&2
  cat "$tmp/out" >&2
  exit 1
fi

# A gitlink that drifted from its checkout is still an error.
printf 'drift\n' > "$repo/external-submodule/drift.txt"
git -C "$repo/external-submodule" add drift.txt
git -C "$repo/external-submodule" commit -qm "drift"
if (cd "$repo" && sh scripts/check-encoding-tree.sh > "$tmp/out" 2>&1); then
  echo "ENCODING_SCAN_TEST_FAIL: submodule pin drift was not rejected" >&2; exit 1
fi
grep -Fq 'ENCODING_SCAN_ERROR' "$tmp/out" || { cat "$tmp/out" >&2; exit 1; }
git -C "$repo" add external-submodule
(cd "$repo" && sh scripts/check-encoding-tree.sh)

# A dirty submodule worktree is still an error.
printf 'dirty\n' >> "$repo/external-submodule/source.txt"
if (cd "$repo" && sh scripts/check-encoding-tree.sh > "$tmp/out" 2>&1); then
  echo "ENCODING_SCAN_TEST_FAIL: dirty submodule was not rejected" >&2; exit 1
fi
grep -Fq 'ENCODING_SCAN_ERROR' "$tmp/out" || { cat "$tmp/out" >&2; exit 1; }
git -C "$repo/external-submodule" checkout -q -- source.txt

# An untracked file inside a submodule is still an error.
printf 'untracked\n' > "$repo/external-submodule/untracked.txt"
if (cd "$repo" && sh scripts/check-encoding-tree.sh > "$tmp/out" 2>&1); then
  echo "ENCODING_SCAN_TEST_FAIL: untracked submodule file was not rejected" >&2; exit 1
fi
grep -Fq 'untracked files inside submodule' "$tmp/out" || { cat "$tmp/out" >&2; exit 1; }
rm -f "$repo/external-submodule/untracked.txt"

echo "ENCODING_SCAN_TEST_PASS: UTF-8 boundaries, mixed lines, placeholders, NUL, size, LFS, symlinks, foreign submodule pins, dirty and untracked trees"

