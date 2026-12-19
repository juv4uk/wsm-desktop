# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Bazar verification runs use a dedicated, non-cancellable FPC workflow."""

from pathlib import Path
import unittest


def _wsm_text(path):
    """Читає текст так, як він лежить у дереві: JSON і YAML - UTF-8 (їхні
    специфікації іншого не знають), решта джерел - KOI8-U або UTF-8."""
    path = __import__("pathlib").Path(path)
    raw = path.read_bytes()
    try:
        return raw.decode("utf-8")
    except UnicodeDecodeError:
        return raw.decode("koi8-u")

ROOT = Path(__file__).resolve().parents[1]
WORKFLOW = ROOT / ".github" / "workflows" / "bazar.yml"
SYSTEM_WORKFLOW = ROOT / ".github" / "workflows" / "fpc-build.yml"


def _text() -> str:
    return _wsm_text(WORKFLOW)


class BazarJobPolicy(unittest.TestCase):
    def test_workflow_exists(self) -> None:
        self.assertTrue(WORKFLOW.is_file(), "Bazar workflow відсутній")

    def test_bazar_job_is_independent_and_not_cancelled_by_new_pushes(self) -> None:
        text = _text()
        self.assertIn("name: Bazar", text)
        self.assertIn("\njobs:\n  bazar:\n", text)
        self.assertIn("Build and test Bazar with FPC 3.2.2", text)
        self.assertIn("cancel-in-progress: false", text)
        self.assertIn(
            "group: bazar-${{ github.event.pull_request.number || github.ref }}-${{ github.sha }}",
            text,
        )
        self.assertIn("make -C tools/pascal bazar", text)
        self.assertIn("tools/pascal/bazar test", text)
        self.assertIn("tools/pascal/bazar narinfo-test", text)
        self.assertIn("bash tests/test-bazar-published-cache.sh", text)
        self.assertIn("Compile host-integrated Bazar window self-test (#1272)", text)
        self.assertIn("ui/tests/vy_packages_host_selftest.lpr", text)
        self.assertIn("ui/build/vy-packages-host-selftest", text)
        self.assertIn("make -C tools/pascal bazar-narinfo-render-selftest", text)
        self.assertIn("make -C ui build/packages-selftest", text)
        self.assertIn("ui/build/packages-selftest --selftest", text)
        self.assertIn("timeout 30s make -C tools/pascal bazar-trust-selftest", text)
        self.assertIn("make -C tools/pascal bazar-manager-list-selftest", text)
        self.assertNotIn("apt-get install -y guix", text)
        self.assertNotIn("guix time-machine", text)

    def test_bazar_runs_on_main_push_and_pull_request_events(self) -> None:
        text = _text()
        self.assertIn("\n  push:\n", text)
        self.assertIn("\n  pull_request:\n    paths:\n", text)
        self.assertIn(
            "ref: ${{ github.event.pull_request.head.sha || github.sha }}",
            text,
        )

    def test_all_package_and_gui_inputs_trigger_the_workflow(self) -> None:
        text = _text()
        for path in (
            "tools/pascal/bazar*.pas",
            "bazar/**",
            "tests/test-bazar-published-cache.sh",
            "tools/pascal/Makefile",
            "ui/src/**",
            "ui/tests/vy_packages_selftest.lpr",
            "ui/tests/vy_packages_host_selftest.lpr",
            "ui/Makefile",
            "tests/test_bazar_workflow_run_policy.py",
        ):
            with self.subTest(path=path):
                self.assertEqual(text.count(f'      - "{path}"'), 2)

    def test_bazar_is_not_inside_the_system_workflow(self) -> None:
        system = _wsm_text(SYSTEM_WORKFLOW)
        jobs = system.split("\njobs:\n", 1)[1]
        self.assertNotIn("\n  bazar:\n", jobs)
        # Активну збірку системи новий push не скасовує (#1765).
        self.assertIn("cancel-in-progress: false", system)

    def test_fpc_job_pins_compiler_and_never_installs_guix(self) -> None:
        text = _text()
        self.assertIn("fp-compiler-3.2.2", text)
        self.assertIn('test "$(fpc -iV)" = "3.2.2"', text)
        self.assertNotIn("apt-get install -y guix", text)
        self.assertNotIn("guix time-machine", text)


if __name__ == "__main__":
    unittest.main()
