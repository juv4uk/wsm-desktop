#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
#
# Перевірка пінів екосистеми з docs/ECOSYSTEM-PINS.md.
#
#   scripts/check-ecosystem-pins.sh           перевірити, що кожен пін існує
#   scripts/check-ecosystem-pins.sh --update  надрукувати чинні голови
#
# Скрипт нічого не оновлює сам: пін міняється рішенням, а не автоматикою.

set -eu

DOC="docs/ECOSYSTEM-PINS.md"
mode="${1:-check}"

if [ ! -f "$DOC" ]; then
    echo "FAIL: немає $DOC" >&2
    exit 1
fi

tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT

# пари «репозиторій коміт»: машинна форма refs/ecosystem.properties + таблиця в документі
if [ -f refs/ecosystem.properties ]; then
    awk -F= '
        /^[A-Z_]+_REPO=/  { repo=$2; sub(/^.*github\.com\//, "", repo); sub(/\.git$/, "", repo); next }
        /^[A-Z_]+_COMMIT=/ { sha=$2; gsub(/[ \t\r]/, "", sha);
                             if (repo != "" && length(sha) == 40) print repo, sha }
    ' refs/ecosystem.properties >> "$tmp"
fi
awk -F'|' '
    {
        repo = $2; sha = $4
        gsub(/[` \t]/, "", repo)
        gsub(/[` \t]/, "", sha)
        if (repo ~ /^juv4uk\// && length(sha) == 40) print repo, sha
    }
' "$DOC" >> "$tmp"

sort -u "$tmp" -o "$tmp"

if [ ! -s "$tmp" ]; then
    echo "FAIL: у $DOC не знайдено жодного піна" >&2
    exit 1
fi

bad=0
total=0

while read -r repo sha; do
    [ -n "$repo" ] || continue
    total=$((total + 1))
    if [ "$mode" = "--update" ]; then
        heads=$(git ls-remote "https://github.com/$repo.git" 2>/dev/null || true)
        head=$(printf '%s\n' "$heads" | awk '$2 == "HEAD" {print $1}')
        if [ "$head" = "$sha" ]; then
            echo "OK    $repo  пін актуальний: $sha"
        else
            echo "STALE $repo  пін $sha, чинний HEAD $head"
        fi
    else
        # ls-remote показує лише гілки й теги, тому довільний коміт ним не
        # перевірити: пін на історичний коміт давав би хибний FAIL.
        if gh api "repos/$repo/commits/$sha" --jq .sha >/dev/null 2>&1; then
            echo "OK    $repo@$sha — коміт існує"
        else
            echo "FAIL  $repo@$sha — коміт не знайдено у віддаленому репозиторії"
            bad=$((bad + 1))
        fi
    fi
done < "$tmp"

if [ "$bad" -gt 0 ]; then
    echo "FAIL: $bad з $total пінів не перевірено" >&2
    exit 1
fi

echo "OK: перевірено пінів — $total"
