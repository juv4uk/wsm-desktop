# SPDX-License-Identifier: LicenseRef-Volnist
"""Fail-closed extraction and validation of the Guix/FPC build pins."""

from __future__ import annotations

import re
from typing import Any

GUIX_BASE32_ALPHABET = "0123456789abcdfghijklmnpqrsvwxyz"

_FPC_COMMIT = re.compile(
    r'\(define\s+%fpc-trunk-commit\s+"([^"]+)"\)'
)
_FPC_HASH = re.compile(r'\(base32\s+"([^"]+)"\)')


def _scheme_tokens(source: str) -> list[Any]:
    """Tokenize the small Scheme data subset used by channels.lock.scm."""
    tokens: list[Any] = []
    index = 0
    length = len(source)

    while index < length:
        char = source[index]

        if char.isspace():
            index += 1
            continue

        if char == ";":
            newline = source.find("\n", index)
            index = length if newline < 0 else newline + 1
            continue

        if source.startswith("#|", index):
            index += 2
            depth = 1
            while index < length and depth:
                if source.startswith("#|", index):
                    depth += 1
                    index += 2
                elif source.startswith("|#", index):
                    depth -= 1
                    index += 2
                else:
                    index += 1
            if depth:
                raise ValueError("unterminated Scheme block comment")
            continue

        if char in "()'":
            tokens.append(char)
            index += 1
            continue

        if char == '"':
            index += 1
            value: list[str] = []
            while index < length:
                current = source[index]
                if current == "\\":
                    if index + 1 >= length:
                        raise ValueError("unterminated escape in Scheme string")
                    value.append(source[index + 1])
                    index += 2
                elif current == '"':
                    index += 1
                    break
                else:
                    value.append(current)
                    index += 1
            else:
                raise ValueError("unterminated Scheme string")
            tokens.append(("string", "".join(value)))
            continue

        start = index
        while (
            index < length
            and not source[index].isspace()
            and source[index] not in "()'\";"
            and not source.startswith("#|", index)
        ):
            index += 1
        if start == index:
            raise ValueError(f"cannot tokenize Scheme input at offset {index}")
        tokens.append(source[start:index])

    return tokens


def _parse_scheme_forms(source: str) -> list[Any]:
    """Parse balanced list forms so fields cannot leak across channels."""
    tokens = _scheme_tokens(source)
    position = 0

    def parse_expression() -> Any:
        nonlocal position
        if position >= len(tokens):
            raise ValueError("unexpected end of Scheme input")

        token = tokens[position]
        position += 1

        if token == ")":
            raise ValueError("unexpected closing parenthesis in Scheme input")
        if token != "(":
            return token

        values: list[Any] = []
        while position < len(tokens) and tokens[position] != ")":
            values.append(parse_expression())
        if position >= len(tokens):
            raise ValueError("unterminated Scheme list")
        position += 1
        return values

    forms: list[Any] = []
    while position < len(tokens):
        forms.append(parse_expression())
    return forms


def _find_guix_channels(value: Any) -> list[list[Any]]:
    found: list[list[Any]] = []
    if isinstance(value, list):
        if value and value[0] == "channel":
            for field in value[1:]:
                if (
                    isinstance(field, list)
                    and len(field) == 3
                    and field[0] == "name"
                    and field[1] == "'"
                    and field[2] == "guix"
                ):
                    found.append(value)
                    break
        for child in value:
            found.extend(_find_guix_channels(child))
    return found


def _one_match(pattern: re.Pattern[str], text: str, label: str) -> str:
    matches = pattern.findall(text)
    if len(matches) != 1:
        raise ValueError(f"expected exactly one {label}, found {len(matches)}")
    return matches[0]


def _locked_guix_commit(lock_text: str) -> str:
    forms = _parse_scheme_forms(lock_text)
    channels = _find_guix_channels(forms)
    if len(channels) != 1:
        raise ValueError(
            f"expected exactly one Guix channel in lock, found {len(channels)}"
        )

    commit_fields = [
        field
        for field in channels[0][1:]
        if isinstance(field, list) and field and field[0] == "commit"
    ]
    if len(commit_fields) != 1:
        raise ValueError(
            f"expected exactly one commit in Guix channel, found {len(commit_fields)}"
        )

    commit_field = commit_fields[0]
    if (
        len(commit_field) != 2
        or not isinstance(commit_field[1], tuple)
        or len(commit_field[1]) != 2
        or commit_field[1][0] != "string"
    ):
        raise ValueError("Guix channel commit must be a quoted string")
    return commit_field[1][1]


def resolve_pinned_inputs(lock_text: str, recipe_text: str) -> dict[str, str]:
    """Return exact pins or fail before the build workflow invokes Guix."""
    guix_commit = _locked_guix_commit(lock_text)
    fpc_source_commit = _one_match(
        _FPC_COMMIT, recipe_text, "FPC source commit"
    )
    fpc_source_sha256 = _one_match(
        _FPC_HASH, recipe_text, "FPC source hash"
    )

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
