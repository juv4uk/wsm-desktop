# SPDX-License-Identifier: LicenseRef-Volnist
"""Regression policy for retaining every Guix profile-evaluation run."""

from __future__ import annotations

import unittest
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[1]
WORKFLOW = ROOT / ".github" / "workflows" / "guix-profile-evaluation.yml"


def document_from_text(source: str) -> dict:
    # BaseLoader preserves GitHub Actions keys and expression strings literally.
    return yaml.load(source, Loader=yaml.BaseLoader)


def has_concurrency_group(document: dict) -> bool:
    """Return true when the workflow or any job joins a shared concurrency group."""
    if document.get("concurrency"):
        return True
    jobs = document.get("jobs") or {}
    return any(bool(job.get("concurrency")) for job in jobs.values())


class GuixWorkflowRunPolicyTests(unittest.TestCase):
    def test_each_guix_evaluation_run_is_independent(self) -> None:
        document = document_from_text(WORKFLOW.read_text(encoding="utf-8"))
        self.assertFalse(
            has_concurrency_group(document),
            "Guix evaluation must not use concurrency groups: GitHub may cancel "
            "an active run or replace an older pending run.",
        )

    def test_detector_rejects_shared_workflow_group(self) -> None:
        fixture = document_from_text(
            "concurrency:\n"
            "  group: guix-evaluator\n"
            "  cancel-in-progress: false\n"
            "jobs:\n"
            "  evaluate:\n"
            "    runs-on: ubuntu-24.04\n"
        )
        self.assertTrue(has_concurrency_group(fixture))

    def test_detector_rejects_shared_job_group(self) -> None:
        fixture = {
            "jobs": {
                "evaluate": {
                    "concurrency": {"group": "guix-evaluator", "cancel-in-progress": False}
                }
            }
        }
        self.assertTrue(has_concurrency_group(fixture))

    def test_detector_accepts_workflow_without_group(self) -> None:
        fixture = {
            "on": {"push": {"branches": ["main"]}},
            "jobs": {"evaluate": {"runs-on": "ubuntu-24.04"}},
        }
        self.assertFalse(has_concurrency_group(fixture))


if __name__ == "__main__":
    unittest.main()
