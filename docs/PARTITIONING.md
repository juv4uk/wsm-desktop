# Розбиття диска

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

- **Статус:** FPC layout/preview; жодних ф╕зичних запис╕в.
- **Код:** [`tools/pascal/wsm_partition.pas`](../tools/pascal/wsm_partition.pas).
- **Перев╕рка:** `make -C tools/pascal wsm-partition-selftest` та
  [`tests/test_fpc_partition.py`](../tests/test_fpc_partition.py).

## Головне правило

Нативний планувальник опису╓ операц╕╖ як дан╕. В╕н не запуска╓ `sgdisk`, `mkfs`,
`partprobe), mount або bootloader writer. `wsm-install` ╕ UI не можуть
перетворювати preview на дозв╕л зм╕нити ф╕зичний диск. APPLY вимкнений.

## Розкладки

**UEFI:** 512 MiB ESP (FAT32) + root.
**BIOS:** 1 MiB `bios_grub` + root.

Swap-розд╕лу нема╓: системний проф╕ль використову╓ zram. Будь-який ╕нший layout
потребу╓ окремо╖ перев╕рки firmware mode, фактично╖ topology та м╕сткост╕ диска.

## Меж╕ preview

Планування не ╓ виконанням. До будь-якого майбутнього writer потр╕бн╕:
- ╕дентичн╕сть target, розм╕р ╕ повторне читання topology перед destructive кроком;
- одноразове п╕дтвердження, пов'язане з exact target та digest плану;
- перев╕рка фактичного partition table п╕сля кожно╖ destructive boundary;
- перев╕рка ESP, boot entry, root identity та kernel artifact п╕сля запису;
- interruption/recovery протокол, окрем╕ acceptance-тести та disposable QEMU images.

Не п╕дтримувати resize чужих filesystem, очищення shared ESP або зм╕ну чужих UEFI
boot entries без окремого р╕шення й тест╕в. CSM/multi-disk, LUKS та dual boot не
можна трактувати як усп╕шн╕ сценар╕╖ лише тому, що план згенерувався.

## В╕дмови та нев╕доме

В╕дсутн╕сть доказ╕в ╕дентичност╕ target, firmware mode, розм╕ру або узгодженост╕
layout повинна завершуватися явною в╕дмовою. Нев╕дом╕ дан╕ не можна зам╕нювати
╕менем `/dev/sdX`, vendor/model string або припущенням про SSD. У preview
обов'язково показувати диск ╕ насл╕дки, а не лише загальний текст ~продовжити~.

Поточний native selftest перев╕ря╓ джерельний контракт планувальника, а не
реальне розбиття диска. Статичний PASS не доводить hardware acceptance або
готовн╕сть до APPLY.
