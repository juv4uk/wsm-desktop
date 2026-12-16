# K5: BootInfo memory map and permanent DMA arena

Status: implementation draft in the K5 PR stack; FPC witnesses are the acceptance gate.

## Pinned source ABI

The parser follows `bootloader_api = 0.11.17`:
`rust-osdev/bootloader`, tag `v0.11.17`, `api/src/info.rs`.

| Field | BootInfo byte offset | Representation |
|---|---:|---|
| `memory_regions.ptr` | `0x08` | x86-64 pointer, u64 |
| `memory_regions.len` | `0x10` | x86-64 usize, u64 |
| `physical_memory_offset` tag | `0x58` | Optional tag: 0=Some, 1=None |
| `physical_memory_offset` value | `0x60` | little-endian u64 |

`MemoryRegion` is `repr(C)`, 24 bytes: `start:u64`, `end:u64` (exclusive),
then `MemoryRegionKind` at byte 16. The C enum tag is a u32; its payload
(u32) occupies the next four bytes. Variant tags are Usable=0, Bootloader=1,
UnknownUefi=2, UnknownBios=3.

## Read-only page-table access

`wsm_boot_memory_map.pas` validates the pointer, count, metadata extent,
Optional direct-map tag/value and every region descriptor before publishing
an immutable view. It caps traversal at 1024 region descriptors and rejects
invalid ranges or unknown enum tags.

`WsmBootMemoryMapIsReadable` is deliberately narrower than an allocator:
a requested byte range must fit wholly inside exactly one Usable or Bootloader
region. Unknown UEFI/BIOS regions, partial overlaps, ranges crossing adjacent
regions, ambiguous overlaps and arithmetic overflow fail closed. Bootloader
regions are accepted only for read-only page-table reads; this does not make
them allocatable and the callback is not a write permission.

## Permanent DMA page

The x86-64 assembly object reserves one 4096-byte `.bss` object aligned to
4096 bytes. Since it is static kernel-image storage, it has kernel lifetime and
requires no general page allocator or free operation. The page is not DMA-ready
until `WsmDmaArenaX86_64Prove` uses the BootInfo map callback and the active
CR3 walker to prove the complete page is physically contiguous.

The hosted self-test checks the BootInfo parser, range policy, failure paths,
and static symbol alignment/writability. It does **not** invoke CR3 or
dereference the physical direct map. No production kernel entrypoint wiring,
PCI BAR/MMIO mapping, bus mastering, VirtIO disk I/O, QEMU reboot, or package
persistence is claimed by this slice.
