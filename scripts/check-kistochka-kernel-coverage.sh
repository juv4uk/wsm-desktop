#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Report the fail-closed Kistochka parser coverage over the real kernel corpus.
set -Eeuo pipefail

if [[ $# -ne 1 ]]; then
  printf 'usage: %s PATH_TO_KISTOCHKA\n' "$0" >&2
  exit 2
fi

compiler=$1
if [[ $compiler != /* ]]; then
  compiler="$PWD/$compiler"
fi
if [[ ! -x $compiler ]]; then
  printf 'Kistochka executable is missing or not executable: %s\n' "$compiler" >&2
  exit 2
fi

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
repo_root=$(cd -- "$script_dir/.." && pwd)
kernel_dir="$repo_root/kernel/src"

shopt -s nullglob
sources=( "$kernel_dir"/*.pas "$kernel_dir"/*.lpr )
if (( ${#sources[@]} == 0 )); then
  printf 'Kistochka kernel-source corpus is empty: %s\n' "$kernel_dir" >&2
  exit 2
fi

accepted=0
total=0
for source in "${sources[@]}"; do
  total=$((total + 1))
  if output=$("$compiler" "$source" 2>&1); then
    if [[ $output == 'Kistochka: syntax accepted' ]]; then
      accepted=$((accepted + 1))
      printf 'PASS: %s\n' "${source#"$repo_root"/}"
    else
      printf 'UNEXPECTED: %s — exit 0 with output: %s\n' \
        "${source#"$repo_root"/}" "$output" >&2
      exit 1
    fi
  else
    printf 'NOT_YET: %s — %s\n' "${source#"$repo_root"/}" "$output"
  fi
done

printf 'Kistochka kernel-source coverage: %d/%d\n' "$accepted" "$total"
if (( accepted < 6 )); then
  printf 'Kistochka kernel-source coverage regressed: need at least 6, got %d\n' \
    "$accepted" >&2
  exit 1
fi
