# Розбиття диска

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

- **Статус:** FPC layout/preview; жодних фізичних записів.
- **Код:** [`tools/pascal/wsm_partition.pas`](../tools/pascal/wsm_partition.pas).
- **Перевірка:** `make -C tools/pascal wsm-partition-selftest` та
  [`tests/test_fpc_partition.py`](../tests/test_fpc_partition.py).

## Головне правило

Нативний планувальник описує операції як дані. Він не запускає `sgdisk`, `mkfs`,
`partprobe), mount або bootloader writer. `wsm-install` і UI не можуть
перетворювати preview на дозвіл змінити фізичний диск. APPLY вимкнений.

## Розкладки

**UEFI:** 512 MiB ESP (FAT32) + root.
**BIOS:** 1 MiB `bios_grub` + root.

Swap-розділу немає: системний профіль використовує zram. Будь-який інший layout
потребує окремої перевірки firmware mode, фактичної topology та місткості диска.

## Межі preview

Планування не є виконанням. До будь-якого майбутнього writer потрібні:
- ідентичність target, розмір і повторне читання topology перед destructive кроком;
- одноразове підтвердження, пов'язане з exact target та digest плану;
- перевірка фактичного partition table після кожної destructive boundary;
- перевірка ESP, boot entry, root identity та kernel artifact після запису;
- interruption/recovery протокол, окремі acceptance-тести та disposable QEMU images.

Не підтримувати resize чужих filesystem, очищення shared ESP або зміну чужих UEFI
boot entries без окремого рішення й тестів. CSM/multi-disk, LUKS та dual boot не
можна трактувати як успішні сценарії лише тому, що план згенерувався.

## Відмови та невідоме

Відсутність доказів ідентичності target, firmware mode, розміру або узгодженості
layout повинна завершуватися явною відмовою. Невідомі дані не можна замінювати
іменем `/dev/sdX`, vendor/model string або припущенням про SSD. У preview
обов'язково показувати диск і наслідки, а не лише загальний текст «продовжити».

Поточний native selftest перевіряє джерельний контракт планувальника, а не
реальне розбиття диска. Статичний PASS не доводить hardware acceptance або
готовність до APPLY.
