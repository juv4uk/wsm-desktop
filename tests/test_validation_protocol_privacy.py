# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Privacy/evidence guardrails for the display and network validation protocols."""

from __future__ import annotations

import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DISPLAY_PROTOCOL = ROOT / "docs" / "testing" / "DISPLAY-COMPATIBILITY.md"
NETWORK_PROTOCOL = ROOT / "docs" / "testing" / "NETWORK-READINESS.md"


class ValidationProtocolPrivacyTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.display = DISPLAY_PROTOCOL.read_text(encoding="utf-8")
        cls.network = NETWORK_PROTOCOL.read_text(encoding="utf-8")

    def test_display_protocol_never_exports_the_raw_kernel_command_line(self) -> None:
        self.assertIn("Не збер╕гати та не експортувати `/proc/cmdline` ц╕лком", self.display)
        self.assertNotIn("cat /proc/cmdline", self.display)
        self.assertIn("allowlisted parser", self.display)

    def test_display_identity_is_opaque_by_default(self) -> None:
        self.assertIn("opaque report-local display ID ╕з сан╕тизованими capability facts", self.display)
        self.assertIn("manufacturer/model/name strings з EDID за замовчуванням", self.display)
        self.assertIn("явно╖ згоди", self.display)

    def test_network_not_collected_is_coverage_not_a_verdict(self) -> None:
        self.assertIn("`not-collected` - це **маркер покриття collector-а**", self.network)
        self.assertIn("Пох╕дний verdict для такого р╕вня ма╓ бути `unknown`", self.network)
        self.assertIn("`not-tested`", self.network)
        self.assertIn("`not-detected`", self.network)
        self.assertIn("не задовольня╓ installation-/first-boot-critical evidence gate", self.network)


    def test_displayid_parser_cves_remain_a_security_gate(self) -> None:
        audit = (ROOT / "docs" / "hardware" / "UPSTREAM-TOOLING-ADDENDUM-2026-11-25.md").read_text(encoding="utf-8")
        self.assertIn("CVE-2026-112271", audit)
        self.assertIn("CVE-2026-112272", audit)
        self.assertIn("through 0.4.0", audit)
        self.assertIn("RHEL-рел╕зи не уражен╕", audit)
        self.assertIn("пол╕тикою **default-off**", audit)
        self.assertIn("ан╕ з п╕двищеними, ан╕ без п╕двищених прив╕ле╖в", audit)
        self.assertIn("Спец╕ально сформований EDID сл╕д вважати untrusted input", audit)
        self.assertIn("Amazon Linux 2023 та Amazon Linux 2027 Preview як **Pending Fix**", audit)
        self.assertIn("т╕ сам╕ downstream packages як **Not Affected**", audit)
        self.assertIn("2026-11-25", audit)

    def test_network_endpoint_consent_discloses_source_ip_visibility(self) -> None:
        self.assertIn("source/egress-IP visibility", self.network)
        self.assertIn("NAT/proxy egress address", self.network)
        self.assertIn("resolver або endpoint може логувати ц╕ дан╕", self.network)
        self.assertIn("source/egress IP не збер╕га╓ться в публ╕чному profile record", self.network)


if __name__ == "__main__":
    unittest.main()
