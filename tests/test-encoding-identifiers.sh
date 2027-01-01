#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Mutation test for the legacy code-page identifier guard.
set -eu
LC_ALL=C
export LC_ALL

root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM

repo="$tmp/repo"
mkdir -p "$repo/scripts"
cp "$root/scripts/check-encoding-identifiers.sh" "$repo/scripts/"
git -C "$repo" init -q
git -C "$repo" config user.name "Encoding policy test"
git -C "$repo" config user.email "encoding-policy-test@example.invalid"
printf 'program clean; begin end.\n' > "$repo/clean.pas"
git -C "$repo" add .
(
  cd "$repo"
  sh scripts/check-encoding-identifiers.sh
)

cp_prefix=$(printf '\143\160')
marker_one="${cp_prefix}$(printf '\061\062\065\061')"
marker_two="${cp_prefix}$(printf '\070\066\066')"
marker_three="${cp_prefix}$(printf '\070\070\065\071\137\065')"
index=0
for marker in "$marker_one" "$marker_two" "$marker_three"; do
  index=$((index + 1))
  printf '%s\n' "$marker" > "$repo/probe-$index.pas"
  git -C "$repo" add "probe-$index.pas"
  if (cd "$repo" && sh scripts/check-encoding-identifiers.sh >/dev/null 2>&1); then
    echo "ENCODING_POLICY_TEST_FAIL: mutation $index was not rejected" >&2
    exit 1
  fi
done

echo "ENCODING_POLICY_TEST_PASS: all legacy identifier mutations rejected"
