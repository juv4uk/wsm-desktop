#!/bin/sh
# UTF-8, а не C: джерела вже UTF-8 (docs/encoding/KOI8U-MIGRATION-MAP.md),
# тож C-локаль більше не захищає grep, а навпаки ламає вивід програм:
# cwstring під LC_ALL=C транслітерує кирилицю в латинку, і grep не знаходить
# українського тексту в діагностиці.
LC_ALL=C.UTF-8; export LC_ALL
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
git -C "$REPO" add .guix-channel .guix-authorizations docs/GUIX-CHANNEL.md
git -C "$REPO" commit -qm "fixture"
git -C "$REPO" branch keyring

report="$(sh "$ROOT/scripts/check-channel-auth.sh" "$REPO")"
printf '%s\n' "$report" | grep -Fq 'channel-metadata: true'
printf '%s\n' "$report" | grep -Fq 'authorizations: true'
printf '%s\n' "$report" | grep -Fq 'channel-doc: true'
printf '%s\n' "$report" | grep -Fq 'keyring-branch: keyring'
printf '%s\n' "$report" | grep -Fq 'all artefacts present'
printf '%s\n' "$report" | grep -Fq 'authenticated: unknown by design'
[ -z "$(git -C "$REPO" status --porcelain)" ]

rm "$REPO/.guix-authorizations"
report="$(sh "$ROOT/scripts/check-channel-auth.sh" "$REPO")"
printf '%s\n' "$report" | grep -Fq 'authorizations: false'
printf '%s\n' "$report" | grep -Fq 'missing before any authentication claim: authorizations'

rm "$REPO/.guix-channel"
report="$(sh "$ROOT/scripts/check-channel-auth.sh" "$REPO")"
printf '%s\n' "$report" | grep -Fq 'channel-metadata: false'
printf '%s\n' "$report" | grep -Fq 'missing before any authentication claim: channel-metadata, authorizations'

: > "$REPO/.guix-channel"
: > "$REPO/.guix-authorizations"
rm "$REPO/docs/GUIX-CHANNEL.md"
report="$(sh "$ROOT/scripts/check-channel-auth.sh" "$REPO")"
printf '%s\n' "$report" | grep -Fq 'channel-doc: false'
printf '%s\n' "$report" | grep -Fq 'missing before any authentication claim: channel-doc'

: > "$REPO/docs/GUIX-CHANNEL.md"
git -C "$REPO" branch -D keyring >/dev/null
report="$(sh "$ROOT/scripts/check-channel-auth.sh" "$REPO")"
printf '%s\n' "$report" | grep -Fq 'keyring-branch: false'
printf '%s\n' "$report" | grep -Fq 'missing before any authentication claim: keyring-branch'

# A directory without Git metadata reports the missing branch without failing.
NO_GIT="$TMP_ROOT/no-git"
mkdir -p "$NO_GIT/docs"
: > "$NO_GIT/.guix-channel"
: > "$NO_GIT/.guix-authorizations"
: > "$NO_GIT/docs/GUIX-CHANNEL.md"
report="$(sh "$ROOT/scripts/check-channel-auth.sh" "$NO_GIT")"
printf '%s\n' "$report" | grep -Fq 'keyring-branch: false'
printf '%s\n' "$report" | grep -Fq 'authenticated: unknown by design'

# Keep ownership of the foreign distribution's installer upstream.
grep -Fq 'https://guix.gnu.org/guix-install.sh' "$ROOT/docs/UPSTREAMS.md"
[ ! -e "$ROOT/scripts/install-guix.sh" ]
[ ! -e "$ROOT/.github/workflows/guix-installer.yml" ]

printf '%s\n' 'CHANNEL_AUTH_REPORT_SELFTEST_PASS'
