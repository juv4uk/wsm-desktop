#!/bin/sh
# SPDX-License-Identifier: LicenseRef-Volnist
# Окремий привілейований застосунок: підготовка диска за планом і згодою.
set -eu
exec python3 -c 'from wsm_install.apply import main; raise SystemExit(main())' "$@"
