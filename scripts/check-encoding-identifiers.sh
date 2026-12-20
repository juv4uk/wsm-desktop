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
marker_four="${cp_prefix}$(printf '\\070\\065\\065')"
marker_five="${cp_prefix}$(printf '\\063\\060\\062\\061')"
marker_six="${cp_prefix}$(printf '\\061\\065\\064')"
marker_seven="${cp_prefix}$(printf '\\061\\060\\060\\060\\067')"
marker_eight="${cp_prefix}$(printf '\\061\\060\\060\\061\\067')"
marker_nine="${cp_prefix}$(printf '\\062\\060\\070\\066\\066')"
marker_ten="${cp_prefix}$(printf '\\062\\060\\070\\070\\060')"
marker_eleven="${cp_prefix}$(printf '\\062\\061\\060\\062\\065')"
marker_twelve="${cp_prefix}$(printf '\\062\\070\\065\\071\\065')"

bad=0
for marker in "$marker_one" "$marker_two" "$marker_three" "$marker_four" "$marker_five" "$marker_six" "$marker_seven" "$marker_eight" "$marker_nine" "$marker_ten" "$marker_eleven" "$marker_twelve"; do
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
