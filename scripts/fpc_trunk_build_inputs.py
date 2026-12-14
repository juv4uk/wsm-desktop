# SPDX-License-Identifier: LicenseRef-Volnist
"""Strictly resolve the pinned Guix and FPC inputs used by the FPC build job."""

from __future__ import annotations

import re

GUIX_BASE32_ALPHABET = "0123456789abcdfghijklmnpqrsvwxyz"

_GUIX_COMMIT = re.compile(
    r"\(name\s+'guix\).*?\(commit\s+\"([^\"]+)\"\)",
    re.DOTALL,
)
_FPC_COMMIT = re.compile(
    r'\(define\s+%fpc-trunk-commit\s+"([^"]+)"\)'
)
_FPC_HASH = re.compile(r'\(base32\s+"([^"]+)"\)')


def _one_match(pattern: re.Pattern[str], text: str, label: str) -> str:
    matches = pattern.findall(text)
    if len(matches) != 1:
        raise ValueError(f"expected exactly one {label}, found {len(matches)}")
    return matches[0]


def resolve_pinned_inputs(lock_text: str, recipe_text: str) -> dict[str, str]:
    """Return exact pins or fail before the build workflow invokes Guix."""
    guix_commit = _one_match(_GUIX_COMMIT, lock_text, "locked Guix commit")
    fpc_source_commit = _one_match(_FPC_COMMIT, recipe_text, "FPC source commit")
    fpc_source_sha256 = _one_match(_FPC_HASH, recipe_text, "FPC source hash")

    if not re.fullmatch(r"[0-9a-f]{40}", guix_commit):
        raise ValueError("locked Guix commit must be a full lowercase Git SHA")
    if not re.fullmatch(r"[0-9a-f]{40}", fpc_source_commit):
        raise ValueError("FPC source commit must be a full lowercase Git SHA")
    if not re.fullmatch(
        rf"[{re.escape(GUIX_BASE32_ALPHABET)}]{{52}}", fpc_source_sha256
    ):
        raise ValueError(
            "FPC source hash must be 52 characters in the Guix/Nix base32 alphabet"
        )

    return {
        "guix_commit": guix_commit,
        "fpc_source_commit": fpc_source_commit,
        "fpc_source_sha256": fpc_source_sha256,
    }
