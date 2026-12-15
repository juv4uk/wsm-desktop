# K1 — bounded kernel heap primitive

**State:** implementation slice; native and embedded FPC CI evidence is required before this is treated as verified.

## Contract

`wsm.heap` implements a bounded, first-fit allocator over a caller-supplied RAM region.

- The caller must provide a writable, already mapped region and keep it reserved for the heap's lifetime.
- The base address and returned payloads are 16-byte aligned.
- A fixed 64-byte in-band header records the physical block chain and free-list links.
- Allocation rounds payload sizes up to 16 bytes, splits a free block only when a header and at least 16 payload bytes remain, and returns `nil` for zero-size requests or exhaustion.
- Free accepts only the exact pointer returned by this heap. Foreign pointers, interior pointers and double frees are rejected.
- Adjacent free physical blocks are coalesced in both directions.
- Header magic is bound to the heap cookie, block address, payload size, state and physical neighbours.
- `WsmHeapValidate` checks the physical extent, free-list chain, and exact membership of every free physical block (no omissions, duplicates or cycles). Allocation/free call it before mutation and free validates again after coalescing.

The allocator itself uses no dynamic arrays, strings, `SysUtils`, UEFI services or secondary allocator.

## Deliberate boundaries

This is **not** an FPC `TMemoryManager` installation. It does not replace `GetMem`/`FreeMem`, and it does not yet enable dynamic-array-based units such as `vy_frame` or `vy_text`.

It does not parse the UEFI memory map, select usable physical regions, change page mappings, or infer ownership from a pointer. The caller supplies a region whose ownership and mapping have already been proved elsewhere. The region must not be handed to another subsystem while this heap is active.

It is not a garbage collector and must not be conflated with the WSM Lisp handle/GC heap in `wsm-os-lisp`.

## Complexity and concurrency

Allocation search is first-fit and linear in the number of free blocks. Defensive validation traverses physical blocks and the free list, then proves exact free-list membership by a bounded nested scan; validation is therefore quadratic in the number of free blocks in the worst case. This is an auditable bring-up allocator, not yet a performance-tuned general-purpose allocator.

The API is single-owner and not thread-safe. A future SMP integration must add an explicit synchronization boundary before sharing the heap across CPUs or interrupt contexts.

## Tests and build

`kernel/tests/wsm_heap_selftest.lpr` checks:

- alignment and rounded payload size;
- splitting, independent allocations, and non-overlap;
- zero-size and exhausted requests;
- exact-pointer free, interior/foreign pointer rejection, and double-free rejection;
- left/right/two-sided coalescing and block reuse;
- corruption detection, invalid/omitted/cyclic free-list links, and refusal to free a block with damaged metadata;
- guard bytes outside the supplied region;
- a deterministic 1,200-step allocation/free trace across 32 slots, checking payload bytes, alignment, reuse and full coalescing.

The FPC workflow runs the hosted self-test and separately compiles the unit with the pinned `x86_64-embedded` compiler, then rejects undefined external symbols.

Manual hosted run:

```sh
mkdir -p /tmp/wsm-k1-units /tmp/wsm-k1-bin
fpc -Mobjfpc -Sh -Fu kernel/src -FU/tmp/wsm-k1-units \
  -FE/tmp/wsm-k1-bin kernel/tests/wsm_heap_selftest.lpr
/tmp/wsm-k1-bin/wsm_heap_selftest
```

**Not verified until CI passes:** compiler acceptance, embedded object output and the complete hosted test transcript.
