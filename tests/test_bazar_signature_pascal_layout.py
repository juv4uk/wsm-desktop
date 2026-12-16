import re
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
SIGNATURE_UNIT = ROOT / "tools" / "pascal" / "bazar_guix_signature.pas"


class BazarSignaturePascalLayoutTests(unittest.TestCase):
    def test_interface_contains_declarations_not_implementations(self) -> None:
        source = SIGNATURE_UNIT.read_text(encoding="utf-8")
        self.assertIn("\ninterface\n", source)
        self.assertIn("\nimplementation\n", source)

        interface = source.split("\ninterface\n", 1)[1].split(
            "\nimplementation\n", 1
        )[0]

        for public_function in (
            "GenerateGuixSigningKeyPair",
            "SignGuixNarInfo",
            "VerifyGuixNarInfoSignature",
        ):
            with self.subTest(public_function=public_function):
                self.assertEqual(
                    len(re.findall(rf"(?m)^function {public_function}\\(", interface)),
                    1,
                    f"{public_function} must have exactly one interface declaration",
                )

        self.assertNotRegex(
            interface,
            r"(?im)^\s*(?:var|begin)\s*$",
            "Pascal interface must not contain implementation sections or bodies",
        )
        self.assertNotIn("TGcry", interface)


if __name__ == "__main__":
    unittest.main()
