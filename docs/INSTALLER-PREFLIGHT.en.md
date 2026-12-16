# Native FPC installer preflight

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **Status:** FPC read-only preflight; APPLY is not implemented.

## Entry point

- Source: tools/pascal/wsm_preflight.pas
- CLI: wsm-preflight
- Self-test: make -C tools/pascal wsm-preflight-selftest

Input is a key/value stream on stdin. Native and WASI builds have separate
configurations. WASI does not read host environment variables or filesystem
permissions unless those capabilities are part of its declared contract.

## Verdict

Criteria return pass, fail or not-run. Incomplete is not a pass. A missing
hardware report is missing evidence, not proof that the machine is broken.
Unknown values are never promoted to success.

Preflight reads available host facts and does not write to disks. It does not
install packages, create filesystems or install a bootloader.

```sh
make -C tools/pascal wsm-preflight-selftest
```

Canonical Ukrainian document: [INSTALLER-PREFLIGHT.md](INSTALLER-PREFLIGHT.md).