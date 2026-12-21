#!/usr/bin/env bash
# Байти, а не локаль: джерела й документи - KOI8-U, і grep у UTF-8
# локалі вважав би їх двійковими (docs/encoding/KOI8U-MIGRATION-MAP.md).
LC_ALL=C; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Захищає hosted runners від повернення мовних runtime-залежностей.
set -euo pipefail

ROOT="${WSM_RUNNER_GUARD_ROOT:-$(cd "$(dirname "$0")/.." && pwd)}"
cd "$ROOT"

failures=0

# Split executable names in source so the guard can audit its own matcher and policy helper.
PYTHON_NAME=py''thon
PYPY_NAME=py''py
PIP_NAME=p''ip
AWK_NAME=a''wk
SETUP_PYTHON_ACTION=actions/setup-''py''thon@
FORBIDDEN_EXECUTABLE_RE="(^|[[:space:];|&()@])(([^[:space:];|&()@]*/)?(${PYTHON_NAME}([0-9]+(\\.[0-9]+)?)?|${PYPY_NAME}([0-9]+(\\.[0-9]+)?)?|${PIP_NAME}([0-9]+(\\.[0-9]+)?)?|${AWK_NAME}|g${AWK_NAME}|m${AWK_NAME}|n${AWK_NAME}|go${AWK_NAME}))([[:space:];|&()@]|$)"

check_line() {
  local file="$1"
  local number="$2"
  local line="$3"
  local scan_line="$line"
  local nested_command nested_executable

  # A shebang selects the interpreter even though it begins with '#'.
  # Strip the marker and scan the interpreter command; ignore other comments.
  if [[ "$line" == '#!'* ]]; then
    scan_line="${line:2}"
  elif [[ "$line" =~ ^[[:space:]]*# ]]; then
    return 0
  fi

  if [[ "$line" == *"$SETUP_PYTHON_ACTION"* ]]; then
    printf 'RUNNER-RUNTIME-FAIL %s:%s: setup-python action\n' "$file" "$number" >&2
    failures=$((failures + 1))
    return 0
  fi

  # GNU Make recipes may prefix a command with @ (silent), - (ignore
  # failure), or + (recursive make). Strip only those leading markers and
  # only when scanning a Makefile recipe, never from arbitrary path names.
  case "$file" in
    *Makefile*)
      if [[ "$scan_line" =~ ^([[:space:]]*)([@+-]+)(.*)$ ]]; then
        scan_line="${BASH_REMATCH[1]}${BASH_REMATCH[3]}"
      fi
      ;;
  esac

  if [[ "$scan_line" =~ $FORBIDDEN_EXECUTABLE_RE ]]; then
    printf 'RUNNER-RUNTIME-FAIL %s:%s: forbidden executable %s\n' "$file" "$number" "${BASH_REMATCH[2]}" >&2
    failures=$((failures + 1))
  fi

  # A shell -c payload is executable code too. Remove its outer quotes before
  # scanning so quoting cannot hide Python/AWK from the runner boundary.
  if [[ "$scan_line" =~ (^|[[:space:];|&()])([^[:space:];|&()]+/)?(bash|sh|dash|zsh|ksh)([[:space:]]+(-[[:alpha:]]*c|--command)[[:space:]]+)(.*)$ ]]; then
    nested_command="${BASH_REMATCH[6]}"
    case "$nested_command" in
      \'*)
        nested_command="${nested_command#\'}"
        nested_command="${nested_command%%\'*}"
        ;;
      \"*)
        nested_command="${nested_command#\"}"
        nested_command="${nested_command%%\"*}"
        ;;
    esac
    if [[ "$nested_command" =~ $FORBIDDEN_EXECUTABLE_RE ]]; then
      nested_executable="${BASH_REMATCH[2]}"
      printf 'RUNNER-RUNTIME-FAIL %s:%s: forbidden executable in nested shell command %s\n' "$file" "$number" "$nested_executable" >&2
      failures=$((failures + 1))
    fi
  fi
}
check_file() {
  local file="$1"
  local line number=0
  while IFS= read -r line || [[ -n "$line" ]]; do
    number=$((number + 1))
    check_line "$file" "$number" "$line"
  done < "$file"
}

# Check one selected recipe from a Makefile without scanning unrelated local
# targets. The hosted UI workflow calls only the root target check-ui-net.
check_make_target() {
  local file="$1"
  local target="$2"
  local line number=0 active=0
  while IFS= read -r line || [[ -n "$line" ]]; do
    number=$((number + 1))
    if [[ "$line" =~ ^${target}:([[:space:]]|$) ]]; then
      active=1
      continue
    fi
    (( active )) || continue
    [[ "$line" =~ ^[[:space:]] ]] || break
    check_line "$file:$target" "$number" "$line"
  done < "$file"
}

# Metadata-only workflows are deliberately checkout-free: they call GitHub's
# read-only API and must never execute code supplied by an event or PR branch.
# Keep this allowlist narrow; it is not a general exception to the FPC runner lock.
is_trusted_readonly_metadata_workflow() {
  local file="$1"
  local read_scope_count

  case "$file" in
    .github/workflows/no-agent-app-attribution.yml|.github/workflows/public-app-attribution-guard.yml)
      ;;
    *)
      return 1
      ;;
  esac

  grep -Fxq '# WSM-RUNNER: trusted-readonly-metadata-workflow' "$file" || return 1
  grep -Eq '^permissions:[[:space:]]*
  [[ -f "$file" ]] || continue
  check_file "$file"

  # Every hosted job must either checkout and use the composite lock,
  # or lock PATH inline when it intentionally has no checkout.
  checkout_count=$(grep -c 'uses:[[:space:]]*actions/checkout@' "$file" || true)
  lock_count=$(grep -c 'uses:[[:space:]]*./.github/actions/fpc-only-runner' "$file" || true)
  runner_jobs=$(grep -c '^[[:space:]]*runs-on:' "$file" || true)
  inline_lock_count=$(grep -c 'name: Set FPC-only command path' "$file" || true)
  inline_python_count=$(grep -F -c "py=py''thon" "$file" || true)
  inline_pypy_count=$(grep -F -c "pypy=py''py" "$file" || true)
  inline_pip_count=$(grep -F -c "pip=p''ip" "$file" || true)
  inline_path_count=$(grep -F -c '>> "$GITHUB_PATH"' "$file" || true)
  inline_deny_count=$(grep -F -c 'exit 126' "$file" || true)
  no_checkout_jobs=$((runner_jobs - checkout_count))
  metadata_only_workflow=0
  if [[ "$runner_jobs" -eq 1 && "$checkout_count" -eq 0 && "$lock_count" -eq 0 &&
        "$inline_lock_count" -eq 0 ]] && is_trusted_readonly_metadata_workflow "$file"; then
    metadata_only_workflow=1
  fi

  if (( metadata_only_workflow )); then
    printf 'RUNNER-METADATA-ONLY-PASS %s: single read-only GitHub API job; no checkout or untrusted code execution\\n' "$file"
  elif [[ "$checkout_count" -ne "$lock_count" || "$no_checkout_jobs" -ne "$inline_lock_count" ||
        "$inline_python_count" -ne "$inline_lock_count" || "$inline_pypy_count" -ne "$inline_lock_count" ||
        "$inline_pip_count" -ne "$inline_lock_count" || "$inline_path_count" -ne "$inline_lock_count" ||
        "$inline_deny_count" -ne "$inline_lock_count" ]]; then
    printf 'RUNNER-RUNTIME-FAIL %s: jobs=%s checkout=%s action-locks=%s no-checkout=%s inline-locks=%s python=%s pypy=%s pip=%s path=%s deny=%s\\n' "$file" "$runner_jobs" "$checkout_count" "$lock_count" "$no_checkout_jobs" "$inline_lock_count" "$inline_python_count" "$inline_pypy_count" "$inline_pip_count" "$inline_path_count" "$inline_deny_count" >&2
    failures=$((failures + 1))
  fi
done

# Scan the shell helpers actually invoked by hosted workflows, not just YAML.
for file in \
  .github/actions/fpc/action.yml \
  .github/actions/fpc-only-runner/action.yml \
  scripts/lock-fpc-only-runner.sh \
  scripts/configure-koi8u-runner-logs.sh \
  tests/test-koi8u-runner-log-boundary.sh \
  scripts/check-lf-line-endings.sh \
  scripts/check-koi8u-tree.sh \
  kernel/build-uefi-image.sh \
  kernel/fetch-bootloader.sh \
  kernel/run-qemu.sh \
  scripts/build-bazar-cache.sh \
  scripts/apt-drop-microsoft.sh \
  scripts/build-fpc-package.sh \
  scripts/check-channel-auth.sh \
  scripts/check-integration-boundary.sh \
  scripts/check-runner-runtime.sh \
  scripts/check-python-budget.sh \
  scripts/desktop_profile_hash.sh \
  scripts/install-fpc-package.sh \
  scripts/test-icon-generator-cli.sh \
  tests/test-bazar-nix-base32.sh \
  scripts/wasi-smoke.sh \
  tests/test-channel-auth.sh \
  tests/test-apt-sources.sh \
  tests/test_fpc_package_installer.sh \
  tests/test-wasi-smoke.sh \
  tests/test-wsm-hwcheck-json.sh; do
  [[ -f "$file" ]] || continue
  check_file "$file"
done

# Hosted workflows invoke these Makefiles directly. Their recipes are part of
# the runner command graph and must obey the same runtime boundary.
for file in tools/pascal/Makefile ui/Makefile; do
  [[ -f "$file" ]] || continue
  check_file "$file"
done

if [[ -f Makefile ]]; then
  check_make_target Makefile check-ui-net
fi

if (( failures > 0 )); then
  printf 'RUNNER-RUNTIME-FAIL total=%s\n' "$failures" >&2
  exit 1
fi

echo 'RUNNER-RUNTIME-PASS workflows=FPC+Bazar runtime=FPC+Bash'
 "$file" || return 1
  read_scope_count=$(grep -Ec '^[[:space:]]+[a-z-]+:[[:space:]]+read[[:space:]]*
  [[ -f "$file" ]] || continue
  check_file "$file"

  # Every hosted job must either checkout and use the composite lock,
  # or lock PATH inline when it intentionally has no checkout.
  checkout_count=$(grep -c 'uses:[[:space:]]*actions/checkout@' "$file" || true)
  lock_count=$(grep -c 'uses:[[:space:]]*./.github/actions/fpc-only-runner' "$file" || true)
  runner_jobs=$(grep -c '^[[:space:]]*runs-on:' "$file" || true)
  inline_lock_count=$(grep -c 'name: Set FPC-only command path' "$file" || true)
  inline_python_count=$(grep -F -c "py=py''thon" "$file" || true)
  inline_pypy_count=$(grep -F -c "pypy=py''py" "$file" || true)
  inline_pip_count=$(grep -F -c "pip=p''ip" "$file" || true)
  inline_path_count=$(grep -F -c '>> "$GITHUB_PATH"' "$file" || true)
  inline_deny_count=$(grep -F -c 'exit 126' "$file" || true)
  no_checkout_jobs=$((runner_jobs - checkout_count))
  if [[ "$checkout_count" -ne "$lock_count" || "$no_checkout_jobs" -ne "$inline_lock_count" ||
        "$inline_python_count" -ne "$inline_lock_count" || "$inline_pypy_count" -ne "$inline_lock_count" ||
        "$inline_pip_count" -ne "$inline_lock_count" || "$inline_path_count" -ne "$inline_lock_count" ||
        "$inline_deny_count" -ne "$inline_lock_count" ]]; then
    printf 'RUNNER-RUNTIME-FAIL %s: jobs=%s checkout=%s action-locks=%s no-checkout=%s inline-locks=%s python=%s pypy=%s pip=%s path=%s deny=%s\n' "$file" "$runner_jobs" "$checkout_count" "$lock_count" "$no_checkout_jobs" "$inline_lock_count" "$inline_python_count" "$inline_pypy_count" "$inline_pip_count" "$inline_path_count" "$inline_deny_count" >&2
    failures=$((failures + 1))
  fi
done

# Scan the shell helpers actually invoked by hosted workflows, not just YAML.
for file in \
  .github/actions/fpc/action.yml \
  .github/actions/fpc-only-runner/action.yml \
  scripts/lock-fpc-only-runner.sh \
  scripts/configure-koi8u-runner-logs.sh \
  tests/test-koi8u-runner-log-boundary.sh \
  scripts/check-lf-line-endings.sh \
  scripts/check-koi8u-tree.sh \
  kernel/build-uefi-image.sh \
  kernel/fetch-bootloader.sh \
  kernel/run-qemu.sh \
  scripts/build-bazar-cache.sh \
  scripts/apt-drop-microsoft.sh \
  scripts/build-fpc-package.sh \
  scripts/check-channel-auth.sh \
  scripts/check-integration-boundary.sh \
  scripts/check-runner-runtime.sh \
  scripts/check-python-budget.sh \
  scripts/desktop_profile_hash.sh \
  scripts/install-fpc-package.sh \
  scripts/test-icon-generator-cli.sh \
  tests/test-bazar-nix-base32.sh \
  scripts/wasi-smoke.sh \
  tests/test-channel-auth.sh \
  tests/test-apt-sources.sh \
  tests/test_fpc_package_installer.sh \
  tests/test-wasi-smoke.sh \
  tests/test-wsm-hwcheck-json.sh; do
  [[ -f "$file" ]] || continue
  check_file "$file"
done

# Hosted workflows invoke these Makefiles directly. Their recipes are part of
# the runner command graph and must obey the same runtime boundary.
for file in tools/pascal/Makefile ui/Makefile; do
  [[ -f "$file" ]] || continue
  check_file "$file"
done

if [[ -f Makefile ]]; then
  check_make_target Makefile check-ui-net
fi

if (( failures > 0 )); then
  printf 'RUNNER-RUNTIME-FAIL total=%s\n' "$failures" >&2
  exit 1
fi

echo 'RUNNER-RUNTIME-PASS workflows=FPC+Bazar runtime=FPC+Bash'
 "$file" || true)
  [[ "$read_scope_count" -gt 0 ]] || return 1

  # No write token scope, external action, checkout, network client or shell
  # downloader is permitted in this narrowly trusted workflow class.
  if grep -Eq '^[[:space:]]*permissions:[[:space:]]*(write-all|read-all)[[:space:]]*$|^[[:space:]]+[a-z-]+:[[:space:]]+write[[:space:]]*$|^[[:space:]]*-[[:space:]]*uses:|actions/checkout@|(^|[[:space:]])(curl|wget|git)[[:space:]]' "$file"; then
    return 1
  fi

  # It must use GitHub's API directly and only trusted metadata event types.
  grep -Fq 'gh api ' "$file" || return 1
  grep -Eq '^  (pull_request_target|issues|issue_comment|pull_request_review|pull_request_review_comment):' "$file" || return 1
  if grep -Eq '^  pull_request:[[:space:]]*
  [[ -f "$file" ]] || continue
  check_file "$file"

  # Every hosted job must either checkout and use the composite lock,
  # or lock PATH inline when it intentionally has no checkout.
  checkout_count=$(grep -c 'uses:[[:space:]]*actions/checkout@' "$file" || true)
  lock_count=$(grep -c 'uses:[[:space:]]*./.github/actions/fpc-only-runner' "$file" || true)
  runner_jobs=$(grep -c '^[[:space:]]*runs-on:' "$file" || true)
  inline_lock_count=$(grep -c 'name: Set FPC-only command path' "$file" || true)
  inline_python_count=$(grep -F -c "py=py''thon" "$file" || true)
  inline_pypy_count=$(grep -F -c "pypy=py''py" "$file" || true)
  inline_pip_count=$(grep -F -c "pip=p''ip" "$file" || true)
  inline_path_count=$(grep -F -c '>> "$GITHUB_PATH"' "$file" || true)
  inline_deny_count=$(grep -F -c 'exit 126' "$file" || true)
  no_checkout_jobs=$((runner_jobs - checkout_count))
  if [[ "$checkout_count" -ne "$lock_count" || "$no_checkout_jobs" -ne "$inline_lock_count" ||
        "$inline_python_count" -ne "$inline_lock_count" || "$inline_pypy_count" -ne "$inline_lock_count" ||
        "$inline_pip_count" -ne "$inline_lock_count" || "$inline_path_count" -ne "$inline_lock_count" ||
        "$inline_deny_count" -ne "$inline_lock_count" ]]; then
    printf 'RUNNER-RUNTIME-FAIL %s: jobs=%s checkout=%s action-locks=%s no-checkout=%s inline-locks=%s python=%s pypy=%s pip=%s path=%s deny=%s\n' "$file" "$runner_jobs" "$checkout_count" "$lock_count" "$no_checkout_jobs" "$inline_lock_count" "$inline_python_count" "$inline_pypy_count" "$inline_pip_count" "$inline_path_count" "$inline_deny_count" >&2
    failures=$((failures + 1))
  fi
done

# Scan the shell helpers actually invoked by hosted workflows, not just YAML.
for file in \
  .github/actions/fpc/action.yml \
  .github/actions/fpc-only-runner/action.yml \
  scripts/lock-fpc-only-runner.sh \
  scripts/configure-koi8u-runner-logs.sh \
  tests/test-koi8u-runner-log-boundary.sh \
  scripts/check-lf-line-endings.sh \
  scripts/check-koi8u-tree.sh \
  kernel/build-uefi-image.sh \
  kernel/fetch-bootloader.sh \
  kernel/run-qemu.sh \
  scripts/build-bazar-cache.sh \
  scripts/apt-drop-microsoft.sh \
  scripts/build-fpc-package.sh \
  scripts/check-channel-auth.sh \
  scripts/check-integration-boundary.sh \
  scripts/check-runner-runtime.sh \
  scripts/check-python-budget.sh \
  scripts/desktop_profile_hash.sh \
  scripts/install-fpc-package.sh \
  scripts/test-icon-generator-cli.sh \
  tests/test-bazar-nix-base32.sh \
  scripts/wasi-smoke.sh \
  tests/test-channel-auth.sh \
  tests/test-apt-sources.sh \
  tests/test_fpc_package_installer.sh \
  tests/test-wasi-smoke.sh \
  tests/test-wsm-hwcheck-json.sh; do
  [[ -f "$file" ]] || continue
  check_file "$file"
done

# Hosted workflows invoke these Makefiles directly. Their recipes are part of
# the runner command graph and must obey the same runtime boundary.
for file in tools/pascal/Makefile ui/Makefile; do
  [[ -f "$file" ]] || continue
  check_file "$file"
done

if [[ -f Makefile ]]; then
  check_make_target Makefile check-ui-net
fi

if (( failures > 0 )); then
  printf 'RUNNER-RUNTIME-FAIL total=%s\n' "$failures" >&2
  exit 1
fi

echo 'RUNNER-RUNTIME-PASS workflows=FPC+Bazar runtime=FPC+Bash'
 "$file"; then
    return 1
  fi

  return 0
}

for file in .github/workflows/*.yml .github/workflows/*.yaml; do
  [[ -f "$file" ]] || continue
  check_file "$file"

  # Every hosted job must either checkout and use the composite lock,
  # or lock PATH inline when it intentionally has no checkout.
  checkout_count=$(grep -c 'uses:[[:space:]]*actions/checkout@' "$file" || true)
  lock_count=$(grep -c 'uses:[[:space:]]*./.github/actions/fpc-only-runner' "$file" || true)
  runner_jobs=$(grep -c '^[[:space:]]*runs-on:' "$file" || true)
  inline_lock_count=$(grep -c 'name: Set FPC-only command path' "$file" || true)
  inline_python_count=$(grep -F -c "py=py''thon" "$file" || true)
  inline_pypy_count=$(grep -F -c "pypy=py''py" "$file" || true)
  inline_pip_count=$(grep -F -c "pip=p''ip" "$file" || true)
  inline_path_count=$(grep -F -c '>> "$GITHUB_PATH"' "$file" || true)
  inline_deny_count=$(grep -F -c 'exit 126' "$file" || true)
  no_checkout_jobs=$((runner_jobs - checkout_count))
  if [[ "$checkout_count" -ne "$lock_count" || "$no_checkout_jobs" -ne "$inline_lock_count" ||
        "$inline_python_count" -ne "$inline_lock_count" || "$inline_pypy_count" -ne "$inline_lock_count" ||
        "$inline_pip_count" -ne "$inline_lock_count" || "$inline_path_count" -ne "$inline_lock_count" ||
        "$inline_deny_count" -ne "$inline_lock_count" ]]; then
    printf 'RUNNER-RUNTIME-FAIL %s: jobs=%s checkout=%s action-locks=%s no-checkout=%s inline-locks=%s python=%s pypy=%s pip=%s path=%s deny=%s\n' "$file" "$runner_jobs" "$checkout_count" "$lock_count" "$no_checkout_jobs" "$inline_lock_count" "$inline_python_count" "$inline_pypy_count" "$inline_pip_count" "$inline_path_count" "$inline_deny_count" >&2
    failures=$((failures + 1))
  fi
done

# Scan the shell helpers actually invoked by hosted workflows, not just YAML.
for file in \
  .github/actions/fpc/action.yml \
  .github/actions/fpc-only-runner/action.yml \
  scripts/lock-fpc-only-runner.sh \
  scripts/configure-koi8u-runner-logs.sh \
  tests/test-koi8u-runner-log-boundary.sh \
  scripts/check-lf-line-endings.sh \
  scripts/check-koi8u-tree.sh \
  kernel/build-uefi-image.sh \
  kernel/fetch-bootloader.sh \
  kernel/run-qemu.sh \
  scripts/build-bazar-cache.sh \
  scripts/apt-drop-microsoft.sh \
  scripts/build-fpc-package.sh \
  scripts/check-channel-auth.sh \
  scripts/check-integration-boundary.sh \
  scripts/check-runner-runtime.sh \
  scripts/check-python-budget.sh \
  scripts/desktop_profile_hash.sh \
  scripts/install-fpc-package.sh \
  scripts/test-icon-generator-cli.sh \
  tests/test-bazar-nix-base32.sh \
  scripts/wasi-smoke.sh \
  tests/test-channel-auth.sh \
  tests/test-apt-sources.sh \
  tests/test_fpc_package_installer.sh \
  tests/test-wasi-smoke.sh \
  tests/test-wsm-hwcheck-json.sh; do
  [[ -f "$file" ]] || continue
  check_file "$file"
done

# Hosted workflows invoke these Makefiles directly. Their recipes are part of
# the runner command graph and must obey the same runtime boundary.
for file in tools/pascal/Makefile ui/Makefile; do
  [[ -f "$file" ]] || continue
  check_file "$file"
done

if [[ -f Makefile ]]; then
  check_make_target Makefile check-ui-net
fi

if (( failures > 0 )); then
  printf 'RUNNER-RUNTIME-FAIL total=%s\n' "$failures" >&2
  exit 1
fi

echo 'RUNNER-RUNTIME-PASS workflows=FPC+Bazar runtime=FPC+Bash'
