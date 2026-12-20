# Функціональний паритет Guix → власне ядро Вишні

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

- **Зріз коду:** main на 208f5dda2865fad1b713f597e76e53b767403800
- **Дата перевірки:** 2026-12-20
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

QEMU, host build, WSL і фізична H170 — різні середовища. Один результат не підміняє інший. Перший фізичний boot Вишні на Gigabyte H170 Gaming 3 власник підтвердив 20.12.2026: це доказ завантаження на цій машині, але не повного hardware acceptance. Будь-які подальші фізичні перевірки виконує тільки власник; автоматизовані тести пишуть лише у файли-образи та QEMU snapshot.

## Початкова матриця

| Можливість | Що є в поточному коді | Що доведено / чого бракує | Початковий стан |
|---|---|---|---|
| UEFI handoff і GOP framebuffer | wsm.bootinfo, wsm.gop_surface, wsm.desktop, wsm.entry | Є QEMU boot/framebuffer evidence та підтверджений власником перший фізичний boot на H170. Це доводить, що Вишня показує базову поверхню на цій машині, але не повний режимний API чи роботу всіх периферійних пристроїв. | QEMU-BOOTED + H170-OBSERVED |
| Фізичний режим дисплея | Ядро приймає вже вибрані буфер, ширину, висоту, stride та pixel format через BootInfo. У kernel path немає GOP mode enumeration/SetMode. | Після ExitBootServices активний kernel path не має UEFI GOP protocol для вибору режиму. Режим має бути обраний на UEFI/bootloader етапі; це окремо від логічного полотна Вишні. | NOT_IMPLEMENTED у kernel; фізична зміна роздільної здатності не працює |
| Логічне полотно та масштаб | wsm.desktop.pas використовує ShowcaseWidth/ShowcaseHeight; wsm.kernel_input.pas окремо задає InputFrameWidth/InputFrameHeight = 960x540. | У поточному main WsmDesktopEvent не обробляє Wm.ScreenApply; рендерер і введення залишаються жорстко прив'язаними до 960×540. Вікно налаштувань не може завершити наскрізне перемикання полотна в ядрі. | NOT_IMPLEMENTED у current main |
| PS/2 keyboard/mouse | wsm.kernel_irq, wsm.input, wsm.kernel_input | QEMU має попередні функціональні маркери IRQ клавіатури/миші й реальні події key/move/button у віконній системі. Фізичну клавіатуру/мишу на H170 слід перевірити окремо. | QEMU-FUNCTIONAL на попередньому acceptance; H170 input NOT_TESTED |
| Абсолютний VMMouse | wsm.vmmouse і WsmInputFeedAbsolute | Код читання є, але WsmKernelInputPoll опитує VMMouse лише коли Budget > 0 (тобто коли в цій ітерації вже були сирі PS/2 події). Абсолютний рух без PS/2 трафіку може не дійти до UI. | FAILED_WITH_EVIDENCE (кодова умова) |
| USB/xHCI/HID | wsm.kernel_xhci | Зчитується PCI BAR і capability inventory. У самому модулі прямо задекларовано, що USB enumeration, controller reset, Run/Stop, doorbells та DMA не реалізовані. USB keyboard/mouse HID path відсутній. | QEMU inventory only; NOT_IMPLEMENTED functional USB |
| CPU, пам'ять, ACPI, PCI | wsm.hwreport, wsm.cpu, wsm.memmap, wsm.acpi, wsm.pci | Ядро виводить CPU/memory/ACPI/PCI facts у serial; попередні QEMU boot logs показали ці розділи. Фізичний boot підтверджено, але окремі контролери й можливості не вважаються функціональними лише за PCI inventory. | QEMU inventory + H170 boot observed |
| RTC і таймер | wsm.rtc, wsm.kernel_irq, wsm.entry | CMOS RTC читається на старті; PIT IRQ0 працює близько 1000 Гц; QEMU timer self-test має PASS. Повноцінна синхронізація часу з мережею не реалізована. | QEMU-FUNCTIONAL for boot clock/timer |
| Мережа | У UI є host adapter vy_network_host; ADR 0019 описував попередній Linux network driver + Guix dhcpcd path. | У kernel/src немає native NIC/network stack path. Host read-only status не є мережевою функцією ядра; DHCP, DNS, маршрути й socket API нативного ядра не доведені. | NOT_IMPLEMENTED native |
| Системні служби | У host build є vy_services_host / Shepherd status adapter; ADR 0026 описує читання Shepherd. | Shepherd є частиною старої Guix/Linux лінії. У native kernel немає Shepherd і поки немає власного service manager/lifecycle для служб. | HOST_ONLY; native NOT_IMPLEMENTED |
| Shutdown/reboot | wsm.power і wsm.power_x86_64 містять низькорівневі операції та IO adapter. | kernel.entry не під'єднує ці API до системного меню; issue #1817 залишається відкритим. Unit/API наявність не доводить повний QEMU shutdown/reboot. | COMPILED/UNIT only; QEMU-FUNCTIONAL NOT_TESTED |
| Storage controllers | wsm.kernel_virtio, wsm.kernel_ahci, wsm.kernel_nvme, wsm.kernel_disks | Є окремі драйверні/probe модулі. VirtIO має read path і запис/readback лише для явно позначеного scratch image. AHCI/NVMe відділяють physical inventory від hypervisor active read path. Звичайний ISO acceptance run з CD-ROM не довів наявність persistent writable disk; це треба тестувати окремим disposable QEMU image. | Частково COMPILED; storage acceptance NOT_TESTED |
| Файлова система та /bazar | Є disk registry/view; K5, Komora та Bazar мають окремі FPC напрацювання й ADR 0036/0044. | У native kernel ще не доведено mount/read/write filesystem, persistent package store або atomic generation switch. Самі NAR/SHA тести не доводять persistence після reboot. | NOT_IMPLEMENTED end-to-end; #1328/#2833 |
| Вікна й системний UI | wsm.desktop підключає спільні vy_wm, vy_core, vy_scene; wsm.entry має event loop. | Попередній QEMU acceptance перевірив фокус, переміщення/закриття вікон, shortcut, menu і whisker action. Це не повний тест усіх системних програм, діалогів і всіх дій. | Частковий QEMU-FUNCTIONAL; app parity NOT_TESTED |
| Програми й WASM/WASI | ui/src/vy_wasi.pas, vy_wasm.pas мають host runtime/підмножину WASI; #1327 веде kernel K4. | FPC wasip1 build і host tests не доводять instantiate/event-loop/Toolbox програми у власному kernel runtime. У kernel/src повний user-app WASM lifecycle не під'єднаний. | HOST_ONLY; kernel NOT_IMPLEMENTED |
| Інсталятор і оновлення | Host UI має read-only plan/preview; #1651–#1655 описують новий FPC/Bazar шлях. | APPLY і повний install→reboot→generation witness ще відсутні. Попередній Guix installer/rollback не є реалізацією native install lifecycle. | PREVIEW_ONLY; end-to-end NOT_IMPLEMENTED |
| Recovery | ADR 0038 описує serial recovery boundary. | У ADR прямо зафіксовано, що окремого recovery/safe-mode коду в kernel/src немає. | NOT_IMPLEMENTED |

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
