# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Безпечний APPLY: окремий шлях, явна згода, повторна ідентичність, журнал."""

from __future__ import annotations

import json
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

from wsm_install.apply import (  # noqa: E402
    ApplyError,
    apply_plan,
    consent_template,
    load_plan,
    main,
)
from wsm_install.install_steps import Step  # noqa: E402
from wsm_install.journal import read_entries  # noqa: E402
from wsm_install.plan_digest import plan_digest  # noqa: E402

DISK = "/dev/vdb"
PROFILE = "/run/current-system/profile"
IDENTITY = {
    "path": DISK,
    "major_minor": "253:16",
    "size_bytes": 2 * 1024**3,
    "removable": False,
    "partitions": [],
}

STEPS = [
    Step([f"{PROFILE}/sbin/sgdisk", "--zap-all", DISK], "replace the partition table", True),
    Step([f"{PROFILE}/sbin/sgdisk", "-n", "1:0:+512M", DISK], "create the ESP", True),
    Step([f"{PROFILE}/sbin/partprobe", DISK], "re-read the table"),
    Step([f"{PROFILE}/bin/udevadm", "settle"], "wait for device nodes"),
    Step([f"{PROFILE}/sbin/mkfs.ext4", "-F", f"{DISK}1"], "format root", True),
    Step([f"{PROFILE}/bin/mount", f"{DISK}1", "/mnt"], "mount root"),
]


class FakeDiskObserver:
    """Read-only identity facts. Mutating it simulates a replug mid-run."""

    def __init__(self, *, drift_after: int | None = None) -> None:
        self.calls = 0
        self.drift_after = drift_after
        self.major_minor = IDENTITY["major_minor"]

    def block_identity(self, path):
        self.calls += 1
        if self.drift_after is not None and self.calls > self.drift_after:
            self.major_minor = "8:16"
        return {
            "major_minor": self.major_minor,
            "size_bytes": IDENTITY["size_bytes"],
            "removable": False,
        }

    def partitions(self, path):
        return ()

    def live_device(self):
        return None


class FakeStateObserver:
    """Postconditions, changed only by the fake runner."""

    def __init__(self) -> None:
        self.partitioned: tuple[str, ...] = ()
        self.filesystems: dict[str, str] = {}
        self.mounted: set[str] = set()

    def filesystem_of(self, path):
        return self.filesystems.get(path)

    def is_mounted(self, path):
        return path in self.mounted

    def partitioned_disks(self):
        return self.partitioned

    def path_exists(self, path):
        return path in self.mounted


class Fixture:
    def __init__(self, temporary: str, *, steps=None, identity=None) -> None:
        self.root = Path(temporary)
        self.steps = list(STEPS if steps is None else steps)
        self.plan_path = self.root / "plan.json"
        self.consent_path = self.root / "consent.json"
        self.journal_path = self.root / "journal.jsonl"
        plan = {
            "schema": "wsm-install-plan/1",
            "disk": DISK,
            "firmware": "bios",
            "filesystem": "ext4",
            "mount_point": "/mnt",
            "handoff": ["guix", "system", "init", "systems/desktop.scm", "/mnt"],
            "identity": dict(IDENTITY if identity is None else identity),
            "steps_sha256": plan_digest(DISK, self.steps),
            "steps": [s.as_dict() for s in self.steps],
        }
        self.plan = plan
        self.plan_path.write_text(json.dumps(plan, sort_keys=True), encoding="utf-8")
        consent = consent_template(plan, self.steps)
        consent["approved"] = True
        self.consent = consent
        self.consent_path.write_text(json.dumps(consent, sort_keys=True), encoding="utf-8")

    def apply(self, *, disk_observer=None, state_observer=None, runner=None):
        disk = disk_observer or FakeDiskObserver()
        state = state_observer or FakeStateObserver()
        return apply_plan(
            self.plan_path,
            self.consent_path,
            disk_observer=disk,
            state_observer=state,
            journal_path=self.journal_path,
            runner=runner or (lambda command: 0),
            out=lambda _: None,
        )


def recording_runner(state: FakeStateObserver, *, fail_at: int | None = None):
    seen: list[list[str]] = []

    def run(command):
        index = len(seen) + 1
        seen.append(list(command))
        if fail_at == index:
            return 9
        name = command[0].rsplit("/", 1)[-1]
        if name == "sgdisk":
            state.partitioned = (DISK,)
        elif name == "mkfs.ext4":
            state.filesystems[f"{DISK}1"] = "ext4"
        elif name == "mount":
            state.mounted.add(command[-1])
        return 0

    return seen, run


@unittest.skipIf(sys.platform == "win32", "потрібен POSIX (sysfs, права, шляхи); повний прогін: scripts/test-linux.ps1")
class SafeApplyTests(unittest.TestCase):
    def test_apply_runs_prepare_steps_and_leaves_handoff_unrun(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            fixture = Fixture(temporary)
            state = FakeStateObserver()
            seen, run = recording_runner(state)
            result = fixture.apply(state_observer=state, runner=run)

            self.assertEqual(result.status, "applied")
            self.assertEqual(result.executed, len(STEPS))
            self.assertEqual(len(seen), len(STEPS))
            self.assertEqual(result.handoff, tuple(fixture.plan["handoff"]))
            statuses = [item["status"] for item in result.verifications]
            self.assertEqual(statuses.count("verified"), 4)
            self.assertEqual(statuses[2:4], ["admitted-covered", "admitted-covered"])
            self.assertIn("covered by step 5", result.verifications[2]["detail"])
            self.assertIn("covered by step 5", result.verifications[3]["detail"])
            entries = read_entries(fixture.journal_path)
            self.assertEqual(entries[0]["event"], "plan-bound")
            self.assertEqual(
                [entry["status"] for entry in entries if entry["event"] == "step-finished"].count("done"),
                len(STEPS),
            )

    def test_unapproved_consent_is_refused_before_any_command(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            fixture = Fixture(temporary)
            fixture.consent["approved"] = False
            fixture.consent_path.write_text(json.dumps(fixture.consent), encoding="utf-8")
            seen, run = recording_runner(FakeStateObserver())
            with self.assertRaises(ApplyError) as caught:
                fixture.apply(runner=run)
            self.assertEqual(caught.exception.code, "consent.not-approved")
            self.assertEqual(seen, [])
            self.assertFalse(fixture.journal_path.exists())

    def test_step_digest_change_is_refused(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            fixture = Fixture(temporary)
            fixture.consent["approvals"][0]["step_digest"] = "0" * 64
            fixture.consent_path.write_text(json.dumps(fixture.consent), encoding="utf-8")
            with self.assertRaises(ApplyError) as caught:
                fixture.apply()
            self.assertEqual(caught.exception.code, "consent.mismatch")

    def test_plan_without_captured_identity_is_refused(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            fixture = Fixture(temporary, identity=None)
            fixture.plan["identity"] = None
            fixture.plan_path.write_text(json.dumps(fixture.plan), encoding="utf-8")
            with self.assertRaises(ApplyError) as caught:
                fixture.apply()
            self.assertEqual(caught.exception.code, "apply.plan-identity")

    def test_runner_lives_outside_the_no_spawn_installer_package(self) -> None:
        """The spawn guard must stay true for wsm_install; APPLY has a separate module."""
        from wsm_apply_runner import default_runner

        self.assertTrue(callable(default_runner))
        runner = (ROOT / "wsm_apply_runner.py").read_text(encoding="utf-8")
        self.assertIn("import subprocess", runner)
        self.assertIn("shell=False", runner)
        apply = (ROOT / "wsm_install" / "apply.py").read_text(encoding="utf-8")
        self.assertNotIn("import subprocess", apply)
        self.assertIn("from wsm_apply_runner import default_runner", apply)

    def test_planned_partition_change_is_not_mistaken_for_disk_swap(self) -> None:
        class PartitionChangingObserver(FakeDiskObserver):
            def __init__(self) -> None:
                super().__init__()
                self.live_partitions: tuple[str, ...] = ()

            def partitions(self, path):
                return self.live_partitions

        with tempfile.TemporaryDirectory() as temporary:
            fixture = Fixture(temporary)
            disk = PartitionChangingObserver()
            state = FakeStateObserver()
            seen, run = recording_runner(state)

            def changing_run(command):
                if command[0].rsplit("/", 1)[-1] == "sgdisk":
                    disk.live_partitions = (f"{DISK}1",)
                return run(command)

            result = fixture.apply(disk_observer=disk, state_observer=state, runner=changing_run)
            self.assertEqual(result.status, "applied")
            self.assertEqual(len(seen), len(STEPS))

    def test_identity_drift_before_a_destructive_step_aborts(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            fixture = Fixture(temporary)
            seen, run = recording_runner(FakeStateObserver())
            with self.assertRaises(ApplyError) as caught:
                fixture.apply(disk_observer=FakeDiskObserver(drift_after=3), runner=run)
            self.assertEqual(caught.exception.code, "identity.drift")
            self.assertEqual(len(seen), 1)
            self.assertEqual(read_entries(fixture.journal_path)[-1]["event"], "aborted")

    def test_wrong_disk_reference_is_refused(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            steps = list(STEPS)
            steps[0] = Step([f"{PROFILE}/sbin/sgdisk", "--zap-all", "/dev/vda"], "other disk", True)
            fixture = Fixture(temporary, steps=steps)
            with self.assertRaises(ApplyError) as caught:
                fixture.apply()
            self.assertEqual(caught.exception.code, "execute.device-mismatch")

    def test_inadmissible_executable_is_refused(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            steps = list(STEPS)
            steps[0] = Step(["/tmp/sgdisk", "--zap-all", DISK], "hijack attempt", True)
            fixture = Fixture(temporary, steps=steps)
            with self.assertRaises(ApplyError) as caught:
                fixture.apply()
            self.assertEqual(caught.exception.code, "apply.inadmissible")

    def test_nonzero_step_is_journaled_as_failed(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            fixture = Fixture(temporary)
            _seen, run = recording_runner(FakeStateObserver(), fail_at=2)
            with self.assertRaises(ApplyError) as caught:
                fixture.apply(runner=run)
            self.assertEqual(caught.exception.code, "apply.step-failed")
            finished = [e for e in read_entries(fixture.journal_path) if e["event"] == "step-finished"]
            self.assertEqual(finished[-1]["status"], "failed")

    def test_failed_postcondition_is_not_reported_as_success(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            fixture = Fixture(temporary)
            with self.assertRaises(ApplyError) as caught:
                fixture.apply(runner=lambda _: 0)
            self.assertEqual(caught.exception.code, "apply.postcondition")

    def test_consent_template_is_unapproved_and_generated_by_cli(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            fixture = Fixture(temporary)
            output = Path(temporary) / "template.json"
            code = main([
                "--plan", str(fixture.plan_path),
                "--write-consent-template", "--output", str(output),
            ])
            self.assertEqual(code, 0)
            template = json.loads(output.read_text(encoding="utf-8"))
            self.assertFalse(template["approved"])
            self.assertEqual(template["steps_sha256"], fixture.plan["steps_sha256"])
            with self.assertRaises(ApplyError) as caught:
                apply_plan(
                    fixture.plan_path,
                    output,
                    disk_observer=FakeDiskObserver(),
                    state_observer=FakeStateObserver(),
                    journal_path=fixture.journal_path,
                    runner=lambda _: 0,
                    out=lambda _: None,
                )
            self.assertEqual(caught.exception.code, "consent.not-approved")


if __name__ == "__main__":
    unittest.main()
