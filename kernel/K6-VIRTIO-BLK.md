# K6: VirtIO-диск у QEMU

Задача: [#1329](https://github.com/juv4uk/wsm-desktop/issues/1329), перший вертикальний зр╕з. Ядро саме знаходить VirtIO-блочний пристр╕й на PCI, п╕дн╕ма╓ його за VirtIO 1.0 ╕ чита╓ сектор 0 через чергу. Це доведено лише в QEMU; на ф╕зичному зал╕з╕ н╕чого з цього не запускалось. Рамка: [ADR 0032](../docs/decisions/0032-fpc-kernel.md), [ADR 0033](../docs/decisions/0033-hardware-oriented-system.md); решта ядра в [README](README.md).

## Що це ╕ з чого склада╓ться

Усе Free Pascal, юн╕ти (не `program`), прив╕лейован╕ м╕сця на вбудованому асемблер╕ FPC, нових `.s` нема.

| Шар | Файл | Що робить |
| --- | --- | --- |
| Блоковий формат | `wsm_block.pas` | кадр WSMB: 512 байт╕в, сума FNV-1a (вже було) |
| Черга VirtIO | `wsm_virtio_blk.pas` | split-черга 8 дескриптор╕в, лише сектор 0 (вже було) |
| Знаходження | `wsm_virtio_pci.pas` | PCI-можливост╕ common/notify, BAR (вже було) |
| PCI-доступ | `wsm_pci_mech1.pas`, `wsm_pci_x86_64.pas` | CF8/CFC п╕д замком (вже було) |
| DMA-доказ | `wsm_dma.pas`, `wsm_dma_x86_64.pas` | стор╕нка арени доведена обходом CR3 (вже було) |
| **Платформа VirtIO** | `wsm_virtio_blk_pci.pas` | вмика╓ memory space ╕ bus mastering ╕з перев╕ркою; скидання, ознаки, FEATURES_OK, черга, DRIVER_OK; прийма╓ лише `VERSION_1` ╕ `FLUSH` |
| **В╕кно MMIO** | `wsm_mmio_map.pas` | власне в╕дображення BAR у в╕льний слот PML4, без NX, PWT+PCD; в╕дмовля╓ для ОЗП |
| **Доступ до MMIO** | `wsm_virtio_x86_64.pas` | окрема асемблерна п╕дпрограма на кожен доступ, `mfence` |
| **Карта пам'ят╕** | `src/wsm.memmap.pas` | `WsmMemMapRange`: чи д╕апазон перетина╓ ОЗП ╕ чи в╕н покритий картою |
| **Текст для в╕кна** | `wsm_block_info.pas` | запис про результат проби й рядок ~Диск ...~ для стор╕нки ~Система~ |
| **Склейка ядра** | `src/wsm.kernel_virtio.pas` | виклика╓ться з `KMain` п╕сля обробник╕в винятк╕в; н╕коли не зупиня╓ ядро |

Нав╕що власне в╕кно MMIO: у QEMU OVMF ставить BAR на `0xC000000000` (768 Г╕Б), далеко за межею, до яко╖ завантажувач в╕добража╓ ф╕зичну пам'ять. Без цього ядро впало б на першому зверненн╕ до рег╕стр╕в.

## Як перев╕рити

Самотести (хост, будь-який FPC 3.2.2 ╕ нов╕ше; CI ганя╓ ╖х у `kernel-k5-block.yml` ╕ `fpc-build.yml`):

```sh
fpc -Mobjfpc -Sh -O2 -Fukernel kernel/wsm_virtio_blk_pci_selftest.lpr && kernel/wsm_virtio_blk_pci_selftest
fpc -Mobjfpc -Sh -O2 -Fukernel kernel/wsm_mmio_map_selftest.lpr && kernel/wsm_mmio_map_selftest
fpc -Mobjfpc -Sh -O2 -Fukernel -Fukernel/src kernel/tests/wsm_memmap_selftest.lpr && kernel/tests/wsm_memmap_selftest
```

Модель пристрою в самотест╕ в╕дтворю╓ правила VirtIO (скидання, зняття FEATURES_OK, `queue_enable`, NEEDS_RESET) ╕ доводить повний шлях до читання, запису й flush. Вона не доводить повед╕нки справжнього пристрою.

QEMU-приймальня на справжньому образ╕ ядра (потр╕бн╕ образ, `ovmf`, `qemu-system-x86_64` ╕ з╕брана утил╕та диска):

```sh
fpc -Mobjfpc -Sh -O2 -Fukernel -obuild/wsm_k6_disk kernel/wsm_k6_disk.lpr
bash kernel/qemu-virtio-blk.sh kernel/out/wsm-k0-uefi.img build/k6-evidence build/wsm_k6_disk
```

Скрипт робить чотири запуски на тимчасових дисках (образ ядра в╕дкрито як snapshot, ф╕зичн╕ диски не використовуються):

| Сценар╕й | Диск | Оч╕ку╓ться |
| --- | --- | --- |
| `scratch` | 1 М╕Б, сектор 0 це кадр WSMB `WSM-K6 SCRATCH INITIAL` | init, читання, кадр, запис, читання назад; пот╕м хост сам розбира╓ файл диска й бачить `...WRITTEN` |
| `foreign` | 1 М╕Б без кадру WSMB | init ╕ читання проходять, `FRAME=NONE`, запису нема, файл диска побайтово той самий |
| `readonly` | scratch-диск з `readonly=on` | `INIT=FAIL blk=11` (пристр╕й лише для читання в╕дхилено), ядро живе дал╕, диск не зм╕нено |
| `absent` | без VirtIO | `status=absent`, ст╕л п╕днявся, у таблицях стор╕нок н╕чого не зм╕нено |

Запис дозволений т╕льки там, де сектор 0 уже кадр WSMB, чий вм╕ст почина╓ться з `WSM-K6 SCRATCH`. Чужий диск ядро не перезапису╓.

Windows: `kernel\run-qemu.ps1` бере QEMU ╕з `C:\Program Files\qemu`, але VirtIO-диска в машин╕ власника типово нема╓; для проби додайте вручну `-drive if=none,id=k6,format=raw,file=<scratch.disk> -device virtio-blk-pci,drive=k6,disable-legacy=on` до команди (диск створю╓ `wsm_k6_disk make`).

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

В╕дмови: `status=absent`, `status=skip reason=...`, `status=fail stage=discover|dma|pci-enable err=N`, `INIT=FAIL blk=N transport=N`, `READ=FAIL`, `FRAME=NONE err=N`. Коди `blk` це `TVirtioBlkError`, `transport` це `TVirtioBlkPciError`, `err` для `discover` це `TVirtioPciError`.

## Меж╕ й `NOT_VERIFIED`

- **Лише сектор 0.** Черга й блоковий шар поки адресують один сектор; ╓мн╕сть пристрою не чита╓ться.
- **Лише modern-пристр╕й (`1af4:1042`).** Transitional `1af4:1001` не знаходиться; QEMU треба запускати з `disable-legacy=on`.
- **Опитування, без переривань.** `INTx` вимкнено, MSI/MSI-X не використовуються.
- **Одне ядро CPU.** Критична секц╕я PCI не готувалась до SMP-запуску.
- **Конфл╕кт тип╕в пам'ят╕.** Якщо BAR потрапля╓ в пряме в╕дображення завантажувача, воно лиша╓ться, а ядро зверта╓ться лише через власне UC-в╕кно. Чи це безпечно на конкретн╕й плат╕, нев╕домо: `NOT_VERIFIED`.
- **В╕кно ~Вишн╕~ для диска лише ╕нформац╕йне.** Стор╕нка ~Система~ (Налаштування, пункт ~Система~) показу╓ рядок про диск (╕ ще один про SATA, див. [K6-AHCI](K6-AHCI.md)): що пристрою нема╓, що в╕н дав зб╕й, або що сектор 0 чита╓ться (╕ чи доведено запис). Керувати диском ╕з в╕кна ще не можна, файлового менеджера над ним нема. Рядок бере шар ОС через `OsSetStorageHook`, а ядро п╕дставля╓ `wsm_block_info`; приймальня QEMU друку╓ той самий рядок маркером `WSM-K6 WINDOW line=`. Те, що в╕кно справд╕ малю╓ цей рядок, доводить самотест `vyshnia_m0` на хост╕, а не QEMU.
- **╤нш╕ пристро╖ з #1329 не зроблено:** VirtIO input, GPU, network; xHCI (SATA: [K6-AHCI](K6-AHCI.md), NVMe: [K6-NVME](K6-NVME.md)); GOP на H170 лише успадковано з K0.
- **Ф╕зичне зал╕зо: `NOT_TESTED`.** QEMU доводить емулятор, а не контролер.

## Що ма╓ зробити власник на H170

Ядро на H170 не знайде VirtIO (на плат╕ його нема), тож це лише перев╕рка, що нова проба н╕чого не лама╓. Вона н╕чого не пише на диски й не ч╕па╓ таблиц╕ стор╕нок, поки не знайдено пристр╕й.

1. Завантажити образ `wsm-k0-uefi.img` з USB-флешки, як ╕ ран╕ше. Диски в BIOS не ч╕пати.
2. Ст╕л ~Вишн╕~ ма╓ з'явитися, як у K0.
3. Якщо п╕д рукою ╓ посл╕довний порт (COM1, 38400 8N1), у журнал╕ ма╓ бути р╕вно один рядок `WSM-K6 VIRTIO-BLK status=absent`, а за ним `WSM-K1 INPUT=READY`. Будь-який ╕нший рядок `WSM-K6`, `WSM-EXCEPTION` чи зупинка до столу це знах╕дка для зв╕ту.
4. Без посл╕довного порту доказом служить лише те, що ст╕л п╕днявся й реагу╓ на мишу.

Результат ф╕зичного запуску ф╕ксу╓ власник.

## Походження

Посл╕довн╕сть ╕н╕ц╕ал╕зац╕╖ зв╕рена з `wsm-os-lisp`, `src/runtime.s` (M2 #82: `wsm_virtio_blk_prepare_queue0`, `.Lraw_pci_enable_mem_busmaster`); локальна коп╕я на HEAD `315d53d`, закр╕плений у README ядра ком╕т `f5b78005d448d91bb3f1e3688e49cd47bc49ea88` у н╕й не знайдено. Код новий на FPC, не перенесений. Специф╕кац╕я: OASIS VIRTIO 1.0, розд. 2.1, 3.1.1, 4.1.4.
