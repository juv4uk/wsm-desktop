#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
set -eu
root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
exec sh "$root/scripts/check-koi8u-display.sh"
