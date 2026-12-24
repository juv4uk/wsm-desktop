#!/bin/sh
# Байти, а не локаль: джерела й документи - KOI8-U, і grep у UTF-8
# локалі вважав би їх двійковими (docs/encoding/KOI8U-MIGRATION-MAP.md).
LC_ALL=C; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Read-only report of channel bootstrap artefacts; never judges authentication.
set -eu

root=${1:-.}
present_meta=false
present_auth=false
present_doc=false
missing=''

[ -f "$root/.guix-channel" ] && present_meta=true
[ -f "$root/.guix-authorizations" ] && present_auth=true
[ -f "$root/docs/GUIX-CHANNEL.md" ] && present_doc=true

branches=''
if git -C "$root" rev-parse --git-dir >/dev/null 2>&1; then
  branch_list="$(git -C "$root" branch -a --format='%(refname:short)' 2>/dev/null)"
  while IFS= read -r branch; do
    case "$branch" in
      *keyring)
        if [ -n "$branches" ]; then
          branches="$branches, $branch"
        else
          branches="$branch"
        fi
        ;;
    esac
  done <<EOF
$branch_list
EOF
fi

append_missing() {
  if [ -n "$missing" ]; then
    missing="$missing, $1"
  else
    missing="$1"
  fi
}

[ "$present_meta" = true ] || append_missing channel-metadata
[ "$present_auth" = true ] || append_missing authorizations
[ "$present_doc" = true ] || append_missing channel-doc
[ -n "$branches" ] || append_missing keyring-branch

printf 'check-channel-artifacts: channel-metadata: %s\n' "$present_meta"
printf 'check-channel-artifacts: authorizations: %s\n' "$present_auth"
printf 'check-channel-artifacts: channel-doc: %s\n' "$present_doc"
printf 'check-channel-artifacts: keyring-branch: %s\n' "${branches:-false}"

if [ -n "$missing" ]; then
  printf 'check-channel-artifacts: missing before any authentication claim: %s\n' "$missing"
else
  printf '%s\n' 'check-channel-artifacts: all artefacts present; authentication remains NOT_VERIFIED'
fi

printf '%s\n' 'check-channel-artifacts: authenticated: unknown by design'
