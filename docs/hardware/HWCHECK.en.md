# Native WSM hardware report collector

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **Status:** a native FPC read-only collector/reader is available. Inventory
> data is not functional hardware certification.

## Entry point

- Source: tools/pascal/wsm_hwcheck.pas
- Build: make -C tools/pascal wsm-hwcheck
- Self-test: make -C tools/pascal wsm-hwcheck-selftest

The tool collects available local host facts and emits a JSON report. It does
not read private serials, MAC addresses, UUIDs or WWNs; it does not write to
disks or execute installer commands.

## Interpretation

A PCI/USB ID, sysfs binding or installed driver is inventory evidence, not
proof of acceleration, audio playback, Wi-Fi roaming or suspend/resume. Those
claims require separate functional tests with explicit scope and results.
Tests that were not run remain not-assessed/unknown.

Report format: [REPORT-FORMAT.md](REPORT-FORMAT.md).