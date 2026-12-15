# FPC kernel

K0: checksum-pinned FPC 3.3.1 x86_64-embedded compile and freestanding ELF link. Build-only: QEMU boot and GOP screenshot are not yet verified.

See source provenance headers in `src/*.pas` and `src/*.s`. BootInfo ABI is from `juv4uk/wsm-os-lisp@f5b78005d448d91bb3f1e3688e49cd47bc49ea88`.

Run `make -C kernel`.

Pinned compiler: `3.3.1-22376-g84cd293940`, source `84cd293940dea626e257f3dd0a903d9243fbae2c`, archive SHA-256 `06fade988002dc867589a481e6cd716fda44594f069db8e3298b5dd3c7c75b7b`.
