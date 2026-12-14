# SPDX-License-Identifier: LicenseRef-Volnist
"""Report whether the WSM Guix channel has the artefacts authentication needs.

The channel document says the trust bootstrap is not done. This prints what is
actually present, so the statement can be re-checked instead of trusted.

It deliberately does **not** decide whether the channel is authenticated:

* a signed introduction commit cannot be judged offline by a file listing;
* guix git authenticate is the only thing that proves it.

A regex over prose was tried first and produced five false positives out of five
- every hit was either a hedged statement or referred to the *Guix* channel lock
rather than this channel. A check that cries wolf gets ignored, so it is gone.
"""

from __future__ import annotations

import subprocess
import sys
from pathlib import Path

from check_channel_authorizations import SchemeString, SchemeSymbol, parse_scheme_forms

ARTIFACTS = {
    "channel-metadata": ".guix-channel",
    "authorizations": ".guix-authorizations",
    "channel-doc": "docs/GUIX-CHANNEL.md",
}


def configured_keyring_reference(root: Path) -> str:
    """Return .guix-channel's keyring-reference, or Guix's default keyring."""
    metadata = root / ".guix-channel"
    if not metadata.is_file():
        return "keyring"

    forms = parse_scheme_forms(metadata.read_text(encoding="utf-8"))
    if len(forms) != 1:
        raise ValueError(
            f".guix-channel must contain exactly one top-level form, found {len(forms)}"
        )

    channel = forms[0]
    if (
        not isinstance(channel, list)
        or not channel
        or channel[0] != SchemeSymbol("channel")
    ):
        raise ValueError(".guix-channel must contain a (channel ...) form")

    references = [
        form for form in channel[1:]
        if isinstance(form, list)
        and form
        and form[0] == SchemeSymbol("keyring-reference")
    ]
    if len(references) > 1:
        raise ValueError(".guix-channel contains duplicate keyring-reference fields")
    if not references:
        return "keyring"

    field = references[0]
    if len(field) != 2 or not isinstance(field[1], SchemeString) or not field[1].value:
        raise ValueError(".guix-channel keyring-reference must be one non-empty string")
    return field[1].value


def keyring_branches(root: Path, reference: str) -> list[str]:
    """Return local/remote branch refs matching the configured Guix keyring reference."""
    try:
        completed = subprocess.run(
            ["git", "branch", "-a", "--format=%(refname:short)"],
            cwd=root, capture_output=True, text=True, check=False, timeout=60,
        )
    except (OSError, subprocess.SubprocessError):
        return []
    if completed.returncode != 0:
        return []

    matches: list[str] = []
    for line in completed.stdout.splitlines():
        branch = line.strip()
        if branch == reference or branch.endswith("/" + reference):
            matches.append(branch)
    return matches


def inspect(root: Path) -> dict[str, object]:
    present = {name: (root / path).is_file() for name, path in ARTIFACTS.items()}
    missing = [name for name, value in present.items() if not value]

    keyring_reference: str | None = None
    keyring_error: str | None = None
    try:
        keyring_reference = configured_keyring_reference(root)
        branches = keyring_branches(root, keyring_reference)
    except (OSError, UnicodeError, ValueError) as error:
        branches = []
        keyring_error = str(error)

    if not branches:
        missing.append("keyring-branch")
    if keyring_error:
        missing.append("keyring-reference")

    return {
        "schema": "wsm-channel-artifacts/1",
        "present": present,
        "keyring_reference": keyring_reference,
        "keyring_branches": branches,
        "keyring_error": keyring_error,
        "missing": missing,
        "artifacts_complete": not missing,
        "authenticated": "unknown - only guix git authenticate can decide",
    }


def main(argv: list[str] | None = None) -> int:
    root = Path((argv or sys.argv[1:] or ["."])[0]).resolve()
    state = inspect(root)

    for name, value in state["present"].items():
        print(f"check-channel-artifacts: {name}: {value}")
    print(f"check-channel-artifacts: keyring-reference: {state['keyring_reference'] or 'invalid'}")
    print(f"check-channel-artifacts: keyring-branch: {state['keyring_branches'] or False}")
    if state["keyring_error"]:
        print(f"check-channel-artifacts: keyring-reference-error: {state['keyring_error']}")
    if state["missing"]:
        print(
            "check-channel-artifacts: missing before any authentication claim: "
            + ", ".join(state["missing"])
        )
    else:
        print(
            "check-channel-artifacts: all artefacts present; run "
            "guix git authenticate to decide authentication"
        )
    print("check-channel-artifacts: authenticated: unknown by design")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
