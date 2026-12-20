#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Verify that the compiler it builds can rebuild the same compiler byte-for-byte.
set -eu

compiler=${1:?usage: $0 COMPILER [SOURCE_DIR]}
source_dir=${2:-kistochka}

case "$compiler" in
  /*) ;;
  *) compiler="$(CDPATH= cd -- "$(dirname -- "$compiler")" && pwd)/$(basename -- "$compiler")" ;;
esac
source_dir=$(CDPATH= cd -- "$source_dir" && pwd)

if [ ! -x "$compiler" ]; then
  echo "FAIL: Stage 0 compiler is not executable: $compiler" >&2
  exit 1
fi
if [ ! -f "$source_dir/kistochka.lpr" ]; then
  echo "FAIL: compiler source is missing: $source_dir/kistochka.lpr" >&2
  exit 1
fi

tmp_dir=$(mktemp -d)
trap 'rm -rf "$tmp_dir"' EXIT HUP INT TERM

# Stage 0 is the pinned FPC-built bootstrap compiler.
(
  cd "$source_dir"
  "$compiler" --diag -o "$tmp_dir/stage1" -Fu . kistochka.lpr
)
if [ ! -s "$tmp_dir/stage1" ]; then
  echo 'FAIL: Stage 0 did not produce Stage 1' >&2
  exit 1
fi
chmod +x "$tmp_dir/stage1"

# Stage 1 must run and rebuild the same source into Stage 2.
(
  cd "$source_dir"
  "$tmp_dir/stage1" --diag -o "$tmp_dir/stage2" -Fu . kistochka.lpr
)
if [ ! -s "$tmp_dir/stage2" ]; then
  echo 'FAIL: Stage 1 did not produce Stage 2' >&2
  exit 1
fi

if ! cmp -s "$tmp_dir/stage1" "$tmp_dir/stage2"; then
  echo 'FAIL: Stage 1 and Stage 2 differ' >&2
  sha256sum "$tmp_dir/stage1" "$tmp_dir/stage2" >&2
  cmp -l "$tmp_dir/stage1" "$tmp_dir/stage2" | head -20 >&2 || true
  exit 1
fi

bytes=$(wc -c < "$tmp_dir/stage1" | tr -d '[:space:]')
digest=$(sha256sum "$tmp_dir/stage1" | sed 's/ .*//')
echo "KISTOCHKA-STAGE-CHAIN-PASS bytes=$bytes sha256=$digest"
