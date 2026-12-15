# K0 — freestanding FPC kernel skeleton

**Статус:** build-only skeleton. Це не готова завантажувана система й не доказ QEMU boot.

## Що вже є

- Мінімальний _start: зберігає контракт UEFI handoff, приймає &BootInfo у RDI, вирівнює стек і викликає FPC unit entry.
- wsm.bootinfo: fail-closed декодер Optional<u64> physical-memory offset.
- wsm.gop_surface: перевірена borrowed GOP surface з обмеженнями формату, stride, довжини та переповнень.
- wsm.kernel: перевіряє BootInfo framebuffer descriptor і пише вузький маркер у GOP, якщо descriptor коректний.
- linker.ld: ELF64 link layout з окремою секцією .bootloader-config.
- build.sh: checksum/source/build/version-pinned FPC embedded compile, freestanding link і перевірки символів.

## Походження

Перенесені механізми:

- wsm.bootinfo.pas — juv4uk/wsm-os-lisp@f5b78005d448d91bb3f1e3688e49cd47bc49ea88:src/wsm.bootinfo.pas; додано лише provenance header.
- wsm.gop_surface.pas — juv4uk/wsm-os-lisp@f5b78005d448d91bb3f1e3688e49cd47bc49ea88:src/wsm.gop_surface.pas; додано лише provenance header.
- ABI й layout — docs/TARGET-BOOT-HANDOFF-ABI.md, docs/GOP-CONSOLE.md, той самий source commit.
- Лінкерна структура походить від src/linker.ld того самого source commit; entry — новий мінімальний код, не копія Lisp runtime.

## Збірка

На x86_64 Linux із curl, sha256sum, GNU binutils та tar:

```sh
bash kernel/build.sh
```

Скрипт відмовляється продовжувати, якщо архів, source commit, build commit або версія FPC не збігаються з pin, записаним у wsm-os-lisp/scripts/probe-fpc-embedded.sh на вказаному commit. Змінюваний upstream URL не вважається pin.

## Межі цього кроку

- Цей крок доводить лише compile/link ELF на pinned embedded UNIT toolchain після проходження CI.
- Тут немає UEFI image packaging, OVMF run, QEMU screenshot або golden-frame comparison.
- Червона смуга — bring-up marker поверх borrowed GOP; це не сцена Вишні.
- Повноцінна інтеграція vy_frame/vy_text залежить від K3 OS abstraction (#1326), а не додається як неперевірена SysUtils/Classes залежність.
- Assembly залишається власником entry/stack; FPC ядровий код — unit, не program.
