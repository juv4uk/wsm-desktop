#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
set -eu
exec python3 -c 'from wsm_install.cli import main; raise SystemExit(main())' "$@"
