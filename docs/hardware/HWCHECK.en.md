# WSM hardware report (FPC)

*English translation. The canonical document is [HWCHECK.md](HWCHECK.md) (Ukrainian).*

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

- **Status:** PCI-only; all other hardware and functional capabilities remain `NOT_VERIFIED`.

- **Active source:** tools/pascal/wsm_hwcheck.pas.
- **Scope:** read-only PCI identity from Linux sysfs; this is not a complete hardware inventory or compatibility certification.
- **Build:** make -C tools/pascal wsm-hwcheck.
- **Selftest:** make -C tools/pascal wsm-hwcheck-selftest.

## Run

From the repository root:

```sh
make -C tools/pascal wsm-hwcheck
./tools/pascal/wsm-hwcheck > hw.json
```

The program writes JSON to stdout and does not accept Python CLI options. It reads /sys/bus/pci/devices, PCI identity and available driver bindings. If the PCI bus cannot be accessed or no device can be read, the command exits with an error; an empty report is not a successful result.

## What the current FPC collector does not collect

- CPU flags or x86-64 ISA levels;
- USB topology, memory inventory, block-device or filesystem topology;
- GPU connector/EDID graph or functional rendering/display tests;
- network connectivity, audio, Bluetooth, camera or suspend/resume;
- proof that firmware was accepted by a device.

A PCI identity report is therefore not a complete hardware profile. A missing device record does not prove that the physical device is absent; a driver binding does not prove that the function works.

## History

The previous Python collector in wsm_hwcheck/ and its shell/Python wrappers were removed on 2026-12-16. Its broader fields and runtime diagnostics must not be attributed to the current FPC program. Historical release reports remain provenance artifacts, not the active collector contract.
