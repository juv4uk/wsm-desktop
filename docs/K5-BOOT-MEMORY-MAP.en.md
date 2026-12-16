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

## PCI MMIO mapping verification

`bootloader_api 0.11.17` does **not** enable a physical-memory mapping
by default: `Mappings::new_default()` sets
`physical_memory = None`. This adapter therefore requires the boot
configuration to explicitly set `Some(Mapping::FixedAddress(offset))`
with a page-aligned, non-conflicting virtual offset. Without it,
`WsmBootMemoryMapInit` rejects the absent offset and the DMA/MMIO
helpers fail closed.

When enabled, the bootloader maps physical addresses from zero through the
maximum of the last UEFI/BIOS memory-region end and 4 GiB. This covers
addresses commonly used for PCI BARs, but page presence alone does not prove
the correct cache type.

`WsmPciMmioRangeIsMapped` walks every 4 KiB page in the range and
checks that the active page tables map it to the expected physical address.
The work is bounded to 16 MiB per request. The x86 callback reads CR3 and
uses the BootInfo RAM map only to validate physical pages containing page
tables.

This proof means only that the range is already mapped to the correct physical
pages. It does **not** create a mapping, read/write BAR registers, or verify
PAT/MTRR or UC/WC cache attributes. The device must not be treated as ready
for register I/O until a separate MMIO cache-policy mechanism exists.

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
