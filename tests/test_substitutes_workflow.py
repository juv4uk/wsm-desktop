# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""The H170 Free substitute workflow publishes a fixed, pinned upstream-only manifest."""

from __future__ import annotations

import re
import unittest
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[1]
WORKFLOW = ROOT / ".github" / "workflows" / "substitutes.yml"


class SubstituteWorkflowTests(unittest.TestCase):
    def setUp(self) -> None:
        self.text = WORKFLOW.read_text(encoding="utf-8")
        self.data = yaml.safe_load(self.text)
        self.events = self.data[True]
        self.job = self.data["jobs"]["publish"]
        self.steps = self.job["steps"]

    def step(self, needle: str) -> dict:
        for step in self.steps:
            if needle in (step.get("name") or ""):
                return step
        raise AssertionError(f"no step matching {needle!r}")

    def test_workflow_parses_and_targets_main_only(self) -> None:
        self.assertIn("publish", self.data["jobs"])
        self.assertIn("workflow_dispatch", self.events)
        self.assertEqual(self.events["push"]["branches"], ["main"])
        self.assertEqual(self.job["if"], "${{ github.ref == 'refs/heads/main' }}")

    def test_official_ci_key_is_authorized_before_any_guix_build(self) -> None:
        # Порожній ACL демона = жодного підписаного substitute: Guix і Perl збираються з коду,
        # і крок «Record pinned Guix channel revision» упирається в timeout (прогін 48959087744).
        install = self.step("Install GNU Guix")["run"]
        self.assertIn('guix" archive --authorize < "$KEY"', install)
        names = [step.get("name") or "" for step in self.steps]
        self.assertLess(
            names.index(self.step("Install GNU Guix")["name"]),
            names.index(self.step("Record pinned Guix channel revision")["name"]),
        )

    def test_only_real_store_paths_reach_baking(self) -> None:
        # Сторонній stdout у PATHS_FILE (прогін 49443521572) зависав у випіканні NAR на 15 хвилин.
        run = self.step("Evaluate and build")["run"]
        clean = run.index("""grep -E '^/gnu/store/[a-z0-9]{32}-' "$PATHS_FILE" | sort -u""")
        self.assertLess(clean, run.index("NEW=0"))

    def test_push_trigger_is_limited_to_release_inputs(self) -> None:
        paths = set(self.events["push"]["paths"])
        self.assertTrue({
            ".github/workflows/substitutes.yml",
            "channels.lock.scm",
            "drivers/profiles/h170-free-packages.scm",
            "drivers/profiles/wsm-channel-packages.scm",
            "tools/pascal/Makefile",
            "tools/pascal/wsm_narinfo_to_release_urls.pas",
        }.issubset(paths))
        self.assertIn("wsm/**", paths)

    def test_narinfo_rewriter_is_the_native_fpc_tool(self) -> None:
        step = self.step("Prepare immutable Release assets and Pages metadata")
        self.assertIn("make -C tools/pascal narinfo-tool", step["run"])
        self.assertIn("build/fpc/wsm-narinfo-to-release-urls", step["run"])
        self.assertIn("fp-compiler-3.2.2", self.text)
        self.assertIn("fp-units-fcl", self.text)

        root_make = (ROOT / "Makefile").read_text(encoding="utf-8")
        pascal_make = (ROOT / "tools" / "pascal" / "Makefile").read_text(encoding="utf-8")
        selftest_workflow = (
            ROOT / ".github" / "workflows" / "narinfo-fpc-selftest.yml"
        ).read_text(encoding="utf-8")
        self.assertIn(
            "check-narinfo:\n\t$(MAKE) -C tools/pascal narinfo-selftest",
            root_make,
        )
        self.assertIn("narinfo-selftest: narinfo-tool", pascal_make)
        self.assertIn("make -C tools/pascal narinfo-selftest", selftest_workflow)

    def test_pinned_guix_checkout_cache_uses_the_lock_files(self) -> None:
        step = self.step("Restore or save the pinned Guix checkout cache")
        self.assertEqual(step["uses"], "actions/cache@v4")
        self.assertEqual(step["with"]["path"], "~/.cache/guix/checkouts")
        self.assertIn("hashFiles('channels.lock.scm', 'channels/*.scm')", step["with"]["key"])
        self.assertEqual(step["with"]["restore-keys"], "guix-checkouts-")

    def test_no_arbitrary_package_shell_input_exists(self) -> None:
        self.assertNotIn("inputs:", self.text)
        self.assertNotIn("github.event.inputs", self.text)
        self.assertNotIn("PACKAGES=", self.text)

    def test_time_machine_uses_direct_transport_lock_without_changing_pins(self) -> None:
        step = self.step("Materialize a direct Codeberg channel lock for Guix")
        run = step["run"]
        self.assertIn("sed 's|https://git.guix.gnu.org/guix.git|https://codeberg.org/guix/guix.git|g'", run)
        self.assertIn("diff -u", run)
        self.assertIn('(commit "4e5195be20d9b124df8a8bb69213412236e4668e")', run)
        self.assertIn('"9edb3f66fd807b096b48283debdcddccfea34bad"', run)
        self.assertIn('"BBB0 2DDF 2CEA F6A8 0D1D  E643 A2A0 6DF2 A33A 54FA"', run)
        self.assertNotIn("git config --global", run)
        self.assertIn("GUIX_CHANNEL_LOCK=$LOCK", run)
        record = self.step("Record pinned Guix channel revision")["run"]
        build = self.step("Evaluate and build the fixed H170 Free manifest")["run"]
        self.assertIn('guix time-machine -C "$GUIX_CHANNEL_LOCK"', record)
        self.assertEqual(build.count('guix time-machine -C "$GUIX_CHANNEL_LOCK"'), 4)
        self.assertNotIn("--disable-authentication", self.text)

    def test_pinned_guix_bootstrap_uses_only_the_official_ci_substitute(self) -> None:
        install = self.step("Install GNU Guix 1.5.0")["run"]
        self.assertIn("--substitute-urls=https://ci.guix.gnu.org", install)
        self.assertNotIn("bordeaux.guix.gnu.org", install)
        self.assertNotIn("--no-substitutes", install)
        self.assertNotIn("--disable-authentication", self.text)

    def test_build_uses_the_exact_locked_manifest(self) -> None:
        build = self.step("Evaluate and build the fixed H170 Free manifest")["run"]
        self.assertIn('guix time-machine -C "$GUIX_CHANNEL_LOCK"', build)
        self.assertIn("--manifest=drivers/profiles/h170-free-packages.scm", build)
        self.assertIn("--dry-run", build)
        self.assertIn("--no-grafts", build)
        self.assertIn('-lt 20', build)
        self.assertIn("20 manifest roots", build)
        # Пакети каналу VOLNOSTI збираються з тим самим lock і тим самим ключем підпису.
        self.assertIn("--manifest=drivers/profiles/wsm-channel-packages.scm", build)
        self.assertIn("build -L . --dry-run", build)
        bake = self.step("Bake signed NARs into the local substitute cache")["run"]
        self.assertIn("EXPECTED_STORE_PATH_COUNT", bake)
        self.assertIn('-eq "$EXPECTED_STORE_PATH_COUNT"', bake)
        prepare = self.step("Prepare immutable Release assets and Pages metadata")["run"]
        self.assertIn("EXPECTED_STORE_PATH_COUNT", prepare)

    def test_the_wsm_manifest_ships_only_our_fpc_packages(self) -> None:
        manifest = (ROOT / "drivers" / "profiles" / "wsm-channel-packages.scm").read_text(encoding="utf-8")
        for expected in ("fpc-trunk", "wsm-hwcheck-fpc", "vyshnia-m0", "vyshnia-fp"):
            with self.subTest(expected=expected):
                self.assertIn(expected, manifest)
        # Python-пакет лишається поза кешем (ADR 0014, питання ліцензії #367).
        self.assertNotIn("wsm-tools", manifest)
        self.assertNotIn("nonguix", manifest)

    def test_the_package_manifest_excludes_owned_and_nonfree_payloads(self) -> None:
        manifest = (ROOT / "drivers" / "profiles" / "h170-free-packages.scm").read_text(encoding="utf-8")
        for forbidden in (
            '"wsm-tools"',
            '"wsm-live-tools"',
            '"linux-firmware"',
            '"nvidia-firmware"',
            '"nonguix"',
            '"intel-microcode"',
        ):
            with self.subTest(forbidden=forbidden):
                self.assertNotIn(forbidden, manifest)

    def test_signing_key_is_ephemeral_and_private_material_never_leaves_runner(self) -> None:
        step = self.step("Create an ephemeral Guix signing key for this cache run")
        self.assertIn("sudo guix archive --generate-key", step["run"])
        self.assertIn("/etc/guix/signing-key.sec", step["run"])
        self.assertIn("/etc/guix/signing-key.pub", step["run"])
        self.assertIn("ephemeral runner", step["run"])
        self.assertNotIn("WSM_SUBSTITUTES_SIGNED=false", self.text)
        self.assertNotIn("GUIX_SIGNING_KEY", self.text)
        self.assertNotIn("secrets.GUIX_SIGNING_KEY", self.text)
        self.assertNotIn("vars.GUIX_SIGNING_PUBLIC_KEY", self.text)
        self.assertNotIn("signing-key.sec", self.text.split("gh release upload", 1)[-1])
        self.assertEqual(self.data["permissions"]["attestations"], "write")
        self.assertEqual(self.data["permissions"]["artifact-metadata"], "write")

    def test_a_running_cache_build_is_not_cancelled_and_retries_get_unique_tags(self) -> None:
        # Раніше кожен запуск скасовувався наступним push ще до публікації, тож кеш не
        # з'явився жодного разу. Запуск, що йде, доходить до кінця; один новіший чекає.
        self.assertIn("cancel-in-progress: false", self.text)
        self.assertNotIn("cancel-in-progress: true", self.text)
        self.assertIn('CACHE_TAG="h170-free-cache-${GITHUB_RUN_ID}-attempt-${GITHUB_RUN_ATTEMPT}"', self.text)
    def test_public_key_and_provenance_are_published_and_attested(self) -> None:
        prepare = self.step("Prepare immutable Release assets and Pages metadata")["run"]
        self.assertIn("./site/signing-key.pub", prepare)
        self.assertIn("./site/provenance.json", prepare)
        self.assertIn("./site/SHA256SUMS", prepare)
        self.assertIn("private_key_published", prepare)
        self.assertIn("ephemeral-per-run", prepare)
        self.assertIn("./site/signing-key.pub", self.text)
        self.assertIn("actions/attest@v4", self.text)
        self.assertIn("subject-path:", self.text)

    def test_guix_publish_uses_the_explicit_key_pair_and_cache(self) -> None:
        step = self.step("Bake signed NARs into the local substitute cache")["run"]
        self.assertIn("--cache=", step)
        self.assertIn("--compression=zstd:9", step)
        self.assertIn("--public-key=/etc/guix/signing-key.pub", step)
        self.assertIn("--private-key=/etc/guix/signing-key.sec", step)
        self.assertIn("narinfo_url", step)
        self.assertIn("sed -n 's/^URL: //p'", step)
        self.assertIn('case "$nar_url" in', step)
        self.assertIn("nar/*)", step)
        self.assertIn('curl -fsS "http://127.0.0.1:3000/$nar_url"', step)
        self.assertIn("baked", step)

    def test_guix_publish_runs_as_the_runner_user_with_access_to_key_and_cache(self) -> None:
        """Прогін 49477413651: без sudo guix publish не прочитав /etc/guix/signing-key.pub."""
        bake = self.text.split("Bake signed NARs", 1)[1].split("Prepare immutable", 1)[0]
        self.assertNotIn("sudo nohup guix publish", bake)
        self.assertIn('sudo chmod 0711 /etc/guix', bake)
        self.assertIn('sudo chown "$(id -u):$(id -g)" /etc/guix/signing-key.sec /etc/guix/signing-key.pub', bake)
        self.assertIn('-o "$(id -u)" -g "$(id -g)" "$CACHE_DIR"', bake)
        # секретний ключ не копіюється: лише змінюється власник, права лишаються 0600 з кроку створення
        self.assertNotIn("cp /etc/guix/signing-key.sec", bake)

    def test_narinfo_is_stored_from_the_http_response_not_expected_in_the_cache_dir(self) -> None:
        """Прогін 49589209771: NAR 24 з 24, narinfo 0, бо guix publish не пише їх у теку кешу."""
        step = self.step("Bake signed NARs into the local substitute cache")["run"]
        self.assertIn('cp "$info_file" "$CACHE_DIR/${hash}.narinfo"', step)
        self.assertLess(step.index('cp "$info_file"'), step.index('INFO_COUNT="$('))

    def test_channel_clone_is_retried_after_network_failures(self) -> None:
        """Прогони 49589209771 і 49596569192: SSL error при клоні каналу, а не наш код."""
        step = self.step("Record pinned Guix channel revision")["run"]
        self.assertIn("for attempt in 1 2 3 4 5", step)
        self.assertIn("timeout 600 guix time-machine", step)
        self.assertIn("exit 1", step)
        self.assertIn("describe -f channels", step)

    def test_release_assets_and_pages_are_both_deployed(self) -> None:
        self.assertIn("gh release create", self.text)
        self.assertIn("gh release upload", self.text)
        self.assertIn("actions/upload-pages-artifact@v3", self.text)
        self.assertIn("actions/deploy-pages@v4", self.text)
        self.assertIn("h170-free-cache-", self.text)
        self.assertIn("signing-key.pub", self.text)
        self.assertIn("SHA256SUMS", self.text)
        self.assertIn("provenance.json", self.text)

    def test_release_stays_draft_until_attestation_and_readback_pass(self) -> None:
        create = self.text.index("gh release create")
        upload = self.text.index("gh release upload")
        attest = self.text.index("uses: actions/attest@v4")
        readback = self.text.index("Read back and verify the draft Release assets")
        publish = self.text.index("Publish the verified H170 Free Release")
        pages = self.text.index("Deploy Pages metadata")
        self.assertLess(create, upload)
        self.assertLess(upload, attest)
        self.assertLess(attest, readback)
        self.assertLess(readback, publish)
        self.assertLess(publish, pages)
        self.assertIn("--draft", self.text[create:attest])
        self.assertIn("gh release download", self.text[readback:publish])
        self.assertIn("sha256sum -c SHA256SUMS", self.text[readback:publish])
        self.assertIn("sha256sum -c metadata.SHA256SUMS", self.text[readback:publish])
        self.assertIn("zstd -t", self.text[readback:publish])
        self.assertIn("draft=false", self.text[publish:pages])

    def test_real_guix_cache_is_verified_by_bazar_before_release_publish(self) -> None:
        verify = self.step("Verify a real Guix narinfo with Bazar before publishing")
        run = verify["run"]
        for required in (
            "make -C tools/pascal bazar",
            "zstd -q -d",
            'tools/pascal/bazar install "$RAW"',
            '--narinfo "$BAD_INFO"',
            '--narinfo "$info"',
            '--trusted-keys "$TRUSTED"',
            "--require-signature",
            "NarHash, NarSize and trusted Signature accepted",
            "NarHash у narinfo не збігається з SHA-256 архіву",
        ):
            with self.subTest(required=required):
                self.assertIn(required, run)
        self.assertIn("libgcrypt20", self.text)
        readback = self.text.index("Read back and verify the draft Release assets")
        verify_at = self.text.index("Verify a real Guix narinfo with Bazar before publishing")
        publish = self.text.index("Publish the verified H170 Free Release")
        self.assertLess(readback, verify_at)
        self.assertLess(verify_at, publish)

    def test_failure_is_reported_without_claiming_success(self) -> None:
        step = self.step("Report publication failure")
        self.assertIn("failure()", str(step.get("if")))
        self.assertIn("No success is claimed", step["run"])

    def test_no_private_key_or_binary_payload_is_committed(self) -> None:
        for marker in ("BEGIN OPENSSH PRIVATE KEY", "(signing-key", "(private-key"):
            self.assertNotIn(marker, self.text)
        blobs = [b for b in re.findall(r"[A-Za-z0-9+/]{64,}={0,2}", self.text)
                 if re.search(r"[g-zG-Z+/]", b)]
        self.assertEqual(blobs, [], f"possible key material: {blobs[:1]}")


if __name__ == "__main__":
    unittest.main()
