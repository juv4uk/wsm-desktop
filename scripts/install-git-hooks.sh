#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Enable the repository's commit and push checks in this local clone.
set -eu

fail() {
    printf '%s\n' "WSM Git hooks: $1" >&2
    exit 1
}

repo_root=$(git rev-parse --show-toplevel 2>/dev/null) || fail "run this script inside a Git working tree"
hooks_dir="$repo_root/.githooks"
cleaner="$repo_root/scripts/clean-commit-message.sh"

[ -d "$hooks_dir" ] || fail ".githooks directory is missing"
[ -f "$cleaner" ] || fail "commit-message cleaner is missing"

for hook in pre-commit commit-msg pre-push
do
    [ -x "$hooks_dir/$hook" ] || fail "$hook is missing or not executable"
done

git -C "$repo_root" config --local core.hooksPath .githooks
configured=$(git -C "$repo_root" config --local --get core.hooksPath || true)
[ "$configured" = ".githooks" ] || fail "could not enable .githooks"

printf '%s\n' "WSM Git hooks enabled for $repo_root"
