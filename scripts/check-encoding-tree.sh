#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Scan canonical Git text blobs for valid UTF-8 and known corruption signatures.
set -eu
LC_ALL=C
export LC_ALL
root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
cd "$root"
command -v git >/dev/null 2>&1 || { echo "ENCODING_SCAN_ERROR: git is required" >&2; exit 2; }
command -v fpc >/dev/null 2>&1 || { echo "ENCODING_SCAN_ERROR: Free Pascal is required" >&2; exit 2; }
[ -s tools/encoding/maps/koi8u-to-unicode.tsv ] || { echo "ENCODING_SCAN_ERROR: missing KOI8-U map" >&2; exit 2; }
[ -s tools/encoding/maps/koi8u-display-conflicts.tsv ] || { echo "ENCODING_SCAN_ERROR: missing display conflict map" >&2; exit 2; }

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM

# Never report a clean result for a stale index snapshot.
if ! git diff --quiet --; then
  echo "ENCODING_SCAN_ERROR: tracked worktree differs from Git index; stage or restore changes first" >&2
  exit 2
fi
git ls-files --others --exclude-standard > "$tmp/untracked-paths"
if [ -s "$tmp/untracked-paths" ]; then
  echo "ENCODING_SCAN_ERROR: untracked, non-ignored files are outside the Git index:" >&2
  sed -n '1,80p' "$tmp/untracked-paths" >&2
  exit 2
fi

mkdir "$tmp/tree"
tab=$(printf '\t')

# Flatten each exact Git tree into one temporary scan tree. A gitlink is not
# opaque: its checkout must match the pinned object and be clean, but its bytes
# belong to a foreign repository and are not scanned here.
scan_git_tree() {
  repository=$1
  tree_sha=$2
  prefix=$3
  tree_list=$(mktemp "$tmp/tree-list.XXXXXX") || {
    echo "ENCODING_SCAN_ERROR: cannot allocate Git tree list" >&2
    exit 2
  }
  if ! git -C "$repository" -c core.quotePath=false ls-tree -r "$tree_sha" > "$tree_list"; then
    echo "ENCODING_SCAN_ERROR: cannot list Git tree in $repository" >&2
    exit 2
  fi

  while IFS="$tab" read -r header relative; do
    [ -n "$header" ] || continue
    mode=${header%% *}
    rest=${header#* }
    object_type=${rest%% *}
    object_sha=${rest#* }
    if [ -n "$prefix" ]; then
      full_relative="$prefix/$relative"
    else
      full_relative=$relative
    fi

    if [ "$object_type" = commit ]; then
      submodule_dir="$repository/$relative"
      [ -d "$submodule_dir" ] || {
        echo "ENCODING_SCAN_ERROR: submodule is not initialized: $full_relative" >&2
        exit 2
      }
      submodule_root=$(git -C "$submodule_dir" rev-parse --show-toplevel 2>/dev/null) || {
        echo "ENCODING_SCAN_ERROR: submodule checkout is not a Git repository: $full_relative" >&2
        exit 2
      }
      expected_root=$(CDPATH= cd -- "$submodule_dir" && pwd -P)
      [ "$submodule_root" = "$expected_root" ] || {
        echo "ENCODING_SCAN_ERROR: submodule path resolves to the parent repository: $full_relative" >&2
        exit 2
      }
      submodule_head=$(git -C "$submodule_dir" rev-parse HEAD) || {
        echo "ENCODING_SCAN_ERROR: cannot read submodule HEAD: $full_relative" >&2
        exit 2
      }
      [ "$submodule_head" = "$object_sha" ] || {
        echo "ENCODING_SCAN_ERROR: submodule HEAD differs from pinned gitlink: $full_relative" >&2
        exit 2
      }
      if ! git -C "$submodule_dir" diff --quiet -- ||
         ! git -C "$submodule_dir" diff --cached --quiet --; then
        echo "ENCODING_SCAN_ERROR: submodule worktree or index is dirty: $full_relative" >&2
        exit 2
      fi
      submodule_untracked=$(mktemp "$tmp/untracked-submodule.XXXXXX") || {
        echo "ENCODING_SCAN_ERROR: cannot allocate submodule untracked list" >&2
        exit 2
      }
      git -C "$submodule_dir" ls-files --others --exclude-standard > "$submodule_untracked" || {
        echo "ENCODING_SCAN_ERROR: cannot list untracked submodule files: $full_relative" >&2
        exit 2
      }
      if [ -s "$submodule_untracked" ]; then
        echo "ENCODING_SCAN_ERROR: untracked files inside submodule $full_relative:" >&2
        sed -n '1,80p' "$submodule_untracked" >&2
        exit 2
      fi
      # Foreign content is not ours to normalise: enforce the pin and the
      # cleanliness of the checkout, then stop. Scanning another repository's
      # bytes here would demand that upstream adopt our UTF-8 policy.
      continue
    fi

    [ "$object_type" = blob ] || {
      echo "ENCODING_SCAN_ERROR: unsupported Git object type $object_type: $full_relative" >&2
      exit 2
    }

    # A Git symlink blob is its target path, not the target file. Put it under
    # a text suffix so even a link named *.png/*.bin is never binary-skipped.
    if [ "$mode" = 120000 ]; then
      destination="$tmp/tree/wsm-symlink-targets/$full_relative.target.txt"
    else
      destination="$tmp/tree/$full_relative"
    fi
    directory=${destination%/*}
    mkdir -p "$directory"
    git -C "$repository" cat-file blob "$object_sha" > "$destination" || {
      echo "ENCODING_SCAN_ERROR: cannot read Git blob for $full_relative" >&2
      exit 2
    }
  done < "$tree_list"
  rm -f "$tree_list"
}

# The root scan uses the staged index snapshot, including staged-only changes.
tree=$(git write-tree) || { echo "ENCODING_SCAN_ERROR: cannot snapshot Git index" >&2; exit 2; }
scan_git_tree "$root" "$tree" ""

fpc_dir=$tmp
scanner="$tmp/wsm-encoding-scan"
fpc_output="$tmp/wsm-encoding-scan"
case "$(uname -s 2>/dev/null || true)" in
  MINGW*|MSYS*)
    command -v cygpath >/dev/null 2>&1 || {
      echo "ENCODING_SCAN_ERROR: cygpath is required under MSYS/MINGW" >&2
      exit 2
    }
    fpc_dir=$(cygpath -w "$tmp")
    fpc_output="$fpc_dir\\wsm-encoding-scan.exe"
    scanner="$tmp/wsm-encoding-scan.exe"
    ;;
esac

fpc -B -Mobjfpc -Sh -O2 -vewn -FE"$fpc_dir" -FU"$fpc_dir" \
  -o"$fpc_output" tools/pascal/wsm_encoding_scan.pas
"$scanner" "$tmp/tree" tools/encoding/maps/koi8u-to-unicode.tsv \
  tools/encoding/maps/koi8u-display-conflicts.tsv
