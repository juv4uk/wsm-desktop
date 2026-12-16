#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Native runner check for the fixed H170 Free Guix package manifest.
set -eu

manifest="drivers/profiles/h170-free-packages.scm"
test -s "$manifest"

packages="$(
  awk '
    /specifications->manifest/ { inside = 1; next }
    inside { print }
    inside && /\\)\\)/ { exit }
  ' "$manifest" |
    sed -n 's/.*"\\([a-z0-9.+-]*\\)".*/\\1/p' |
    paste -sd ' ' -
)"
expected="linux-libre mesa vulkan-loader vulkan-tools pciutils usbutils alsa-utils ethtool nvme-cli smartmontools lm-sensors wsm-hwcheck-fpc wsm-classify-fpc wsm-partition-fpc wsm-profile-fpc wsm-preflight-fpc wsm-install-fpc"
[ "$packages" = "$expected" ] || {
  echo "H170 Free package set differs from the ratified list" >&2
  printf 'expected: %s\nactual:   %s\n' "$expected" "$packages" >&2
  exit 1
}

count="$(printf '%s\n' "$packages" | tr ' ' '\n' | sort -u | wc -l | tr -d ' ')"
[ "$count" = "17" ] || {
  echo "H170 Free manifest contains duplicate package names" >&2
  exit 1
}

for forbidden in wsm-tools linux-firmware nvidia-firmware nonguix nvda-580 intel-microcode; do
  if grep -Fq "\"$forbidden\"" "$manifest"; then
    echo "forbidden payload entered H170 Free manifest: $forbidden" >&2
    exit 1
  fi
done

grep -Fq '7.3.5' "$manifest"
grep -Fq 'ed7fb901fce31588bd12ab95adc36ebcb51bc8ea' "$manifest"
grep -Fq 'does not prove H170/GP107' "$manifest"
grep -Fq 'not a supported-hardware verdict' "$manifest"
grep -Fq 'build/evidence manifest' "$manifest"

echo "H170 Free package manifest: PASS (17 exact packages, no forbidden payload)"
