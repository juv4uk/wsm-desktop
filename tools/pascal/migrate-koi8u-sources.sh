#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Mass conversion of tracked Free Pascal source files to the stock KOI8-U code page.
set -euo pipefail

repo_root="$(git rev-parse --show-toplevel)"
cd "$repo_root"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

changed=()
unsupported=()
already=0
protected=0
total=0
index=0

is_protected() {
  case "$1" in
    ui/src/vyshnia_m0.lpr|ui/src/vy_hw_*.pas|ui/src/vy_install_*.pas|wsm/systems/vyshnia.scm)
      return 0 ;;
    *)
      return 1 ;;
  esac
}

while IFS= read -r -d '' path; do
  total=$((total + 1))

  if is_protected "$path"; then
    protected=$((protected + 1))
    continue
  fi

  # A KOI8-U marker is the authoritative indication that this file has
  # already been converted; never run iconv on it a second time.
  if grep -aEiq '\{\$codepage[[:space:]]*(koi8-u|koi8u|cp21866)[[:space:]]*\}' "$path"; then
    already=$((already + 1))
    continue
  fi

  index=$((index + 1))
  staged="$tmp/$index"
  converted="$tmp/$index.koi8u"

  # Normalize any existing source-codepage pragma before converting.
  sed -E 's/\{\$codepage[[:space:]]+[^}]*\}/{$codepage koi8-u}/I' "$path" > "$staged"

  if ! iconv -f UTF-8 -t KOI8-U "$staged" > "$converted" 2>/dev/null; then
    unsupported+=("$path")
    continue
  fi

  if ! grep -aEiq '\{\$codepage[[:space:]]+' "$staged"; then
    { printf '{$codepage koi8-u}\n'; cat "$converted"; } > "$tmp/$index.final"
  else
    cp "$converted" "$tmp/$index.final"
  fi

  chmod --reference="$path" "$tmp/$index.final"
  cp "$tmp/$index.final" "$path"
  changed+=("$path")
done < <(git ls-files -z -- '*.pas' '*.pp' '*.lpr' '*.inc')

printf 'Pascal source files inspected: %d\n' "$total"
printf 'Already marked KOI8-U: %d\n' "$already"
printf 'Protected and untouched: %d\n' "$protected"
printf 'Converted in this run: %d\n' "${#changed[@]}"
printf 'Not converted (not valid UTF-8 / contains characters outside KOI8-U): %d\n' "${#unsupported[@]}"

if (("${#unsupported[@]}" > 0)); then
  printf '\nFiles needing explicit handling before full migration:\n'
  printf '  %s\n' "${unsupported[@]}"
fi

if (("${#changed[@]}" == 0)); then
  echo 'No new convertible files found.'
  exit 0
fi

git add -- "${changed[@]}"
git -c user.name='github-actions[bot]' \
    -c user.email='41898282+github-actions[bot]@users.noreply.github.com' \
    commit -m 'chore: перекодувати Pascal-джерела у KOI8-U'
git push origin "HEAD:agent/koi8u-mass-source-20261218"
