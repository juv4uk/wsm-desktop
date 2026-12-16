#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Read-only report of channel authentication bootstrap artefacts.
set -eu

root="${1:-.}"
present_meta=false
present_auth=false
present_doc=false

[ -f "$root/.guix-channel" ] && present_meta=true
[ -f "$root/.guix-authorizations" ] && present_auth=true
[ -f "$root/docs/GUIX-CHANNEL.md" ] && present_doc=true

if git -C "$root" rev-parse --git-dir >/dev/null 2>&1; then
  branches="$(git -C "$root" branch -a --format='%(refname:short)' |
    awk 'length($0) >= 7 && substr($0, length($0) - 6) == "keyring"')"
else
  branches=''
fi

branches_json="$(printf '%s\n' "$branches" | jq -c -R -s 'split("\n") | map(select(length > 0))')"
missing_json="$(jq -n \
  --argjson metadata "$present_meta" \
  --argjson authorizations "$present_auth" \
  --argjson doc "$present_doc" \
  --argjson branches "$branches_json" \
  '[
    (if $metadata then empty else "channel-metadata" end),
    (if $authorizations then empty else "authorizations" end),
    (if $doc then empty else "channel-doc" end),
    (if ($branches|length) > 0 then empty else "keyring-branch" end)
  ]')"

printf 'check-channel-artifacts: channel-metadata: %s\n' "$present_meta"
printf 'check-channel-artifacts: authorizations: %s\n' "$present_auth"
printf 'check-channel-artifacts: channel-doc: %s\n' "$present_doc"
printf 'check-channel-artifacts: keyring-branch: %s\n' "$branches_json"

if [ "$(printf '%s' "$missing_json" | jq 'length')" -gt 0 ]; then
  missing="$(printf '%s' "$missing_json" | jq -r 'join(", ")')"
  printf 'check-channel-artifacts: missing before any authentication claim: %s\n' "$missing"
else
  printf '%s\n' 'check-channel-artifacts: all artefacts present; run `guix git authenticate` to decide authentication'
fi

printf '%s\n' 'check-channel-artifacts: authenticated: unknown by design'
