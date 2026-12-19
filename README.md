<!-- vyshnia-logo -->
<h5 align="center"><samp>
&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;,-.&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;<br>
&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;/&nbsp;&nbsp;,'&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;<br>
&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;/&nbsp;&nbsp;/&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;<br>
&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;.--'.-'&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;<br>
&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;/&nbsp;&nbsp;.&nbsp;&nbsp;\&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;<br>
&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;|&nbsp;&nbsp;'&nbsp;.&nbsp;&nbsp;|&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;<br>
&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;\&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;/&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;<br>
&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;`---'&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;<br>
&nbsp;.-~~~~~~~~~~~~~~~~~~~~~-.<br>
&nbsp;(&nbsp;&nbsp;~&nbsp;&nbsp;~&nbsp;&nbsp;~&nbsp;&nbsp;~&nbsp;&nbsp;~&nbsp;&nbsp;~&nbsp;&nbsp;~&nbsp;&nbsp;)<br>
&nbsp;`-.__.-~~-.__.-~~-.__.--'<br>
&nbsp;|&nbsp;&nbsp;*&nbsp;&nbsp;.&nbsp;&nbsp;*&nbsp;&nbsp;.&nbsp;&nbsp;*&nbsp;&nbsp;.&nbsp;&nbsp;*&nbsp;&nbsp;|<br>
&nbsp;|=======================|<br>
&nbsp;|&nbsp;&nbsp;.&nbsp;&nbsp;*&nbsp;&nbsp;.&nbsp;&nbsp;*&nbsp;&nbsp;.&nbsp;&nbsp;*&nbsp;&nbsp;.&nbsp;&nbsp;|<br>
&nbsp;|_______________________|
</samp></h5>

# WSM Desktop - ~Вишня~

[![Зб╕рка FPC](https://github.com/juv4uk/wsm-desktop/actions/workflows/fpc-build.yml/badge.svg)](https://github.com/juv4uk/wsm-desktop/actions/workflows/fpc-build.yml)
[![Bazar](https://github.com/juv4uk/wsm-desktop/actions/workflows/bazar.yml/badge.svg)](https://github.com/juv4uk/wsm-desktop/actions/workflows/bazar.yml)
[![Native runner guard](https://github.com/juv4uk/wsm-desktop/actions/workflows/native-runner-guard.yml/badge.svg)](https://github.com/juv4uk/wsm-desktop/actions/workflows/native-runner-guard.yml)
[![Л╕ценз╕я: ВОЛЬНОСТ╤](https://img.shields.io/badge/%D0%BB%D1%96%D1%86%D0%B5%D0%BD%D0%B7%D1%96%D1%8F-%D0%92%D0%9E%D0%9B%D0%AC%D0%9D%D0%9E%D0%A1%D0%A2%D0%86-blue.svg)](LICENSE)

> Власна ц╕л╕сна система на Free Pascal: ядро ╕ ╓ ╕нтерфейс, а кожна програма це в╕кно.

**~Вишня~** це одна система в╕д завантаження до програм: в╕кна, меню, шрифт, пакети й керування зал╕зом. Без терм╕налу й без сервера в╕кон; задум натхненний першим Macintosh, код ╕ вигляд сво╖. Чинний ╕нструментар╕й - Free Pascal Compiler (FPC) та власний пакетний менеджер Bazar. GNU Guix належить до попередньо╖ л╕н╕╖ й б╕льше не ╓ build backend, package manager або залежн╕стю активного CI.

## Принципи

- **Одна ц╕л╕сна система.** Ядро ╕ ╓ ╕нтерфейс; програми викликають систему напряму, а не пишуть пов╕домлень окремому серверу.
- **Кожна д╕я з в╕кна.** Налаштування, пакети, помилки й установка живуть у в╕кнах, а не в командах, як╕ треба знати.
- **Зал╕зо в╕доме наперед.** Система сама чита╓, що це за комп'ютер, ╕ добира╓ п╕д нього пакети.
- **Система збира╓ сама себе.** Мета: з власних джерел комп╕лятором Free Pascal отримати новий образ.
- **Чесн╕ докази.** Перев╕рене у в╕ртуальн╕й машин╕ не вважа╓ться перев╕реним на зал╕з╕.
- **Чуже лиша╓ться чужим.** Нашу л╕ценз╕ю ма╓мо т╕льки на нашу роботу.

## Спробувати

Ядро в QEMU на Windows (типово машина, близька до зал╕за власника, 960x540):

```powershell
powershell -File kernel\run-qemu.ps1
```

Якщо образу ще нема, скрипт в╕зьме його з останньо╖ зелено╖ зб╕рки `main` (потр╕бен `gh` з входом); `-Update` бере св╕жий. Подробиц╕: [kernel/README.md](kernel/README.md).

Той самий ╕нтерфейс на Windows чи Linux, без ядра: [ui/README.md](ui/README.md).

## Перев╕рки

- [FPC build](.github/workflows/fpc-build.yml) - ядро, ╕нтерфейс ╕ системн╕ програми.
- [Bazar](.github/workflows/bazar.yml) - окрема комп╕ляц╕я та самотести пакетного менеджера й в╕кна ~Пакети~.
- [FPC package](.github/workflows/fpc-package.yml) - bootstrap FPC 3.2.2, власна зб╕рка FPC 3.3.1, пакування Bazar, встановлення та перев╕рка.
- [FPC WASI build](.github/workflows/fpc-wasi-build.yml) - прямий FPC cross-compiler та byte-exact witness.

Наскр╕зна active-зб╕рка без Guix: [FPC-only build](docs/FPC-ONLY-BUILD.md).
Журнал продуктивност╕ К╕сточки та методика вим╕рювань: [KISTOCHKA-BENCHMARKS](docs/performance/KISTOCHKA-BENCHMARKS.md).
Статичний аудит ц╕╓╖ л╕н╕╖: [аудит 2026-12-16](docs/audit/2026-12-16-static-audit.md).
Локальний entrypoint - `make fpc-system`; в╕н збира╓ Pascal tools, host UI та
UEFI kernel image з явно переданих native й embedded FPC.

╤нсталяц╕я належить в╕кнам ~Вишн╕~ (`ui/src/vy_install*.pas`, ~Пакети~). Поточна
реал╕зац╕я - безпечний preview: повного production lifecycle та destructive
APPLY ще нема╓; ф╕зичн╕ диски не зм╕нюються. Меж╕ й перев╕рений стан: [INSTALLER-UI](docs/INSTALLER-UI.md).
Попередн╕ Guix/Calamares/CLI/TUI ╕нструкц╕╖ збережен╕ лише як [арх╕в](docs/ROADMAP.md#спадок-guix).

## Що працю╓, а що н╕

Перев╕рено в QEMU (OVMF), **не на ф╕зичному зал╕з╕**:

- ядро на FPC завантажу╓ться через UEFI, ма╓ власну купу, таймер ╕ переривання;
- ядро зв╕ту╓ про процесор, пам'ять, ACPI й PCI;
- в╕конна система в ядр╕ та на хост╕ одна (`vy_wm`, `vy_core`): значки, меню, в╕кна, клав╕атурн╕ скорочення;
- миша й клав╕атура PS/2, у в╕ртуальн╕й машин╕ ще й абсолютна миша без захоплення;
- диски в QEMU: VirtIO-blk чита╓ й запису╓ сектор 0 тимчасового scratch-диска; AHCI/SATA та NVMe проходять `IDENTIFY/Identify` ╕ читають сектор 0 лише для читання. Детал╕ й обмеження: [VirtIO](kernel/K6-VIRTIO-BLK.md), [AHCI](kernel/K6-AHCI.md), [NVMe](kernel/K6-NVME.md).

Ще не працю╓:

- в╕кна в ядр╕ ще не мають за собою файлово╖ системи, мереж╕ чи пакет╕в ╕ н╕чого не збер╕гають;
- на ф╕зичному H170 активне читання диск╕в не перев╕рене: AHCI та NVMe працюють лише в режим╕ огляду рег╕стр╕в, без команд; ф╕зичний запуск - `NOT_TESTED`;
- нема драйвер╕в USB, мереж╕, звуку й апаратного прискорення в╕деокарти;
- встановити систему на комп'ютер поки неможливо.

Поза ядром (FPC, перев╕ря╓ться самотестами й у CI): столи, в╕кна, файловий менеджер, теми, текстовий буфер редактора, пакетний менеджер `bazar` (NAR, SHA-256, п╕дписи, залежност╕) з╕ сховищем `/bazar`. `bazar` зроблений на честь Олександра Буханського й натхненний [DeepStyle](docs/HISTORY-DEEPSTYLE.md).

## Напрям

| Що | Р╕шення |
| --- | --- |
| Власне ядро на FPC, ~Вишня~ його частина | [ADR 0032](docs/decisions/0032-fpc-kernel.md) |
| Ц╕л╕сна система без сервера в╕кон | [ADR 0014](docs/decisions/0014-integral-system.md) |
| Керування лише через ╕нтерфейс, без терм╕налу | [ADR 0015](docs/decisions/0015-no-terminal-gui-managed-system.md) |
| Система й пакетний менеджер знають зал╕зо | [ADR 0033](docs/decisions/0033-hardware-oriented-system.md) |
| Два р╕вн╕ пакет╕в | [ADR 0029](docs/decisions/0029-two-level-packages.md) |
| Консоль, serial ╕ recovery - три р╕зн╕ реч╕ | [ADR 0038](docs/decisions/0038-console-serial-recovery.md) |
| Меж╕ POSIX ╕ WASI в хост-шар╕ | [ADR 0037](docs/decisions/0037-posix-wasi-boundaries.md) |
| Кодування тексту системи - KOI8-U | [Карта м╕грац╕╖](docs/encoding/KOI8U-MIGRATION-MAP.md) |
| Коли база п╕дмножини Паскаля може зрости | [ADR 0041](docs/decisions/0041-subset-ratchet-growth.md) |
| П╕дмножина Pascal, якою пишемо UI | [PASCAL-SUBSET](docs/PASCAL-SUBSET.md) |

Напрям задав власник; статуси самих ADR (зокрема `proposed`) зм╕ню╓ т╕льки в╕н. Система ма╓ збирати сама себе комп╕лятором FPC; нового Python не пишемо.

Долуча╓тесь: [AGENTS.md](AGENTS.md), [CONTRIBUTING.md](CONTRIBUTING.md), завдання з м╕ткою [`agent-task`](https://github.com/juv4uk/wsm-desktop/issues?q=is%3Aissue+is%3Aopen+label%3Aagent-task).

## Документи

- [Арх╕тектура](docs/ARCHITECTURE.md) ╕ [дорожня карта](docs/ROADMAP.md)
- [Ре╓стр р╕шень](docs/DECISIONS.md)
- [╤нтерфейс ~Вишн╕~](docs/UI-SYSTEM.md), [скорочення клав╕ш](docs/UI-SHORTCUTS.md)
- [Апаратний зв╕т](docs/hardware/HWCHECK.md): FPC read-only PCI report (`make -C tools/pascal wsm-hwcheck`)
- [Поточний ╕нсталятор](docs/INSTALLER-UI.md): FPC-в╕кна, read-only preview та ч╕тк╕ меж╕ безпеки.
- [Арх╕в попередньо╖ л╕н╕╖](docs/ROADMAP.md#спадок-guix): ╕сторичн╕ ╕нсталятор, канал, проф╕л╕ й pre-release.

## Стад╕я

**Стад╕я про╓кту:** pre-alpha, власне ядро в QEMU. Опубл╕кован╕ pre-release `0.1.0-rc1` (Hardware Preview), `0.1.0-rc2` (live ISO) ╕ `0.1.0-rc3` (три ╕нсталятори) належать до попередньо╖ л╕н╕╖ на Guix. `0.1.0-rc4` описано в [RELEASE-INFO.json](RELEASE-INFO.json) ╕ [RELEASE-NOTES.md](RELEASE-NOTES.md), але **не опубл╕ковано**. Образ╕в для встановлення на комп'ютер нема.

Англ╕йський переклад: [README.en.md](README.en.md). Канон╕чною ╓ укра╖нська верс╕я.

## Л╕ценз╕я та походження

Наш п╕дтверджений ориг╕нальний авторський внесок - п╕д **ВОЛЬНОСТЯМИ** ([LICENSE](LICENSE)). Чужий код, upstream, форки, vendor, submodule, залежност╕, тексти, дан╕, модел╕, ваги та мед╕а лишаються п╕д сво╖ми л╕ценз╕ями, attribution ╕ NOTICE. Кореневий LICENSE не перелицензову╓ автоматично все дерево.

Переваги ВОЛЬНОСТ╤ за задумом: в╕льне користування, вивчення, зм╕на та творення нового; вза╓мн╕сть вол╕; р╕вн╕сть автора й користувача; недопущення влади над наступником; прагнення до б╕льшо╖ свободи й меншо╖ залежност╕; короткий людський текст. Це ц╕нност╕, не окрем╕ юридичн╕ гарант╕╖.

Не називай ВОЛЬНОСТ╤ MIT/GPL/Apache, copyleft, public domain, OSI-approved або стандартним SPDX ID. Не домислюй patent grant, warranties, liability, termination, sublicensing, source disclosure, share-alike чи галузев╕ заборони. Не застосовуй нератиф╕кован╕ VEPL/HFL-чернетки. Не зм╕нюй LICENSE/VOLNOST.md без прямого р╕шення власника.

Див. docs/LICENSING.md, REUSE.toml та LICENSES/: LicenseRef-VOLNOSTI застосовувати лише до власних файл╕в, сторонн╕ package/driver/firmware/SDK та upstream матер╕али збер╕гають сво╖ умови.

Повний алгоритм, переваги та меж╕: [пол╕тика ВОЛЬНОСТ╤ та авторства](https://github.com/juv4uk/ecosystem/blob/master/docs/policy/VOLNOST-AND-AUTHORSHIP.md).
