# WSM Desktop - "Vyshnia"

> English translation. The canonical document is [README.md](README.md);
> in any disagreement the Ukrainian text wins.

> Our own integral system in Free Pascal: the kernel is the interface, and every program is a window.

**Vyshnia** is one system from boot to programs: windows, menus, font, packages and hardware control. No terminal and no window server; the idea is inspired by the first Macintosh, the code and look are ours. The active stack is the FPC kernel/UI and Bazar; GNU Guix belongs to the previous archived line and is not active build scaffolding or a package-manager dependency.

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
