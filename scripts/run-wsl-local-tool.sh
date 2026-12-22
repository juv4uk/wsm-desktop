#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI

tool=${1:-}
if [[ -z "$tool" ]]; then
  printf 'Usage: run-wsl-local-tool.sh TOOL [ARG... ]\n' >&2
  exit 2
fi
shift

case "$tool" in
  bazar|dd|gcc|iconv|jq|ld|make|mkfs.vfat|mcopy|nm|objcopy|ppcrosswasm32|ppcrossx64|qemu-img|qemu-system-x86_64|sha256sum|sgdisk|wsm-classify|xz|curl|fpc)
    ;;
  *)
    printf 'Unsupported local WSL tool: %s\n' "$tool" >&2
    exit 2
    ;;
esac

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P) || exit 2
# shellcheck disable=SC1090
. "$repo/scripts/activate-local-tools.sh" >/dev/null || exit $?

args=()
for arg in "$@"; do
  if [[ "$arg" =~ ^(-[[:alpha:]]+)?([[:alpha:]]):([\\/].*)$ ]]; then
    prefix=${BASH_REMATCH[1]}
    windows_path=${BASH_REMATCH[2]}:${BASH_REMATCH[3]}
    linux_path=$(wslpath -u "$windows_path") || exit $?
    args+=("${prefix}${linux_path}")
  else
    args+=("$arg")
  fi
done

"$tool" "${args[@]}"