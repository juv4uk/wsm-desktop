#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Behavioral regression test for the read-only channel bootstrap reporter.
set -eu

ROOT="$(CDPATH= cd -P "$(dirname "$0")/.." && pwd)"
TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/wsm-channel-auth-test.XXXXXX")"
trap 'rm -rf "$TMP_ROOT"' EXIT HUP INT TERM

REPO="$TMP_ROOT/repository"
mkdir -p "$REPO/docs"
: > "$REPO/.guix-channel"
: > "$REPO/.guix-authorizations"
: > "$REPO/docs/GUIX-CHANNEL.md"

git -C "$REPO" init -q -b main
git -C "$REPO" config user.name "VOLNOSTI test"
git -C "$REPO" config user.email "volnosti-test@example.invalid"
git -C "$REPO" commit --allow-empty -qm "fixture"
git -C "$REPO" branch keyring

report="$(sh "$ROOT/scripts/check-channel-auth.sh" "$REPO")"
printf '%s\n' "$report" | grep -Fq 'channel-metadata: true'
printf '%s\n' "$report" | grep -Fq 'authorizations: true'
printf '%s\n' "$report" | grep -Fq 'channel-doc: true'
printf '%s\n' "$report" | grep -Fq 'keyring-branch: ["keyring"]'
printf '%s\n' "$report" | grep -Fq 'all artefacts present'
printf '%s\n' "$report" | grep -Fq 'authenticated: unknown by design'

rm "$REPO/.guix-authorizations"
report="$(sh "$ROOT/scripts/check-channel-auth.sh" "$REPO")"
printf '%s\n' "$report" | grep -Fq 'authorizations: false'
printf '%s\n' "$report" | grep -Fq 'missing before any authentication claim: authorizations'
printf '%s\n' "$report" | grep -Fq 'authenticated: unknown by design'

: > "$REPO/.guix-authorizations"
git -C "$REPO" branch -D keyring >/dev/null
report="$(sh "$ROOT/scripts/check-channel-auth.sh" "$REPO")"
printf '%s\n' "$report" | grep -Fq 'keyring-branch: []'
printf '%s\n' "$report" | grep -Fq 'missing before any authentication claim: keyring-branch'
printf '%s\n' "$report" | grep -Fq 'authenticated: unknown by design'

# A directory without a Git repository must report the missing keyring branch,
# not fail the diagnostic or claim authentication.
NO_GIT="$TMP_ROOT/no-git"
mkdir -p "$NO_GIT/docs"
: > "$NO_GIT/.guix-channel"
: > "$NO_GIT/.guix-authorizations"
: > "$NO_GIT/docs/GUIX-CHANNEL.md"
report="$(sh "$ROOT/scripts/check-channel-auth.sh" "$NO_GIT")"
printf '%s\n' "$report" | grep -Fq 'keyring-branch: []'
printf '%s\n' "$report" | grep -Fq 'missing before any authentication claim: keyring-branch'
printf '%s\n' "$report" | grep -Fq 'authenticated: unknown by design'

printf '%s\n' 'CHANNEL_AUTH_REPORT_SELFTEST_PASS'
