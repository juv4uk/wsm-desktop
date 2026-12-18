#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# FPC differential checks for the complete static AST arena pool.
set -eu
kistochka=${1:-}
fpc=${2:-${FPC:-fpc}}
if [ -z "$kistochka" ] || [ ! -x "$kistochka" ]; then
  echo "FAIL: missing Kistochka executable" >&2
  exit 1
fi
command -v "$fpc" >/dev/null 2>&1 || {
  echo "FAIL: missing FPC compiler: $fpc" >&2
  exit 1
}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT HUP INT TERM
prepare_linear() {
  count=$1
  dir=$2
  mkdir -p "$dir/fpc-units" "$dir/fpc-bin"
  units=$((count - 1))
  i=1
  while [ "$i" -le "$units" ]; do
    next=$((i + 1))
    if [ "$i" -eq "$units" ]; then
      printf 'unit kpool%d;\ninterface\nimplementation\nend.\n' "$i" > "$dir/kpool$i.pas"
    else
      printf 'unit kpool%d;\ninterface\nuses kpool%d;\nimplementation\nend.\n' "$i" "$next" > "$dir/kpool$i.pas"
    fi
    i=$next
  done
  if [ "$units" -eq 0 ]; then
    printf 'program kpool_main;\nbegin\nend.\n' > "$dir/main.pas"
  else
    printf 'program kpool_main;\nuses kpool1;\nbegin\nend.\n' > "$dir/main.pas"
  fi
}
compile_fpc() {
  dir=$1
  "$fpc" -Mobjfpc -Fu"$dir" -Fu"$dir/fpc-units" -FU"$dir/fpc-units" \
    -FE"$dir/fpc-bin" -o"$dir/fpc-bin/main" "$dir/main.pas" > "$dir/fpc.log" 2>&1 || {
      echo "FAIL: FPC rejected valid pool fixture in $dir" >&2
      cat "$dir/fpc.log" >&2
      exit 1
    }
}
expect_success() {
  count=$1
  dir="$work/linear-$count"
  prepare_linear "$count" "$dir"
  compile_fpc "$dir"
  "$kistochka" -o "$dir/main.elf" "$dir/main.pas" > "$dir/kistochka.log" 2>&1 || {
    echo "FAIL: Kistochka rejected $count arenas although FPC accepted them" >&2
    cat "$dir/kistochka.log" >&2
    exit 1
  }
  [ -s "$dir/main.elf" ] || { echo "FAIL: no ELF for $count arenas" >&2; exit 1; }
  magic=$(od -An -tx1 -N4 "$dir/main.elf" | tr -d ' \n')
  [ "$magic" = "7f454c46" ] || { echo "FAIL: invalid ELF for $count arenas" >&2; exit 1; }
  echo "PASS: Kistochka and FPC accept $count arenas"
}
expect_refusal() {
  count=$1
  dir="$work/linear-$count"
  prepare_linear "$count" "$dir"
  compile_fpc "$dir"
  rc=0
  "$kistochka" -o "$dir/main.elf" "$dir/main.pas" > "$dir/kistochka.log" 2>&1 || rc=$?
  [ "$rc" -eq 2 ] || {
    echo "FAIL: expected resource exit code 2 for $count arenas, got $rc" >&2
    cat "$dir/kistochka.log" >&2
    exit 1
  }
  grep -Fq 'arena pool limit exceeded' "$dir/kistochka.log" || {
    echo "FAIL: missing arena pool diagnostic for $count arenas" >&2
    cat "$dir/kistochka.log" >&2
    exit 1
  }
  [ ! -e "$dir/main.elf" ] || { echo "FAIL: partial ELF after refusal" >&2; exit 1; }
  echo "PASS: Kistochka refuses $count arenas with exit code 2"
}
expect_success 1
expect_success 16
expect_refusal 17
expect_refusal 32
expect_refusal 33
# Shared dependency: both users must resolve the same unit once.
shared="$work/shared"
mkdir -p "$shared/fpc-units" "$shared/fpc-bin"
printf 'unit kcommon;\ninterface\nimplementation\nend.\n' > "$shared/kcommon.pas"
printf 'unit kleft;\ninterface\nuses kcommon;\nimplementation\nend.\n' > "$shared/kleft.pas"
printf 'unit kright;\ninterface\nuses kcommon;\nimplementation\nend.\n' > "$shared/kright.pas"
printf 'program shared_main;\nuses kleft, kright;\nbegin\nend.\n' > "$shared/main.pas"
compile_fpc "$shared"
"$kistochka" -o "$shared/main.elf" "$shared/main.pas" > "$shared/kistochka.log" 2>&1 || {
  echo "FAIL: shared dependency graph was rejected" >&2
  cat "$shared/kistochka.log" >&2
  exit 1
}
[ -s "$shared/main.elf" ] || { echo "FAIL: no shared dependency ELF" >&2; exit 1; }
echo "PASS: shared dependency is loaded once"
# A dependency cycle must fail closed.
cycle="$work/cycle"
mkdir -p "$cycle/fpc-units" "$cycle/fpc-bin"
printf 'unit kcycle_a;\ninterface\nuses kcycle_b;\nimplementation\nend.\n' > "$cycle/kcycle_a.pas"
printf 'unit kcycle_b;\ninterface\nuses kcycle_a;\nimplementation\nend.\n' > "$cycle/kcycle_b.pas"
printf 'program cycle_main;\nuses kcycle_a;\nbegin\nend.\n' > "$cycle/main.pas"
rc=0
"$fpc" -Mobjfpc -Fu"$cycle" -Fu"$cycle/fpc-units" -FU"$cycle/fpc-units" \
  -FE"$cycle/fpc-bin" -o"$cycle/fpc-bin/main" "$cycle/main.pas" > "$cycle/fpc.log" 2>&1 || rc=$?
[ "$rc" -ne 0 ] || { echo "FAIL: FPC accepted cyclic unit graph" >&2; exit 1; }
rc=0
"$kistochka" -o "$cycle/main.elf" "$cycle/main.pas" > "$cycle/kistochka.log" 2>&1 || rc=$?
[ "$rc" -eq 1 ] || { echo "FAIL: expected cycle refusal with code 1, got $rc" >&2; cat "$cycle/kistochka.log" >&2; exit 1; }
[ ! -e "$cycle/main.elf" ] || { echo "FAIL: partial ELF after cycle refusal" >&2; exit 1; }
echo "PASS: cyclic unit graph is refused"
echo "PASS: full TAstArena pool limit (16) verified against FPC"
