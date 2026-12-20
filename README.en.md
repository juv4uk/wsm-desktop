# WSM Desktop - "Vyshnia"

> English translation. The canonical document is [README.md](README.md);
> in any disagreement the Ukrainian text wins.

> Our own integral system in Free Pascal: the kernel is the interface, and every program is a window.

**Vyshnia** is one system from boot to programs: windows, menus, font, packages and hardware control. No terminal and no window server; the idea is inspired by the first Macintosh, the code and look are ours. The active stack is the FPC kernel/UI and Bazar; GNU Guix belongs to the previous archived line and is not active build scaffolding or a package-manager dependency.

## Kistochka: first reproducible self-rebuild

**20 December 2026** marks the first verified two-generation rebuild of the Kistochka compiler:

1. **Stage 0 - Free Pascal 3.2.2** builds the bootstrap compiler.
2. **Stage 1 - Kistochka** runs and compiles its own `kistochka.lpr` with its required units.
3. **Stage 2 - Stage 1** runs again and rebuilds the same sources.

Stage 1 and Stage 2 are byte-for-byte identical: both ELF files are 322,751 bytes with SHA-256 `86b1382a719d0ec574105ef80739a654450e676279cca5ab8438e4daec668f08`. The check is part of `make -C tools/pascal kistochka-selftest` through `tools/pascal/kistochka/tests/selfbuild_stage_chain.sh`.

The local full test run on FPC 3.2.2 exited successfully: AST 40/40, 180 FPC fixtures, 2 ObjFPC fixtures, 288 assembler forms, KOI8-U 822/0; kernel coverage was parse 27/30 and codegen 10/30.

**Scope matters:** the FPC-built Stage 0 (173,744 bytes; SHA-256 `b7c91cbf125ce4e5944511f5810cc685aa6687b76ebe7ff38b13c7b29b378543`) is not byte-identical to Kistochka-built Stage 1 (322,751 bytes). We have proven Stage 1 -> Stage 2 reproducibility, not FPC-vs-Kistochka binary equivalence, complete code generation for every tool/test source, or a self-built Vyshnia kernel/image. DDC is not yet applicable.

Implementation: [Stage 0 -> 1 -> 2 regression test](https://github.com/juv4uk/wsm-desktop/commit/1fec7a325cec011d804e0be337016793ce1672be).

## Try it

The kernel in QEMU on Windows (by default a machine close to the owner's hardware, 960x540):

```powershell
powershell -File kernel\run-qemu.ps1
```

Without a local image the script downloads one from the latest green `main` build (needs a signed-in `gh`). Details: [kernel/README.md](kernel/README.md). The same interface on Windows or Linux without the kernel: [ui/README.md](ui/README.md).

Installation belongs to the Vyshnia FPC windows (`ui/src/vy_install*.pas`, Packages). The current implementation is a safe read-only preview: the production lifecycle and destructive APPLY are not implemented, and physical disks are not modified. See [INSTALLER-UI.md](docs/INSTALLER-UI.md). Former Guix/Calamares/CLI/TUI instructions are retained as [archive material](docs/ROADMAP.md#спадок-guix).

## State

Verified in QEMU only, **not on physical hardware**: UEFI boot, own heap, timer and interrupts, CPU/memory/ACPI/PCI report, one window system shared with the host (desktop icons, menus, windows, keyboard shortcuts), PS/2 keyboard and mouse, absolute mouse in virtual machines.

Not working yet: windows inside the kernel have no files, network or packages behind them and nothing is saved; no USB, disk, network, sound or GPU drivers; the system cannot be installed on a computer.

Decisions: [ADR 0014](docs/decisions/0014-integral-system.md), [ADR 0015](docs/decisions/0015-no-terminal-gui-managed-system.md), [ADR 0032](docs/decisions/0032-fpc-kernel.md), [ADR 0033](docs/decisions/0033-hardware-oriented-system.md). Statuses of the ADRs are changed only by the owner.

## Stage

Pre-alpha. The pre-releases `0.1.0-rc1`, `0.1.0-rc2` and `0.1.0-rc3` belong to the earlier Guix line; `0.1.0-rc4` is described in [RELEASE-INFO.json](RELEASE-INFO.json) but **not published**.

## Licensing and project identity

All work created for WSM Desktop in this repository - code, configuration, tests and documentation - is released under the **VOLNOSTI** licence. See [LICENSE](LICENSE) and [docs/LICENSING.md](docs/LICENSING.md).

Third-party components - GNU Guix, Calamares, Nonguix, Linux, drivers, firmware - keep their own licences. This licence does not change them and does not relicense them.
