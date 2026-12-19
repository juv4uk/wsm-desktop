# K6: VirtIO-диск у QEMU

Задача: [#1329](https://github.com/juv4uk/wsm-desktop/issues/1329), перший вертикальний зріз. Ядро саме знаходить VirtIO-блочний пристрій на PCI, піднімає його за VirtIO 1.0 і читає сектор 0 через чергу. Це доведено лише в QEMU; на фізичному залізі нічого з цього не запускалось. Рамка: [ADR 0032](../docs/decisions/0032-fpc-kernel.md), [ADR 0033](../docs/decisions/0033-hardware-oriented-system.md); решта ядра в [README](README.md).

## Що це і з чого складається

Усе Free Pascal, юніти (не `program`), привілейовані місця на вбудованому асемблері FPC, нових `.s` нема.

| Шар | Файл | Що робить |
| --- | --- | --- |
| Блоковий формат | `wsm_block.pas` | кадр WSMB: 512 байтів, сума FNV-1a (вже було) |
| Черга VirtIO | `wsm_virtio_blk.pas` | split-черга 8 дескрипторів, лише сектор 0 (вже було) |
| Знаходження | `wsm_virtio_pci.pas` | PCI-можливості common/notify, BAR (вже було) |
| PCI-доступ | `wsm_pci_mech1.pas`, `wsm_pci_x86_64.pas` | CF8/CFC під замком (вже було) |
| DMA-доказ | `wsm_dma.pas`, `wsm_dma_x86_64.pas` | сторінка арени доведена обходом CR3 (вже було) |
| **Платформа VirtIO** | `wsm_virtio_blk_pci.pas` | вмикає memory space і bus mastering із перевіркою; скидання, ознаки, FEATURES_OK, черга, DRIVER_OK; приймає лише `VERSION_1` і `FLUSH` |
| **Вікно MMIO** | `wsm_mmio_map.pas` | власне відображення BAR у вільний слот PML4, без NX, PWT+PCD; відмовляє для ОЗП |
| **Доступ до MMIO** | `wsm_virtio_x86_64.pas` | окрема асемблерна підпрограма на кожен доступ, `mfence` |
| **Карта пам'яті** | `src/wsm.memmap.pas` | `WsmMemMapRange`: чи діапазон перетинає ОЗП і чи він покритий картою |
| **Текст для вікна** | `wsm_block_info.pas` | запис про результат проби й рядок "Диск ..." для сторінки "Система" |
| **Склейка ядра** | `src/wsm.kernel_virtio.pas` | викликається з `KMain` після обробників винятків; ніколи не зупиняє ядро |

Навіщо власне вікно MMIO: у QEMU OVMF ставить BAR на `0xC000000000` (768 ГіБ), далеко за межею, до якої завантажувач відображає фізичну пам'ять. Без цього ядро впало б на першому зверненні до регістрів.

## Як перевірити

Самотести (хост, будь-який FPC 3.2.2 і новіше; CI ганяє їх у `kernel-k5-block.yml` і `fpc-build.yml`):

```sh
fpc -Mobjfpc -Sh -O2 -Fukernel kernel/wsm_virtio_blk_pci_selftest.lpr && kernel/wsm_virtio_blk_pci_selftest
fpc -Mobjfpc -Sh -O2 -Fukernel kernel/wsm_mmio_map_selftest.lpr && kernel/wsm_mmio_map_selftest
fpc -Mobjfpc -Sh -O2 -Fukernel -Fukernel/src kernel/tests/wsm_memmap_selftest.lpr && kernel/tests/wsm_memmap_selftest
```

Модель пристрою в самотесті відтворює правила VirtIO (скидання, зняття FEATURES_OK, `queue_enable`, NEEDS_RESET) і доводить повний шлях до читання, запису й flush. Вона не доводить поведінки справжнього пристрою.

QEMU-приймальня на справжньому образі ядра (потрібні образ, `ovmf`, `qemu-system-x86_64` і зібрана утиліта диска):

```sh
fpc -Mobjfpc -Sh -O2 -Fukernel -obuild/wsm_k6_disk kernel/wsm_k6_disk.lpr
bash kernel/qemu-virtio-blk.sh kernel/out/wsm-k0-uefi.img build/k6-evidence build/wsm_k6_disk
```

Скрипт робить чотири запуски на тимчасових дисках (образ ядра відкрито як snapshot, фізичні диски не використовуються):

| Сценарій | Диск | Очікується |
| --- | --- | --- |
| `scratch` | 1 МіБ, сектор 0 це кадр WSMB `WSM-K6 SCRATCH INITIAL` | init, читання, кадр, запис, читання назад; потім хост сам розбирає файл диска й бачить `...WRITTEN` |
| `foreign` | 1 МіБ без кадру WSMB | init і читання проходять, `FRAME=NONE`, запису нема, файл диска побайтово той самий |
| `readonly` | scratch-диск з `readonly=on` | `INIT=FAIL blk=11` (пристрій лише для читання відхилено), ядро живе далі, диск не змінено |
| `absent` | без VirtIO | `status=absent`, стіл піднявся, у таблицях сторінок нічого не змінено |

Запис дозволений тільки там, де сектор 0 уже кадр WSMB, чий вміст починається з `WSM-K6 SCRATCH`. Чужий диск ядро не перезаписує.

Windows: `kernel\run-qemu.ps1` бере QEMU із `C:\Program Files\qemu`, але VirtIO-диска в машині власника типово немає; для проби додайте вручну `-drive if=none,id=k6,format=raw,file=<scratch.disk> -device virtio-blk-pci,drive=k6,disable-legacy=on` до команди (диск створює `wsm_k6_disk make`).

## Маркери COM1

```
WSM-K6 VIRTIO-BLK found pci=00:03.0
WSM-K6 VIRTIO-BLK mmio pml4=510 common=0x000000c000000000 notify=0x000000c000003000 mult=4
WSM-K6 VIRTIO-BLK INIT=PASS features=0x0000000100000200
WSM-K6 VIRTIO-BLK READ=PASS
WSM-K6 VIRTIO-BLK FRAME=PASS len=22 text=WSM-K6 SCRATCH INITIAL
WSM-K6 VIRTIO-BLK WRITE=PASS READBACK=PASS
WSM-K6 WINDOW line=Диск 00:03.0: читання, запис
```

Відмови: `status=absent`, `status=skip reason=...`, `status=fail stage=discover|dma|pci-enable err=N`, `INIT=FAIL blk=N transport=N`, `READ=FAIL`, `FRAME=NONE err=N`. Коди `blk` це `TVirtioBlkError`, `transport` це `TVirtioBlkPciError`, `err` для `discover` це `TVirtioPciError`.

## Межі й `NOT_VERIFIED`

- **Лише сектор 0.** Черга й блоковий шар поки адресують один сектор; ємність пристрою не читається.
- **Лише modern-пристрій (`1af4:1042`).** Transitional `1af4:1001` не знаходиться; QEMU треба запускати з `disable-legacy=on`.
- **Опитування, без переривань.** `INTx` вимкнено, MSI/MSI-X не використовуються.
- **Одне ядро CPU.** Критична секція PCI не готувалась до SMP-запуску.
- **Конфлікт типів пам'яті.** Якщо BAR потрапляє в пряме відображення завантажувача, воно лишається, а ядро звертається лише через власне UC-вікно. Чи це безпечно на конкретній платі, невідомо: `NOT_VERIFIED`.
- **Вікно "Вишні" для диска лише інформаційне.** Сторінка "Система" (Налаштування, пункт "Система") показує рядок про диск (і ще один про SATA, див. [K6-AHCI](K6-AHCI.md)): що пристрою немає, що він дав збій, або що сектор 0 читається (і чи доведено запис). Керувати диском із вікна ще не можна, файлового менеджера над ним нема. Рядок бере шар ОС через `OsSetStorageHook`, а ядро підставляє `wsm_block_info`; приймальня QEMU друкує той самий рядок маркером `WSM-K6 WINDOW line=`. Те, що вікно справді малює цей рядок, доводить самотест `vyshnia_m0` на хості, а не QEMU.
- **Інші пристрої з #1329 не зроблено:** VirtIO input, GPU, network; xHCI (SATA: [K6-AHCI](K6-AHCI.md), NVMe: [K6-NVME](K6-NVME.md)); GOP на H170 лише успадковано з K0.
- **Фізичне залізо: `NOT_TESTED`.** QEMU доводить емулятор, а не контролер.

## Що має зробити власник на H170

Ядро на H170 не знайде VirtIO (на платі його нема), тож це лише перевірка, що нова проба нічого не ламає. Вона нічого не пише на диски й не чіпає таблиці сторінок, поки не знайдено пристрій.

1. Завантажити образ `wsm-k0-uefi.img` з USB-флешки, як і раніше. Диски в BIOS не чіпати.
2. Стіл "Вишні" має з'явитися, як у K0.
3. Якщо під рукою є послідовний порт (COM1, 38400 8N1), у журналі має бути рівно один рядок `WSM-K6 VIRTIO-BLK status=absent`, а за ним `WSM-K1 INPUT=READY`. Будь-який інший рядок `WSM-K6`, `WSM-EXCEPTION` чи зупинка до столу це знахідка для звіту.
4. Без послідовного порту доказом служить лише те, що стіл піднявся й реагує на мишу.

Результат фізичного запуску фіксує власник.

## Походження

Послідовність ініціалізації звірена з `wsm-os-lisp`, `src/runtime.s` (M2 #82: `wsm_virtio_blk_prepare_queue0`, `.Lraw_pci_enable_mem_busmaster`); локальна копія на HEAD `315d53d`, закріплений у README ядра коміт `f5b78005d448d91bb3f1e3688e49cd47bc49ea88` у ній не знайдено. Код новий на FPC, не перенесений. Специфікація: OASIS VIRTIO 1.0, розд. 2.1, 3.1.1, 4.1.4.
