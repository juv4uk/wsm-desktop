# FPC-native UEFI preview ISO

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> English translation. The canonical document is [FPC-ISO-BUILD.md](FPC-ISO-BUILD.md); in any
> disagreement the Ukrainian text wins.

This is the first optical-media packaging step for the FPC K0 boot path. It
wraps the already-built EFI System Partition (FAT) into an ISO 9660 image with
an EFI El Torito no-emulation boot entry.

It is deliberately called a **UEFI preview ISO**. It is not yet a complete
desktop distribution: the current payload is the K0 freestanding kernel and
its EFI loader, not a finished desktop runtime, network/audio stack, or
installer.

## Build

Build the kernel using the existing FPC 3.3.1 toolchain path:

```sh
bash kernel/build-uefi-image.sh kernel/out
```

Or build the active FPC layers first:

```sh
make fpc-system
```

Then package either the kernel output directory or the parent FPC system build:

```sh
bash scripts/build-fpc-iso.sh kernel/out build/fpc-iso
# or:
bash scripts/build-fpc-iso.sh build/fpc-system build/fpc-iso
```

The packager expects these outputs from the existing UEFI image builder:

- `esp.fat` — FAT EFI System Partition containing `EFI/BOOT/BOOTX64.EFI`
  and `kernel-x86_64`;
- `wsm-k0-uefi.img` — GPT disk image with that same FAT partition at LBA 2048;
- `kernel-x86_64` — linked freestanding kernel ELF.

Required host tools are `xorriso`, `mtools` and `dosfstools`, in addition
to the ordinary coreutils used by the kernel build. The CI packaging workflow
installs these tools and runs a synthetic-fixture test.

## Outputs

The output directory contains:

- `wsm-fpc-uefi-preview.iso` — ISO 9660 image, bootable through EFI El Torito;
- `manifest.txt` — source/toolchain identity, input hashes, output size and
  ISO SHA-256;
- `SHA256SUMS` — checksums for the ISO, manifest and El Torito report;
- `eltorito-report.txt` — xorriso's inspection of the boot catalogue.

The ISO also contains the EFI boot image and copies of the kernel/disk image
with a build manifest and checksums. Before creating the ISO, the packager
checks that the standalone FAT image matches the same partition embedded in
the GPT disk image. After creation it extracts both images from the ISO and
compares them byte-for-byte with the inputs.

## Reproducibility

The default `SOURCE_DATE_EPOCH` is `315532800` (1980-01-01 00:00:00 UTC).
Set it explicitly for a release build. The packager normalizes all staged file
directory modification times with `touch`, and passes the same epoch to xorriso
for deterministic volume/catalog dates. It also fixes the volume ID and preparer
ID. The test builds the same
fixture twice and requires identical ISO bytes. Reproducibility across
different xorriso versions is not claimed; the exact xorriso version is
recorded in `manifest.txt`.

```sh
SOURCE_DATE_EPOCH=315532800 \
  bash scripts/build-fpc-iso.sh kernel/out build/fpc-iso
(
  cd build/fpc-iso
  sha256sum --check SHA256SUMS
)
```

## Validation boundary

The packaging self-test validates the ISO filesystem, EFI El Torito catalogue,
round-trip payload bytes, checksums and reproducibility. CI separates build
from boot acceptance:

1. The `Free Pascal build` job creates the ISO, `manifest.txt` and
   `SHA256SUMS`, then uploads them as the `wsm-fpc-iso-*` artifact alongside
   the FPC framebuffer verifier.
2. The `OVMF/QEMU ISO acceptance (CD-ROM + TCG)` job downloads that exact ISO
   from the same workflow run, verifies `SHA256SUMS`, `iso_sha256` and the exact
   `source_commit`, then boots the ISO as a read-only CD-ROM (`-cdrom`) under
   OVMF with `-accel tcg,thread=single`. The serial log must contain
   `UEFI QEMU DVD-ROM`, proving that firmware selected the optical boot path.
3. The runner executes the existing kernel, keyboard, mouse and window-manager
   assertions, captures a framebuffer and compares it with
   `ui/expected/kernel-boot.pbm`. QEMU exits through the monitor; forced
   termination is never accepted as PASS.

The `wsm-qemu-iso-acceptance-*` artifact contains the ISO manifest/checksums and
El Torito report, `serial.log`, `acceptance-assertions.txt`, QEMU stdout/stderr,
QEMU command line and `frame.ppm`,
and `acceptance.txt` with the ISO SHA-256, source commit, QEMU/OVMF versions,
firmware hashes and exit result/reason. This is the automated acceptance
evidence tracked by [issue #1683](https://github.com/juv4uk/wsm-desktop/issues/1683):
it proves an x86_64 UEFI TCG guest, not physical hardware compatibility.

Release publication is not automatic; the preview ISO remains a draft until
the owner makes a separate decision.
