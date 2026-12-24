# Функціональний паритет Guix → власне ядро Вишні

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

- **Початковий зріз коду:** main на 208f5dda2865fad1b713f597e76e53b767403800
- **Нові функціональні докази:** QEMU run [50647134938](https://github.com/juv4uk/wsm-desktop/actions/runs/50647134938), source commit `5cb4294dc2331d395262820adee157d27eb8104c`, PR [#2824](https://github.com/juv4uk/wsm-desktop/pull/2824) злитий merge commit `d9d5f55b1e92aed2c4795de2ef04485bf513fa6e`.
- **Дата початкового зрізу:** 2026-12-20
- **Актуалізований main:** `c99d6604a197e815010b24e700df1facb768b88a` (2026-12-22)
- **Декодер USB HID:** PR [#3083](https://github.com/juv4uk/wsm-desktop/pull/3083), merge `341a4c92c873e73288a6778e3faeaa8e33b867e1`; самотест `WSM_USB_HID_SELFTEST checks=95 failures=0` на закріпленому FPC 3.3.1. Розбір звітів Boot Protocol доведено без xHCI, DMA і пристрою, тож це COMPILED, а не функціональний USB.
- **Оновлення блочного I/O:** PR [#2999](https://github.com/juv4uk/wsm-desktop/pull/2999), merge `445efb4cb72f60ee5050e772b6081f1e3ef19e58`; capacity-aware VirtIO LBA та перевірка читання LBA 1 у QEMU.
- **Координація:** [#2828](https://github.com/juv4uk/wsm-desktop/issues/2828), [#2829](https://github.com/juv4uk/wsm-desktop/issues/2829)
- **Статус:** початковий перевірений реєстр; це не заява про повний паритет і не сертифікація H170.

## Навіщо потрібен цей реєстр

У попередній лінії WSM працювала на GNU Guix System поверх Linux. Значну частину системної поведінки надавала готова ОС: драйвери Linux, підсистеми пристроїв, framebuffer/evdev, TCP/IP, файлові системи, POSIX-середовище, механізми керування живленням і системні служби. Guix збирав систему й пакети, Shepherd керував службами, а WSM інтегрувалася з цими інтерфейсами.

Тепер Вишня завантажується як частина власної системи на FPC. Спільні модулі vy_* можуть бути використані і в host build, і в ядрі, але це **не переносить автоматично** Linux-драйвер, POSIX API, Shepherd, мережевий стек, файлову систему або фізичний display modesetting. Усе, що раніше надавав Linux/Guix, тепер потребує окремого нативного FPC-модуля, системного контракту й функціонального тесту.

**Мета не повернути Guix/Linux/KDE/Shepherd у цільову систему.** Мета — відновити потрібну поведінку власними механізмами й чесно показати, що ще не реалізовано.

## Як читати стани

| Стан | Значення |
|---|---|
| DESIGNED | контракт описаний в ADR або задачі |
| COMPILED | модуль зібраний для цільового FPC target |
| QEMU-BOOTED | відповідний kernel/image завантажився в QEMU |
| QEMU-FUNCTIONAL | конкретну функцію виконано, а не лише виявлено пристрій |
| H170-OBSERVED | власник підтвердив наявність пристрою/стану на фізичній H170 |
| H170-FUNCTIONAL | власник підтвердив повний функціональний сценарій на фізичній H170 |
| NOT_IMPLEMENTED, NOT_TESTED, UNKNOWN, FAILED_WITH_EVIDENCE | чесна відсутність реалізації/перевірки або зафіксований збій |

Ця таблиця не декларація, а контракт: `tests/test-parity-matrix.sh` (воркфлоу «Parity matrix guard») падає, якщо рядок уживає стан поза таблицею, заявляє `QEMU-FUNCTIONAL` або `H170-FUNCTIONAL` без доказу в тому ж рядку, або називає модуль, якого немає в дереві.

QEMU, host build, WSL і фізична H170 — різні середовища. Один результат не підміняє інший. Перший фізичний boot Вишні на Gigabyte H170 Gaming 3 власник підтвердив 20.12.2026: це доказ завантаження на цій машині, але не повного hardware acceptance. Будь-які подальші фізичні перевірки виконує тільки власник; автоматизовані тести пишуть лише у файли-образи та QEMU snapshot.

## Початкова матриця

| Можливість | Що є в поточному коді | Що доведено / чого бракує | Початковий стан |
|---|---|---|---|
| UEFI handoff і GOP framebuffer | wsm.bootinfo, wsm.gop_surface, wsm.desktop, wsm.entry | Є QEMU boot/framebuffer evidence та підтверджений власником перший фізичний boot на H170. Це доводить, що Вишня показує базову поверхню на цій машині, але не повний режимний API чи роботу всіх периферійних пристроїв. | QEMU-BOOTED + H170-OBSERVED |
| Фізичний режим дисплея | Ядро приймає вже вибрані буфер, ширину, висоту, stride та pixel format через BootInfo. У kernel path немає GOP mode enumeration/SetMode. | Після ExitBootServices активний kernel path не має UEFI GOP protocol для вибору режиму. Режим має бути обраний на UEFI/bootloader етапі; це окремо від логічного полотна Вишні. | NOT_IMPLEMENTED у kernel; фізична зміна роздільної здатності не працює |
| Логічне полотно та масштаб | wsm.desktop.pas, WsmDesktopEvent, wsm.kernel_input.pas. | **Історичний baseline `208f5dda`:** Wm.ScreenApply ще не оброблявся в ядрі. Це виправлено PR #2824: поточний WsmDesktopEvent застосовує параметри, перебудовує робочий стіл і запускає підтвердження з автоматичним відкатом. QEMU rollback/confirm та golden-frame acceptance пройшли; фізичний GOP mode окремий. | BASELINE NOT_IMPLEMENTED → CURRENT QEMU-FUNCTIONAL; H170 NOT_TESTED |
| PS/2 keyboard/mouse | wsm.kernel_irq, wsm.input, wsm.kernel_input | QEMU має попередні функціональні маркери IRQ клавіатури/миші й реальні події key/move/button у віконній системі. Фізичну клавіатуру/мишу на H170 слід перевірити окремо. | QEMU-FUNCTIONAL на попередньому acceptance; H170 input NOT_TESTED |
| Абсолютний VMMouse | wsm.vmmouse, wsm.kernel_input, WsmInputFeedAbsolute. | **Історичний baseline:** опитування було пов'язане з Budget PS/2. У поточному main WsmKernelInputPoll незалежно спорожнює чергу WsmVmMouseRead після циклу сирих PS/2 подій; кодову умову виправлено в PR #2824. Окремий end-to-end доказ абсолютного руху лишається потрібним. | BASELINE FAILED_WITH_EVIDENCE → CURRENT CODE FIXED; END-TO-END NOT_TESTED |
| USB/xHCI/HID | wsm.kernel_xhci, wsm.kernel_xhci_hid, wsm_xhci_hid, wsm.usb_hid, wsm.usb_hid_input | Під гіпервізором ядро запускає xHCI, скидає кореневі порти, налаштовує boot-клавіатуру й мишу та опитує їхні interrupt IN ендпоінти; звіти йдуть у чергу K1; швидкість вказівника з налаштувань діє й на USB-мишу (`wsm_usb_hid_input_selftest`). `kernel/qemu-usb.sh` (маркери `WSM-K6 XHCI ACTIVE=PASS`, `WSM-K6 USB REPORT`, підсумок `USB_QEMU=PASS`) перевіряє в OVMF/QEMU клавіші, рух і кнопку миші, 200 натискань через обертання кілець, пропуск не-HID пристрою. Звичайний образ на фізичній машині контролер лише оглядає. Пробна збірка (`WSM_USB_PHYSICAL=1`) керує ним лише після клавіші U в завантажувачі; на залізі це ще не перевірено, а передавання від BIOS доведено лише імітацією (`wsm_xhci_hid_selftest`), бо в QEMU його нема. Нема: зовнішніх хабів, гарячого підключення, складених пристроїв, відновлення після stall, автоповтору клавіш. | QEMU-FUNCTIONAL; H170 NOT_TESTED |
| CPU, пам'ять, ACPI, PCI | wsm.hwreport, wsm.cpu, wsm.memmap, wsm.acpi, wsm.pci | Ядро виводить CPU/memory/ACPI/PCI facts у serial; попередні QEMU boot logs показали ці розділи. Фізичний boot підтверджено, але окремі контролери й можливості не вважаються функціональними лише за PCI inventory. | QEMU inventory + H170 boot observed |
| RTC і таймер | wsm.rtc, wsm.kernel_irq, wsm.entry | CMOS RTC читається на старті; PIT IRQ0 працює близько 1000 Гц; QEMU timer self-test має PASS. Повноцінна синхронізація часу з мережею не реалізована. | QEMU-FUNCTIONAL for boot clock/timer |
| Мережа | У UI є host adapter vy_network_host; ADR 0019 описував попередній Linux network driver + Guix dhcpcd path. | У kernel/src немає native NIC/network stack path. Host read-only status не є мережевою функцією ядра; DHCP, DNS, маршрути й socket API нативного ядра не доведені. | NOT_IMPLEMENTED native |
| Системні служби | У host build є vy_services_host / Shepherd status adapter; ADR 0026 описує читання Shepherd. | Shepherd є частиною старої Guix/Linux лінії. У native kernel немає Shepherd і поки немає власного service manager/lifecycle для служб. | HOST_ONLY; native NOT_IMPLEMENTED |
| Shutdown/reboot | `wsm.power`, `wsm.power_x86_64`, `wsm.kernel_power`, `wsm.hwreport`, `wsm.entry`, `wsm.desktop`, хук `vy_os` | Ядро зв'язує прочитані дані FADT із портами й виконує дію. `kernel/qemu-power.sh` зберігає прямі клавіатурні перевірки Ctrl+Alt+Shift+Backspace / Ctrl+Alt+Shift+Del, а також додає окремі завантаження для фактичного проходу меню стартового стола: F10 відкриває «Файл», стрілки вибирають «Перезавантажити» або «Вимкнути», Enter відкриває підтвердження, Shift+Tab переводить фокус із типового «Скасувати» на «Так», Enter підтверджує. Для кожного сценарію приймальня вимагає `WSM-POWER action=... requested` і природний вихід QEMU; наявний `.github/workflows/fpc-build.yml` уже запускає цей сценарій. Після `OsSetPowerHooks` ядро застосовує можливість до зареєстрованого стола (`DeskApplyCapability`) і перевіряє `WSM-POWER desk shutdown=yes reboot=yes`. Цей маркер доводить доступність дій у моделі стола, а UI-сценарії окремо доводять шлях через стартове меню. Фізичну H170 не перевіряли. | QEMU-FUNCTIONAL для прямих шляхів ядра та можливості стола; menu-click TEST_ADDED_PENDING_CI; H170 NOT_TESTED |
| Storage controllers | wsm.kernel_virtio, wsm.kernel_ahci, wsm.kernel_nvme, kernel/wsm_virtio_blk, wsm.kernel_disks | Є окремі драйверні/probe модулі. Після PR #2999 VirtIO має capacity-aware 64-бітний LBA read/write та відмову для LBA поза місткістю; QEMU acceptance читає LBA 1, робить scratch write/flush/readback і перевіряє тимчасовий образ. AHCI/NVMe відділяють physical inventory від hypervisor active read path, запису для них не доведено. Звичайний ISO acceptance run з CD-ROM не довів наявність persistent writable disk; це треба тестувати окремим disposable QEMU image. | VirtIO QEMU-FUNCTIONAL (bounded LBA, scratch image); AHCI/NVMe QEMU READ-ONLY; H170 NOT_TESTED |
| Файлова система та /bazar | `wsm.kernel_komora` з'єднує read-only VirtIO sector reader з перевіреним Komora P1 reader; Bazar має хостові P1/P2 інструменти. | OVMF/QEMU: відкрите тестове Komora image, перевірено generation=3 і rings=3, ядро дійшло до INPUT=READY, образ лишився byte-identical. Це ще не VFS mount у `/bazar`, не читання пакета через UI/Bazar і не запис. Persistent generation switch, recovery та installer lifecycle не доведені. | QEMU-FUNCTIONAL: read-only volume open; end-to-end NOT_IMPLEMENTED; #1328/#2833 |
| Вікна й системний UI | wsm.desktop підключає спільні vy_wm, vy_core, vy_scene; wsm.entry має event loop. | Попередній QEMU acceptance перевірив фокус, переміщення/закриття вікон, shortcut, menu і whisker action. Це не повний тест усіх системних програм, діалогів і всіх дій. | Частковий QEMU-FUNCTIONAL; app parity NOT_TESTED |
| Програми й WASM/WASI | ui/src/vy_wasi.pas, vy_wasm.pas мають host runtime/підмножину WASI; #1327 веде kernel K4. | FPC wasip1 build і host tests не доводять instantiate/event-loop/Toolbox програми у власному kernel runtime. У kernel/src повний user-app WASM lifecycle не під'єднаний. | HOST_ONLY; kernel NOT_IMPLEMENTED |
| Інсталятор і оновлення | Host UI має read-only plan/preview; #1651–#1655 описують новий FPC/Bazar шлях. | APPLY і повний install→reboot→generation witness ще відсутні. Попередній Guix installer/rollback не є реалізацією native install lifecycle. | PREVIEW_ONLY; end-to-end NOT_IMPLEMENTED |
| Recovery | ADR 0038 описує serial recovery boundary. | У ADR прямо зафіксовано, що окремого recovery/safe-mode коду в kernel/src немає. | NOT_IMPLEMENTED |

## Оновлення доказів після початкового зрізу (2026-12-20)

Цей розділ доповнює початкову матрицю вище. Її рядки описують історичний baseline `208f5dda`; нові результати нижче мають вищу актуальність для відповідних підсистем.

### Екран, логічне полотно та введення

PR [#2824](https://github.com/juv4uk/wsm-desktop/pull/2824) злитий у `main` (merge commit `d9d5f55b1e92aed2c4795de2ef04485bf513fa6e`). Для source commit `5cb4294dc2331d395262820adee157d27eb8104c` повний FPC build і OVMF/QEMU ISO acceptance завершилися успішно в [workflow run 50647134938](https://github.com/juv4uk/wsm-desktop/actions/runs/50647134938).

QEMU-функціональні докази з реального UI-шляху:
- Стартове логічне полотно: `960x540 scale=1`.
- Через системне меню відкриваються «Налаштування → Екран»; вибирається `480x270 scale=2`.
- Перша зміна проходить повний десятисекундний цикл і автоматично повертається до `960x540 scale=1`: `K2_SCREEN_CANVAS_ROLLBACK=PASS`.
- Друга зміна підтверджується через кнопку «Лишити» і залишається активною після очікування: `K2_SCREEN_CANVAS_CONFIRM=PASS`.
- Golden frame лишився незмінним і збігся: `K0_GOLDEN_COMPARE=PASS`, логічний еталон `960x540`, GOP framebuffer `1280x800`; поза центрованим полотном кадр білий.
- QEMU також пройшов наявні PS/2 IRQ, події клавіатури/миші, фокус, перетягування/закриття вікон, меню та системну дію Whisker.

Це доказ **QEMU-FUNCTIONAL для логічного полотна й описаного input/UI-сценарію**, але не фізичного перемикання режиму монітора. H170 functional display/input acceptance не проводився.

### Фізичний режим GOP до handoff

У pinned upstream bootloader `rust-osdev/bootloader v0.11.17` UEFI-шлях може відфільтрувати доступні GOP modes за `minimum_framebuffer_width/height` і викликати `gop.set_mode` до ExitBootServices:
- [UEFI mode selection у v0.11.17](https://github.com/rust-osdev/bootloader/blob/v0.11.17/uefi/src/main.rs#L347-L375).
- [Передавання kernel config у bootloader](https://github.com/rust-osdev/bootloader/blob/v0.11.17/uefi/src/main.rs#L72-L94).

У pinned WSM bootloader config (зовнішній артефакт `juv4uk/wsm-os-lisp@f5b78005d448d91bb3f1e3688e49cd47bc49ea88:src/bootloader-config.bin`, 133 байти) обидва Option-поля мінімальної ширини й висоти мають значення `None`. Отже upstream-здатність вибирати режим існує **до handoff**, але WSM не задає мінімальні вимоги до нього. Після ExitBootServices активний kernel path не має UEFI GOP protocol для довільного `SetMode`. Статус: механізм bootloader відомий; конфігурація WSM для вибору потрібного фізичного режиму й перевірка всіх доступних GOP modes — **NOT_TESTED**; H170 mode change — **NOT_TESTED**.

### Блокові пристрої у QEMU (K6)

Окремий K6 job у тому самому workflow [50647134938](https://github.com/juv4uk/wsm-desktop/actions/runs/50647134938) завершився успішно на тимчасових QEMU images:
- **VirtIO-blk:** scratch-image sector 0 записаний, flush виконаний, дані прочитані назад; host перевірив записаний frame. Додаткові негативні випадки перевірили foreign disk, read-only device, absent device й заборону виходу за сектор 0. Це єдиний із трьох шляхів у цьому job, де тест цілеспрямовано виконує запис, і він працює лише з disposable image.
- **AHCI/SATA:** QEMU виявив ICH9 AHCI та два SATA-пристрої; IDENTIFY і читання секторів boot/scratch дисків пройшли, WSMB frame прочитано. Scratch image залишився byte-identical — записів не було. Окремо пройшов inventory-only негативний сценарій без команд до диска.
- **NVMe:** пройшли Identify controller/namespace і читання секторів через I/O queue; перевірено WSMB frame, відмову для 4 KiB namespace та sector-out-of-range. Scratch image byte-identical — записів не було.

Статус: **QEMU-FUNCTIONAL для перелічених read/write/negative сценаріїв на тимчасових образах**. Це не є доказом доступу до дисків на фізичній H170, mount файлової системи, persistent `/bazar`, збереження покоління після reboot або recovery.

### Що лишається відкритим

- Фізичний GOP mode selection: задати й перевірити WSM minimum requirements до kernel handoff; окремо зафіксувати реальні H170 modes і результат власника.
- USB: клавіатура й миша доведені лише в QEMU; фізичний H170, хаби, складені пристрої та hot-plug ще ні.
- Absolute VMMouse polling уже від'єднано від наявності PS/2 IRQ у коді (#2824); окремий QEMU end-to-end proof absolute-motion і фізична H170 перевірка ще потрібні.
- Реальний H170 keyboard/mouse, GPU/scanout, storage та інші периферійні шляхи лишаються **NOT_TESTED** до owner-run перевірки.
- Native filesystem mount/read/write, persistent Bazar generation switch, install/reboot/rollback і recovery лишаються окремим обсягом #2833.

## Актуалізація main після початкового зрізу (2026-12-22)

Цей розділ має пріоритет над відповідними історичними рядками початкової матриці вище.

### Екран і введення

PR [#2824](https://github.com/juv4uk/wsm-desktop/pull/2824) виправив попередню відсутність обробки `Wm.ScreenApply` у ядрі та залежність опитування абсолютного VMMouse від PS/2 budget. Поточний код `kernel/src/wsm.desktop.pas` обробляє `ScreenApply`, відкриває підтвердження та відновлює попередню конфігурацію за відмови/тайм-ауту; `kernel/src/wsm.kernel_input.pas` опитує `WsmVmMouseRead` незалежним циклом. QEMU rollback/confirm/golden та базовий PS/2/UI сценарій мають PASS. Це не є окремим end-to-end доказом абсолютного VMMouse і не є H170 input acceptance.

### Фізичний GOP mode

У поточному `main` pre-boot minimum width/height досі `None`: kernel отримує вже вибраний режим через BootInfo і не викликає GOP після handoff. PR [#2844](https://github.com/juv4uk/wsm-desktop/pull/2844) **закрито без злиття**, і його заміна [#3042](https://github.com/juv4uk/wsm-desktop/pull/3042) також **закрита без злиття**, тому жодна з цих змін не входить до `main`. Батьківська задача [#2830](https://github.com/juv4uk/wsm-desktop/issues/2830) лишається відкритою. Отже вибору фізичного режиму в `main` немає, і його не можна подавати як чернетку, що ось-ось увійде.

Задумана фізична ціль — **точно 1920×1080 (Full HD)**; 2560×1600 не є прийнятною заміною. Ця ціль у `main` **не реалізована й не перевірена**: фізичний GOP mode selection лишається **NOT_VERIFIED** до окремого owner-run H170 acceptance. Відсутність відкритого PR тут не означає прогресу.

### Host-бекенд X11 не є native kernel дисплеєм

PR [#3052](https://github.com/juv4uk/wsm-desktop/pull/3052) додав режим `vyshnia-m0 --x11`: `ui/src/vy_x11.pas` говорить протоколом X11 напряму через unix-сокет без libX11, введення йде через `vy_input`, а шлях `/dev/fb0` і код ядра не змінювалися. Перевірено у WSLg (Kali). Для матриці паритету це **host/WSL бекенд подання**, а не native kernel display чи input: він доводить, що спільні `vy_*` модулі дають живий робочий стіл на хості, але не закриває [#2830](https://github.com/juv4uk/wsm-desktop/issues/2830) (UEFI GOP → робочий стіл у власному ядрі) і не є H170 evidence. Клік людини у вікні X11 на момент запису не перевірявся.

### Блокові пристрої після PR #2999

PR [#2999](https://github.com/juv4uk/wsm-desktop/pull/2999) злитий 2026-12-21 (merge `445efb4cb72f60ee5050e772b6081f1e3ef19e58`). VirtIO-blk тепер читає місткість із PCI device config, використовує 64-бітний LBA для читання/запису та відхиляє LBA за межами місткості до публікації запиту в чергу. У QEMU перевіряються місткість тимчасового образу, читання LBA 1, запис/flush/readback scratch-даних і негативний випадок `LBA = CapacitySectors`. Exact-head CI PR #2999 завершив усі сім workflow успішно (FPC build з `make fpc-system`, K6 VirtIO/AHCI/NVMe disposable-image acceptance та пов'язані UI/FPC/Bazar/locale/runner guards).

Це підсилює **QEMU-FUNCTIONAL блочний рівень VirtIO**, але не додає mount/read/write файлової системи, persistent `/bazar`, атомарного generation switch, install→reboot witness або recovery. AHCI та NVMe в цьому acceptance лишаються read-only; жоден із цих доказів не є H170 storage acceptance.

## Актуалізація 2026-12-23: диски й пам'ять між запусками

Цей розділ має пріоритет над рядками «Storage controllers» і «Файлова система та /bazar» вище.

PR [#3177](https://github.com/juv4uk/wsm-desktop/pull/3177): драйвер AHCI дістав `WRITE DMA EXT` і `FLUSH CACHE EXT` (лише з явним дозволом), а ядро у віртуальній машині тримає лічильник запусків і налаштування в томі «Комори» з `wsm.state` на SATA-диску, коли такого тому на VirtIO нема. Самотест `WSM_AHCI_SELFTEST checks=108 failures=0`; `kernel/qemu-ahci.sh`: `boots=1`, після перезапуску `boots=2`, а на «фізичній» машині (без біта гіпервізора) диск побайтово той самий. NVMe лишається лише для читання. Монтування `/bazar`, установка, recovery й запис на фізичний диск: **NOT_IMPLEMENTED / NOT_TESTED**.

## Що саме працювало раніше й чому цього недостатньо тепер

| Guix/Linux надавав | Що WSM має надати нативно |
|---|---|
| Linux driver model, PCI/USB drivers, evdev, fbdev/DRM/KMS | власні FPC PCI/MMIO/IRQ та конкретні device drivers; GOP framebuffer path і повний input/HID |
| Linux TCP/IP, NIC drivers, DHCP service з Guix | NIC driver, Ethernet, ARP/IP, DHCP/DNS, transport/socket boundary і capability checks |
| Linux filesystem/block layer | block-device contract, Komora/filesystem, mount, read/write, persistence та recovery |
| Shepherd і Guix service configuration | native service lifecycle/status/action model, який показує Вишня |
| Guix package store, profiles, generations | Bazar + Komora + system manifest, атомарне перемикання generation і rollback |
| Linux process/POSIX runtime | FPC kernel services + узгоджений WASM/WASI boundary для зовнішніх програм |
| Guix installer/image tooling | FPC manifest/plan/image writer та GUI installation flow із fail-closed physical-write boundary |

Ця таблиця описує джерело попередньої можливості, а не гарантує, що кожна функція була однаково доступна в кожній Guix-збірці. Старі Guix issues/PR лишаються provenance; їхній статус не є native-kernel acceptance.

## Пов'язані ADR і задачі

- Guix history: ADR 0001 (superseded для активної архітектури), #55, #919–#923.
- Native kernel/hardware: ADR 0032, ADR 0033, #5, #8, #510.
- UI: ADR 0011, ADR 0014, ADR 0018, ADR 0023, ADR 0034, ADR 0035, #948, #1698–#1705.
- System services: ADR 0019, ADR 0026, ADR 0038, #1817.
- Storage/install: ADR 0029, ADR 0032, ADR 0033, ADR 0036, ADR 0044, #1328, #1651–#1655.
- External programs: ADR 0016, ADR 0037, #1327, #1658–#1662.

## Порядок відновлення

1. P0 — реєстр (#2829): пройти всі функції, знайти старе джерело, native owner/module, test та proof state.
2. P1 — display/input (#2830): роз'єднати physical GOP mode і logical canvas; виправити ScreenApply, спільний viewport, абсолютне введення; далі USB HID.
3. P1 — services (#2831): time/power/network/capabilities; не показувати дію як доступну без kernel implementation.
4. P1 — desktop/apps (#2832): прогнати host і kernel однаковими сценаріями; відсутні capabilities показувати явно.
5. P1 — storage/install/recovery (#2833): окремий QEMU disk, Комора, persistent Bazar generation, install/reboot/rollback.
6. P1 — WASM/WASI (#2834): одна FPC-програма з package.card має відкрити вікно й працювати в native kernel runtime.

## Критерій завершення

Жодна функція, яку WSM раніше надавала або використовувала в Guix/Linux, не лишається без записаного рішення: нативна реалізація й тест або свідоме пояснення, чому її не підтримуємо. QEMU functional evidence й H170 owner evidence ведуться окремо. Фізичний диск не використовується для CI чи агентських тестів.
