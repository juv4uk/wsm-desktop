#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# äÏ×ÏÄÉÔØ, ÝÏ codegen.sh ×ÉÑ×ÌÑ¤ Ò¦ÚÎ¦ stdout, stderr ¦ ÓÔ×ÏÒÅÎ¦ ÆÁÊÌÉ.
set -eu

# KOI8-U: grep Ñƒ Ð»Ð¾ÐºÐ°Ð»Ñ– UTF-8 Ð²Ð²Ð°Ð¶Ð°Ñ” ÐºÐ¸Ñ€Ð¸Ð»Ð¸Ñ†ÑŽ Ð´Ð²Ñ–Ð¹ÐºÐ¾Ð²Ð¸Ð¼ Ñ‚ÐµÐºÑÑ‚Ð¾Ð¼
# Ñ– Ð´Ñ€ÑƒÐºÑƒÑ” Â«binary file matchesÂ» Ð·Ð°Ð¼Ñ–ÑÑ‚ÑŒ Ð·Ð±Ñ–Ð³Ñƒ. C-Ð»Ð¾ÐºÐ°Ð»ÑŒ Ñ†ÑŒÐ¾Ð³Ð¾ Ð½Ðµ Ñ€Ð¾Ð±Ð¸Ñ‚ÑŒ.
export LC_ALL=C

script_dir=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
codegen="$script_dir/codegen.sh"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT HUP INT TERM
mkdir -p "$work/fixtures"
cat > "$work/fixtures/probe.pas" <<'PAS'
{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode objfpc}{$H-}
program probe;
begin
end.
PAS

# ð¦ÄÓÔÁ×Î¦ ËÏÍÐ¦ÌÑÔÏÒÉ ¦ÚÏÌÀÀÔØ ÐÅÒÅ×¦ÒËÕ ÓÁÍÏÇÏ ÒÕÛ¦Ñ ×¦Ä ÍÏÖÌÉ×ÏÓÔÅÊ ÍÏ×É.
# ·ÈÎ¦ ÒÅÚÕÌØÔÁÔÉ ¤ ×ÉËÏÎÕ×ÁÎÉÍÉ ÐÒÏÇÒÁÍÁÍÉ Ú ÏÄÎÁËÏ×ÉÍ ËÏÄÏÍ ×ÉÈÏÄÕ 7.
cat > "$work/fpc" <<'FPC'
#!/bin/sh
set -eu
out=
for arg in "$@"; do
  case "$arg" in -o*) out=${arg#-o} ;; esac
done
[ -n "$out" ] || exit 64
cat > "$out" <<'PROGRAM'
#!/bin/sh
printf 'same stdout\n'
printf 'same stderr\n' >&2
printf 'same file bytes\n' > result.bin
exit 7
PROGRAM
chmod +x "$out"
FPC

cat > "$work/kistochka" <<'KISTOCHKA'
#!/bin/sh
set -eu
out=
while [ "$#" -gt 0 ]; do
  if [ "$1" = '-o' ]; then
    shift
    out=$1
  fi
  shift
done
[ -n "$out" ] || exit 64
case "${CODEGEN_TEST_MODE:-same}" in
  same)
    cat > "$out" <<'PROGRAM'
#!/bin/sh
printf 'same stdout\n'
printf 'same stderr\n' >&2
printf 'same file bytes\n' > result.bin
exit 7
PROGRAM
    ;;
  stdout)
    cat > "$out" <<'PROGRAM'
#!/bin/sh
printf 'different stdout\n'
printf 'same stderr\n' >&2
printf 'same file bytes\n' > result.bin
exit 7
PROGRAM
    ;;
  stderr)
    cat > "$out" <<'PROGRAM'
#!/bin/sh
printf 'same stdout\n'
printf 'different stderr\n' >&2
printf 'same file bytes\n' > result.bin
exit 7
PROGRAM
    ;;
  file)
    cat > "$out" <<'PROGRAM'
#!/bin/sh
printf 'same stdout\n'
printf 'same stderr\n' >&2
printf 'different file bytes\n' > result.bin
exit 7
PROGRAM
    ;;
  *) exit 65 ;;
esac
chmod +x "$out"
KISTOCHKA
chmod +x "$work/fpc" "$work/kistochka"

run_case() {
  mode=$1
  expected=$2
  log="$work/$mode.log"
  rc=0
  if CODEGEN_TEST_MODE="$mode" sh "$codegen" "$work/kistochka" "$work/fpc" "$work/fixtures" >"$log" 2>&1; then
    rc=0
  else
    rc=$?
  fi
  [ "$rc" -eq "$expected" ] || {
    echo "FAIL: mode=$mode expected exit=$expected, got=$rc" >&2
    cat "$log" >&2
    exit 1
  }
}

run_case same 0
run_case stdout 1
grep -F 'stdout differs' "$work/stdout.log" >/dev/null
run_case stderr 1
grep -F 'stderr differs' "$work/stderr.log" >/dev/null
run_case file 1
grep -F 'runtime files differ' "$work/file.log" >/dev/null

echo 'PASS: codegen differential harness detects stdout, stderr and file-result mismatches'
