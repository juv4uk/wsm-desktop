#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
set -euo pipefail

readonly expected_refs=(
  'actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1'
  'actions/checkout@fbc6f3992d24b796d5a048ff273f7fcc4a7b6c09'
  'actions/upload-artifact@cf430e030ddbb5b0abf93d22962f4752f3646cd9'
  'actions/download-artifact@9000827ccba6bdab643e8b6fd33ac0654aef8333'
)

mapfile -t actual_refs < <(
  grep -RhoE 'uses: actions/(checkout|upload-artifact|download-artifact)@[^[:space:]]+' .github/workflows \
    | sed 's/^[[:space:]]*uses: //' \
    | sort -u
)

if ((${#actual_refs[@]} == 0)); then
  printf '%s\n' 'no official action references found' >&2
  exit 1
fi

for ref in "${actual_refs[@]}"; do
  case " ${expected_refs[*]} " in
    *" $ref "*) ;;
    *)
      printf 'unexpected or floating action reference: %s\n' "$ref" >&2
      exit 1
      ;;
  esac
done

if grep -RInE 'uses: actions/(checkout|upload-artifact|download-artifact)@v[0-9]' .github/workflows; then
  printf '%s\n' 'floating official action tag found' >&2
  exit 1
fi

printf '%s\n' 'GITHUB_ACTION_PINS_PASS'
