#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Reject legacy Cyrillic code-page identifiers from the tracked source tree.
set -eu
LC_ALL=C
export LC_ALL

root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
cd "$root"

# Construct forbidden markers so this guard never contains the identifiers it rejects.
cp_prefix=$(printf '\143\160')
marker_one="${cp_prefix}$(printf '\061\062\065\061')"
marker_two="${cp_prefix}$(printf '\070\066\066')"
marker_three="${cp_prefix}$(printf '\070\070\065\071\137\065')"

bad=0
for marker in "$marker_one" "$marker_two" "$marker_three"; do
  status=0
  files=$(git grep -Il -i -F "$marker" -- . 2>/dev/null) || status=$?
  case "$status" in
    0)
      echo "ENCODING_POLICY_FAIL: forbidden legacy code-page identifier found:" >&2
      printf '%s\n' "$files" >&2
      bad=$((bad + 1))
      ;;
    1)
      ;;
    *)
      echo "ENCODING_POLICY_ERROR: git grep failed with status $status" >&2
      exit 2
      ;;
  esac
done

if [ "$bad" -ne 0 ]; then
  exit 1
fi

echo "ENCODING_POLICY_PASS: no forbidden legacy code-page identifiers"
