# SPDX-License-Identifier: LicenseRef-Volnist
"""Classify independent WSM workflows separately from shared-state publishers.

The three independent lanes below have no shared mutable target and must not
share a concurrency group. Four publication lanes retain a bounded queue until
their release/tag/Pages promotion is made per-run and idempotent.
"""

from __future__ import annotations

import unittest
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[1]
WORKFLOWS = ROOT / ".github" / "workflows"

SERIAL_WORKFLOWS = {
    "substitutes.yml": "h170-free-substitutes",
    "reconcile-release-tags.yml": "release-tag-reconciliation",
    "release-minimal-live.yml": "minimal-live-release-${{ github.ref }}",
    "h170-gp107-release.yml": "h170-gp107-release-${{ github.ref }}",
}

INDEPENDENT_WORKFLOWS = {
    "fpc-build.yml",
    "fpc-wasi-build.yml",
    "package-archives.yml",
}

UNIQUE_RUN_REPORTER = "trusted-ci-failure-reporter.yml"


def document_from_text(source: str) -> dict:
    return yaml.load(source, Loader=yaml.BaseLoader)


def has_safe_serial_queue(document: dict) -> bool:
    concurrency = document.get("concurrency") or {}
    return (
        isinstance(concurrency, dict)
        and bool(concurrency.get("group"))
        and concurrency.get("queue") == "max"
        and concurrency.get("cancel-in-progress") == "false"
    )


def has_no_concurrency(document: dict) -> bool:
    if document.get("concurrency"):
        return False
    jobs = document.get("jobs") or {}
    return all(
        not (job.get("concurrency") if isinstance(job, dict) else None)
        for job in jobs.values()
    )


def reconciliation_uses_current_main(document: dict) -> bool:
    steps = document.get("jobs", {}).get("reconcile", {}).get("steps", [])
    return any(
        step.get("uses") == "actions/checkout@v7"
        and (step.get("with") or {}).get("ref") == "refs/heads/main"
        for step in steps
    )


def reporter_uses_unique_source_run(document: dict) -> bool:
    concurrency = document.get("concurrency") or {}
    return "github.event.workflow_run.id" in str(concurrency.get("group", ""))


class WorkflowRunRetentionTests(unittest.TestCase):
    def test_independent_workflows_have_no_workflow_or_job_concurrency(self) -> None:
        for filename in sorted(INDEPENDENT_WORKFLOWS):
            with self.subTest(workflow=filename):
                document = document_from_text(
                    (WORKFLOWS / filename).read_text(encoding="utf-8")
                )
                self.assertTrue(
                    has_no_concurrency(document),
                    f"{filename} has no shared state; do not serialize or replace its runs",
                )

    def test_detector_rejects_workflow_level_concurrency_for_independent_lane(self) -> None:
        fixture = document_from_text("\n".join([
            "concurrency:",
            "  group: fpc-build-main",
            "  queue: max",
            "  cancel-in-progress: false",
            "jobs:",
            "  build:",
            "    runs-on: ubuntu-latest",
        ]))
        self.assertFalse(has_no_concurrency(fixture))

    def test_detector_rejects_job_level_concurrency_for_independent_lane(self) -> None:
        fixture = document_from_text("\n".join([
            "jobs:",
            "  build:",
            "    runs-on: ubuntu-latest",
            "    concurrency:",
            "      group: fpc-build-main",
            "      queue: max",
            "      cancel-in-progress: false",
        ]))
        self.assertFalse(has_no_concurrency(fixture))

    def test_detector_accepts_independent_lane_without_a_group(self) -> None:
        fixture = document_from_text("\n".join([
            "jobs:",
            "  build:",
            "    runs-on: ubuntu-latest",
            "    steps: []",
        ]))
        self.assertTrue(has_no_concurrency(fixture))

    def test_shared_state_workflows_retain_bounded_pending_runs(self) -> None:
        for filename, expected_group in SERIAL_WORKFLOWS.items():
            with self.subTest(workflow=filename):
                document = document_from_text(
                    (WORKFLOWS / filename).read_text(encoding="utf-8")
                )
                concurrency = document.get("concurrency") or {}
                self.assertTrue(
                    has_safe_serial_queue(document),
                    f"{filename} must use queue: max and cancel-in-progress: false",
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
        fixture = document_from_text("\n".join([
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
            (WORKFLOWS / UNIQUE_RUN_REPORTER).read_text(encoding="utf-8")
        )
        self.assertTrue(reporter_uses_unique_source_run(reporter))


if __name__ == "__main__":
    unittest.main()
