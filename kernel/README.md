# FPC kernel / ядро

**Стан:** K0 skeleton, build-only. ELF compile/link is not UEFI boot evidence. QEMU/OVMF and the real Vyshnia frame remain open acceptance gates.

## Files

- `src/entry.s` — new minimal x86-64 entry. It preserves the bootloader 0.11.17 handoff: `&BootInfo` arrives in RDI; the entry installs a 64 KiB stack and calls the FPC UNIT.
- `src/wsm.bootinfo.pas` — transferred BootInfo Optional-u64 decoder.
- `src/wsm.gop_surface.pas` — transferred borrowed GOP pixel surface with descriptor, stride, buffer-length and overflow checks.
- `src/wsm.kernel_entry.pas` — new adapter that reads the measured framebuffer descriptor and paints test panels; not the final Vyshnia scene.
- `tests/wsm_kernel_entry_selftest.lpr` — host-side RGB/BGR and fail-closed tests for the BootInfo-to-GOP path.

## Provenance

The two transferred Pascal units are from `juv4uk/wsm-os-lisp@f5b78005d448d91bb3f1e3688e49cd47bc49ea88`:

- `src/wsm.bootinfo.pas`, blob `241566d159c669b319fd30fe153a9b57e37a22eb`.
- `src/wsm.gop_surface.pas`, blob `48cc9841abf28fd8d9b12e96f3e0a24bc50b1817`.

BootInfo ABI facts come from that commit's `docs/TARGET-BOOT-HANDOFF-ABI.md` and `docs/GOP-CONSOLE.md`. The linker layout is adapted from its `src/linker.ld` (blob `5d148dc10224b5045bd9f16f66fc40c71929b4d9`). No FPC PROGRAM startup, Rust/Lisp runtime or legacy Linux image code is brought into this kernel slice.

## Reproducible build

Run `make -C kernel`. The build script pins the FPC `x86_64-embedded` archive by SHA-256, compiler version and upstream source commit:

- FPC `3.3.1-22376-g84cd293940`.
- Source commit `84cd293940dea626e257f3dd0a903d9243fbae2c`.
- Archive SHA-256 `06fade988002dc867589a481e6cd716fda44594f069db8e3298b5dd3c7c75b7b`.

`bash kernel/test-host.sh` compiles and runs the independent host test with FPC 3.2.2. CI also compiles the embedded units, links ELF64/x86-64 and requires an empty undefined-symbol table. The first K0 slice does **not** claim QEMU boot, screenshot parity or physical-hardware support.
