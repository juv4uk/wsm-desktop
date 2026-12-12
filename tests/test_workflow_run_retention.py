# SPDX-License-Identifier: LicenseRef-Volnist
"""Every shared WSM workflow group must retain pending runs instead of replacing them.

GitHub queue: max permits up to 100 pending runs per group; overflow remains a
documented GitHub platform limit.
"""

from __future__ import annotations

import unittest
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[1]
WORKFLOWS = ROOT / ".github" / "workflows"

SERIAL_WORKFLOWS = {
    "fpc-build.yml": "fpc-build-${{ github.ref }}",
    "fpc-wasi-build.yml": "fpc-wasi-build-${{ github.ref }}",
    "package-archives.yml": "h170-free-package-plan-${{ github.ref }}",
    "substitutes.yml": "h170-free-substitutes",
    "reconcile-release-tags.yml": "release-tag-reconciliation",
    "release-minimal-live.yml": "minimal-live-release-${{ github.ref }}",
    "h170-gp107-release.yml": "h170-gp107-release-${{ github.ref }}",
}


def document_from_text(source: str) -> dict:
    return yaml.load(source, Loader=yaml.BaseLoader)


def has_safe_serial_queue(document: dict) -> bool:
    concurrency = document.get("concurrency") or {}
    return (
        isinstance(concurrency, dict)
        and bool(concurrency.get("group"))
        and concurrency.get("queue") == "max"
        and concurrency.get("cancel-in-progress") != "true"
    )


def reconciliation_uses_current_main(document: dict) -> bool:
    steps = document.get("jobs", {}).get("reconcile", {}).get("steps", [])
    return any(
        step.get("uses") == "actions/checkout@v7"
        and (step.get("with") or {}).get("ref") == "refs/heads/main"
        for step in steps
    )


class WorkflowRunRetentionTests(unittest.TestCase):
    def test_all_shared_workflow_groups_retain_pending_runs(self) -> None:
        for filename, expected_group in SERIAL_WORKFLOWS.items():
            with self.subTest(workflow=filename):
                document = document_from_text(
                    (WORKFLOWS / filename).read_text(encoding="utf-8")
                )
                concurrency = document.get("concurrency") or {}
                self.assertTrue(
                    has_safe_serial_queue(document),
                    f"{filename} must use queue: max and must not cancel active runs",
                )
                self.assertEqual(concurrency["group"], expected_group)

    def test_detector_rejects_default_single_pending_queue(self) -> None:
        fixture = document_from_text("\n".join([
            "concurrency:",
            "  group: release-lane",
            "  cancel-in-progress: false",
        ]))
        self.assertFalse(has_safe_serial_queue(fixture))

    def test_detector_rejects_active_run_cancellation(self) -> None:
        fixture = document_from_text("\n".join([
            "concurrency:",
            "  group: release-lane",
            "  queue: max",
            "  cancel-in-progress: true",
        ]))
        self.assertFalse(has_safe_serial_queue(fixture))

    def test_detector_accepts_the_bounded_retention_policy(self) -> None:
        fixture = document_from_text("\n".join([
            "concurrency:",
            "  group: release-lane",
            "  queue: max",
            "  cancel-in-progress: false",
        ]))
        self.assertTrue(has_safe_serial_queue(fixture))

    def test_release_tag_reconciliation_uses_latest_main_snapshot(self) -> None:
        workflow = document_from_text(
            (WORKFLOWS / "reconcile-release-tags.yml").read_text(encoding="utf-8")
        )
        self.assertTrue(reconciliation_uses_current_main(workflow))

    def test_reconciliation_detector_rejects_event_commit_checkout(self) -> None:
        fixture = document_from_text("\\n".join([
            "jobs:",
            "  reconcile:",
            "    steps:",
            "      - uses: actions/checkout@v7",
            "        with:",
            "          ref: ${{ github.sha }}",
        ]))
        self.assertFalse(reconciliation_uses_current_main(fixture))

    def test_failure_reporter_is_scoped_to_a_unique_source_run(self) -> None:
        reporter = document_from_text(
            (WORKFLOWS / "trusted-ci-failure-reporter.yml").read_text(encoding="utf-8")
        )
        group = str(reporter["concurrency"]["group"])
        self.assertIn("github.event.workflow_run.id", group)


if __name__ == "__main__":
    unittest.main()
