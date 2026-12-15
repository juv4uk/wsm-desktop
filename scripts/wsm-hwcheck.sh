#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
set -eu
exec python3 -m wsm_hwcheck "$@"
