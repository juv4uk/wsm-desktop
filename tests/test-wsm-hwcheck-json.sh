#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Native parity test: compare the FPC report directly with the PCI sysfs source.
set -eu
export LC_ALL=C

binary="${1:-build/fpc/wsm_hwcheck}"
sysfs_root="${WSM_SYSFS_PCI_ROOT:-/sys/bus/pci/devices}"
test -x "$binary"
test -d "$sysfs_root"

tmpdir="$(mktemp -d "${TMPDIR:-/tmp}/wsm-hwcheck-parity.XXXXXX")"
trap 'rm -rf "$tmpdir"' EXIT HUP INT TERM
report="$tmpdir/report.json"
stderr_file="$tmpdir/stderr.txt"
expected="$tmpdir/sysfs-addresses.txt"
actual="$tmpdir/report-addresses.txt"
: > "$expected"

read_sysfs() {
  tr -d '\r\n' < "$1" 2>/dev/null || true
}

for device in "$sysfs_root"/*; do
  [ -d "$device" ] || continue
  vendor="$(read_sysfs "$device/vendor")"
  product="$(read_sysfs "$device/device")"
  [ -n "$vendor" ] || [ -n "$product" ] || continue
  basename "$device" >> "$expected"
done
sort -u "$expected" -o "$expected"

set +e
"$binary" > "$report" 2> "$stderr_file"
status=$?
set -e

jq -e 'type == "object" and (.devices | type == "array")' "$report" >/dev/null || {
  echo "wsm_hwcheck did not emit an object with a devices array" >&2
  cat "$stderr_file" >&2
  exit 1
}

case "$status" in
  0)
    [ -s "$expected" ] || {
      echo "wsm_hwcheck returned exit 0 although sysfs has no readable PCI devices" >&2
      exit 1
    }
    ;;
  4)
    [ ! -s "$expected" ] || {
      echo "wsm_hwcheck returned no-PCI exit 4 although sysfs has readable PCI devices" >&2
      exit 1
    }
    jq -e '(.devices | length == 0) and
      (.warnings | type == "array" and
       index("no PCI devices were readable from sysfs") != null)' "$report" >/dev/null || {
      echo "exit 4 requires an empty inventory and the explicit no-PCI warning" >&2
      exit 1
    }
    ;;
  *)
    echo "unexpected wsm_hwcheck exit code: $status" >&2
    cat "$stderr_file" >&2
    exit 1
    ;;
esac

jq -r '.devices[] | select(.bus == "pci") | .identity.local_path | split("/")[-1]' \
  "$report" | sort -u > "$actual"
cmp -s "$expected" "$actual" || {
  echo "FPC PCI address inventory differs from /sys/bus/pci/devices" >&2
  diff -u "$expected" "$actual" >&2 || true
  exit 1
}

category_for_class() {
  class="${1#0x}"
  case "$class" in
    03*) printf '%s' gpu ;;
    02*) printf '%s' network ;;
    04*) printf '%s' audio ;;
    01*) printf '%s' storage-controller ;;
    0c03*) printf '%s' usb-controller ;;
    *) printf '%s' other ;;
  esac
}

while IFS= read -r address || [ -n "$address" ]; do
  [ -n "$address" ] || continue
  device="$sysfs_root/$address"
  row_count="$(jq --arg address "$address" \
    '[.devices[] | select(.bus == "pci" and
      .identity.local_path == ("/bus/pci/devices/" + $address))] | length' "$report")"
  [ "$row_count" = "1" ] || {
    echo "expected exactly one FPC report row for PCI device $address; found $row_count" >&2
    exit 1
  }

  vendor="$(read_sysfs "$device/vendor")"
  product="$(read_sysfs "$device/device")"
  subsystem_vendor="$(read_sysfs "$device/subsystem_vendor")"
  subsystem_device="$(read_sysfs "$device/subsystem_device")"
  class_value="$(read_sysfs "$device/class")"
  expected_category="$(category_for_class "$class_value")"

  jq -e --arg address "$address" \
    --arg vendor "$vendor" \
    --arg product "$product" \
    --arg subvendor "$subsystem_vendor" \
    --arg subdevice "$subsystem_device" \
    --arg category "$expected_category" \
    '.devices[] |
      select(.bus == "pci" and
             .identity.local_path == ("/bus/pci/devices/" + $address)) |
      .device_id == ("pci-" + $address) and
      .discovery_status == "discovered" and
      .category == $category and
      .identity.vendor_id == $vendor and
      .identity.device_id == $product and
      (.identity.subsystem_vendor_id // "") == $subvendor and
      (.identity.subsystem_device_id // "") == $subdevice' \
    "$report" >/dev/null || {
      echo "FPC identity/category fields differ from sysfs for $address" >&2
      jq --arg address "$address" \
        '.devices[] | select(.identity.local_path == ("/bus/pci/devices/" + $address))' \
        "$report" >&2
      exit 1
    }

  if [ -L "$device/driver" ]; then
    expected_driver="$(basename "$(readlink "$device/driver")")"
    jq -e --arg address "$address" --arg driver "$expected_driver" \
      '.devices[] |
        select(.identity.local_path == ("/bus/pci/devices/" + $address)) |
        .driver.status == "bound" and .driver.module == $driver' \
      "$report" >/dev/null || {
        echo "FPC driver binding differs from sysfs for $address" >&2
        exit 1
      }
  else
    jq -e --arg address "$address" \
      '.devices[] |
        select(.identity.local_path == ("/bus/pci/devices/" + $address)) |
        .driver.status == "none-known"' "$report" >/dev/null || {
      echo "FPC reports a driver for unbound PCI device $address" >&2
      exit 1
    }
  fi
done < "$expected"

printf 'wsm_hwcheck sysfs parity: PASS (%s PCI devices, IDs/category/driver checked; exit %s)\n' \
  "$(wc -l < "$expected" | tr -d ' ')" "$status"
