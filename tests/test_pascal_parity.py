# SPDX-License-Identifier: LicenseRef-Volnist
"""The FPC binary and the Python collector must agree about the same machine.

Two implementations of one report are worth nothing until something compares
them. This test compiles the Pascal program, runs it, runs the Python collector
on the same sysfs, and compares the fields both are supposed to emit.

It runs where a compiler exists — the ``Free Pascal build`` workflow, which
installs fpc 3.2.2. Elsewhere it skips, and says so: a skipped parity test
proves nothing, and a green run without a compiler would be exactly the kind of
empty gate this repository keeps having to remove.

Comparison is by device set and field values, not by text: the two write JSON
differently on purpose (the native one writes it by hand), so text equality
would test formatting rather than meaning.
"""

from __future__ import annotations

import json
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "tools" / "pascal" / "wsm_hwcheck.pas"


def python_pci_devices() -> dict[str, dict]:
    """PCI devices as the Python collector reports them, keyed by sysfs address."""
    import sys

    sys.path.insert(0, str(ROOT))
    from wsm_hwcheck.collector import collect_report  # noqa: PLC0415

    report = collect_report()
    devices: dict[str, dict] = {}
    for device in report.get("devices", []):
        if device.get("bus") != "pci":
            continue
        identity = device.get("identity") or {}
        local_path = identity.get("local_path", "")
        address = local_path.rsplit("/", 1)[-1]
        if address:
            devices[address] = device
    return devices


def parse_pascal_report(
    completed: subprocess.CompletedProcess[str],
    python_devices: dict[str, dict],
) -> dict:
    """Validate the native collector's JSON and its explicit no-PCI exit."""
    detail = (
        f"unexpected exit code: {completed.returncode}\\n"
        f"stderr:\\n{completed.stderr}\\nstdout:\\n{completed.stdout}"
    )
    if completed.returncode not in (0, 4):
        raise AssertionError(detail)

    try:
        payload = json.loads(completed.stdout)
    except json.JSONDecodeError as exc:
        raise AssertionError(f"FPC emitted invalid JSON: {detail}") from exc

    if not isinstance(payload, dict) or not isinstance(payload.get("devices"), list):
        raise AssertionError(f"FPC emitted a malformed report: {detail}")

    if completed.returncode == 4:
        if payload["devices"] or not payload.get("warnings"):
            raise AssertionError(f"exit 4 must carry an empty PCI list and warning: {detail}")
        if python_devices:
            raise AssertionError(
                "FPC reported no readable PCI devices, but Python found some: " + detail
            )

    return payload


class PascalParityReportContractTests(unittest.TestCase):
    def test_empty_pci_report_with_exit_four_is_explicit_and_valid(self) -> None:
        completed = subprocess.CompletedProcess(
            args=["wsm-hwcheck"],
            returncode=4,
            stdout=json.dumps({"devices": [], "warnings": ["no PCI devices were readable from sysfs"]}),
            stderr="",
        )
        payload = parse_pascal_report(completed, {})
        self.assertEqual(payload["devices"], [])
        self.assertIn("warnings", payload)

    def test_exit_four_is_rejected_when_python_sees_pci_devices(self) -> None:
        completed = subprocess.CompletedProcess(
            args=["wsm-hwcheck"],
            returncode=4,
            stdout=json.dumps({"devices": [], "warnings": ["no PCI devices were readable from sysfs"]}),
            stderr="",
        )
        with self.assertRaisesRegex(AssertionError, "Python found some"):
            parse_pascal_report(completed, {"0000:00:00.0": {"bus": "pci"}})

    def test_exit_four_is_rejected_when_pascal_report_contains_devices(self) -> None:
        completed = subprocess.CompletedProcess(
            args=["wsm-hwcheck"],
            returncode=4,
            stdout=json.dumps({"devices": [{"bus": "pci"}], "warnings": ["unexpected"]}),
            stderr="",
        )
        with self.assertRaisesRegex(AssertionError, "empty PCI list and warning"):
            parse_pascal_report(completed, {})


class PascalParityTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.fpc = shutil.which("fpc")
        cls.temporary = tempfile.TemporaryDirectory()

    @classmethod
    def tearDownClass(cls) -> None:
        cls.temporary.cleanup()

    def compile_program(self) -> Path:
        output_dir = Path(self.temporary.name)
        completed = subprocess.run(
            [
                self.fpc,
                "-O2",
                "-Mobjfpc",
                "-Sh",
                f"-FU{output_dir}",
                f"-FE{output_dir}",
                f"-Fu{SOURCE.parent}",
                str(SOURCE),
            ],
            capture_output=True,
            text=True,
            check=False,
        )
        binary = output_dir / "wsm_hwcheck"
        self.assertTrue(
            binary.is_file(),
            f"fpc produced no binary\nstdout:\n{completed.stdout}\nstderr:\n{completed.stderr}",
        )
        return binary

    @unittest.skipUnless(shutil.which("fpc"), "fpc is not installed; parity is NOT proven")
    def test_the_program_emits_parseable_json(self) -> None:
        binary = self.compile_program()
        python_devices = python_pci_devices()
        completed = subprocess.run([str(binary)], capture_output=True, text=True, check=False)
        payload = parse_pascal_report(completed, python_devices)
        self.assertIsInstance(payload, dict)
        self.assertIsInstance(payload.get("devices"), list)

    @unittest.skipUnless(shutil.which("fpc"), "fpc is not installed; parity is NOT proven")
    def test_it_reports_the_same_pci_devices_as_python(self) -> None:
        expected = python_pci_devices()
        binary = self.compile_program()
        completed = subprocess.run([str(binary)], capture_output=True, text=True, check=False)
        payload = parse_pascal_report(completed, expected)

        pascal_devices = {}
        for device in payload.get("devices", []):
            if device.get("bus") != "pci":
                continue
            identity = device.get("identity") or {}
            address = (identity.get("local_path") or "").rsplit("/", 1)[-1]
            if address:
                pascal_devices[address] = device

        if not expected:
            self.assertEqual(
                pascal_devices,
                {},
                "FPC reported PCI devices although the Python collector found none",
            )
            self.assertEqual(completed.returncode, 4)
            self.assertIn("warnings", payload)
            self.skipTest(
                "no PCI devices on this host: both collectors report an empty list; "
                "field parity is NOT proven"
            )

        self.assertEqual(
            completed.returncode,
            0,
            f"FPC refused a host on which Python found PCI devices\\nstderr:\\n{completed.stderr}",
        )

        self.assertEqual(
            set(pascal_devices),
            set(expected),
            "the two collectors disagree about which PCI devices exist",
        )

        for address, python_device in expected.items():
            pascal_device = pascal_devices[address]
            pascal_identity = pascal_device.get("identity") or {}
            python_identity = python_device.get("identity") or {}
            with self.subTest(address=address):
                self.assertEqual(pascal_device.get("device_id"), python_device.get("device_id"))
                self.assertEqual(pascal_identity.get("vendor_id"), python_identity.get("vendor_id"))
                self.assertEqual(pascal_identity.get("device_id"), python_identity.get("device_id"))
                self.assertEqual(
                    pascal_device.get("driver", {}).get("status"),
                    python_device.get("driver", {}).get("status"),
                    "driver status is the fact the certification question turns on",
                )

    def test_the_source_is_present(self) -> None:
        self.assertTrue(SOURCE.is_file(), "the Pascal program moved; update this test")


if __name__ == "__main__":
    unittest.main()
