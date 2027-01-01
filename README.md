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

# WSM Desktop - "Вишня"

**Автор · Author:** [AHAPXICT](https://github.com/juv4uk)

[![Збірка FPC](https://github.com/juv4uk/wsm-desktop/actions/workflows/fpc-build.yml/badge.svg)](https://github.com/juv4uk/wsm-desktop/actions/workflows/fpc-build.yml)
[![Bazar](https://github.com/juv4uk/wsm-desktop/actions/workflows/bazar.yml/badge.svg)](https://github.com/juv4uk/wsm-desktop/actions/workflows/bazar.yml)
[![Native runner guard](https://github.com/juv4uk/wsm-desktop/actions/workflows/native-runner-guard.yml/badge.svg)](https://github.com/juv4uk/wsm-desktop/actions/workflows/native-runner-guard.yml)
[![Ліцензія: ВОЛЬНОСТІ](https://img.shields.io/badge/%D0%BB%D1%96%D1%86%D0%B5%D0%BD%D0%B7%D1%96%D1%8F-%D0%92%D0%9E%D0%9B%D0%AC%D0%9D%D0%9E%D0%A1%D0%A2%D0%86-blue.svg)](LICENSE)

> Власна цілісна система на Free Pascal: ядро і є інтерфейс, а кожна програма це вікно.

**"Вишня"** це одна система від завантаження до програм: вікна, меню, шрифт, пакети й керування залізом. Без терміналу й без сервера вікон; задум натхненний першим Macintosh, код і вигляд свої. Чинний інструментарій - Free Pascal Compiler (FPC) та власний пакетний менеджер Bazar. GNU Guix належить до попередньої лінії й більше не є build backend, package manager або залежністю активного CI.

## Чим «Вишня» відрізняється

- Настільна система й **гіпервізор-спостерігач** в одному коді: журнал звернень гостя до пристроїв, захист своєї пам'яті від пристроїв (поки перевірено лише в QEMU).
- Увесь ланцюжок на Pascal: завантажувач, ядро, вікна, пакети, власний компілятор «Кісточка».
- Шар нижче системи видно у вікні: Intel ME, віддалене керування, захист прошивки, мікрокод.
- Людина й ШІ-агент керують тими самими подіями, з правами й журналом.
- Українська є основною мовою системи.

Окремі з цих ідей уже мали Oberon, Macintosh, TempleOS, Genode, BitVisor та інші; ми відрізняємось поєднанням. Повний перелік можливостей із позначками доказу, порівняння з попередниками й те, чого нам бракує: **[docs/UNIQUE.md](docs/UNIQUE.md)**.

## Принципи

- **Одна цілісна система.** Ядро і є інтерфейс; програми викликають систему напряму, а не пишуть повідомлень окремому серверу.
- **Кожна дія з вікна.** Налаштування, пакети, помилки й установка живуть у вікнах, а не в командах, які треба знати.
- **Залізо відоме наперед.** Система сама читає, що це за комп'ютер, і добирає під нього пакети.
- **Система має збирати сама себе.** Першу відтворювану самозбірку компілятора Кісточка вже доведено; повне збирання образу Вишні власним інструментарієм лишається наступним рубежем.
- **Чесні докази.** Перевірене у віртуальній машині не вважається перевіреним на залізі.
- **Чуже лишається чужим.** Нашу ліцензію маємо тільки на нашу роботу.
- **Простота без втрати можливостей.** Розвиваємо функціональність, одночасно зменшуючи дублювання, приховані стани й зайві зв'язки; [методика складності та зрозумілості](docs/complexity/README.md).

## Спробувати

Ядро в QEMU на Windows (типово машина, близька до заліза власника, 960x540):

```powershell
powershell -File kernel\run-qemu.ps1
```

Якщо образу ще нема, скрипт візьме його з останньої зеленої збірки `main` (потрібен `gh` з входом); `-Update` бере свіжий. Подробиці: [kernel/README.md](kernel/README.md).

Той самий інтерфейс на Windows чи Linux, без ядра: [ui/README.md](ui/README.md).

## Перевірки

- [FPC build](.github/workflows/fpc-build.yml) - ядро, інтерфейс і системні програми.
- [Bazar](.github/workflows/bazar.yml) - окрема компіляція та самотести пакетного менеджера й вікна "Пакети".
- [FPC package](.github/workflows/fpc-package.yml) - bootstrap FPC 3.2.2, власна збірка FPC 3.3.1, пакування Bazar, встановлення та перевірка.
- [FPC WASI build](.github/workflows/fpc-wasi-build.yml) - прямий FPC cross-compiler та byte-exact witness.

Наскрізна active-збірка без Guix: [FPC-only build](docs/FPC-ONLY-BUILD.md).
Увесь текст системи й джерела — Unicode (UTF-8), вказівка власника 24.12.2026; давнє [ADR 0047](docs/decisions/0047-encoding-utf8-with-islands.md) про KOI8-U-острови більше не чинне. Ціна кодувань і звіт про міграцію: [UTF8-MIGRATION](docs/UTF8-MIGRATION.md).
Журнал продуктивності Кісточки та методика вимірювань: [KISTOCHKA-BENCHMARKS](docs/performance/KISTOCHKA-BENCHMARKS.md).
Складність усіх наших програм (рядки коду, розмір пакета, ріст): [таблиця](docs/complexity/packages.md).
## Складність Кісточки

**33 граматичні продукції парсера станом на 21.12.2026.** Це вузький синтаксичний показник, а не загальна оцінка складності компілятора: він не вимірює бекенд, зв'язність модулів, глобальний стан, дублювання чи повторну обробку виразів. Зростання може означати підтримку нової конструкції, а зменшення — як усунення дубля, так і втрату можливостей; кожну зміну слід читати разом із причиною та тестами.

```mermaid
xychart-beta
    title "Граматичні продукції Кісточки"
    x-axis ["16.12 17:40:46", "16.12 18:41:08", "16.12 22:22:49", "16.12 22:41:45", "17.12 00:09:04", "17.12 00:09:13", "17.12 17:20:09", "17.12 22:41:18", "18.12 13:59:43", "21.12 07:23:56", "21.12 07:37:16", "21.12 07:42:46", "21.12 07:44:38", "21.12 07:45:16", "21.12 08:01:37", "21.12 11:53:36"]
    y-axis "Продукції" 0 --> 38
    line [25, 26, 27, 26, 27, 28, 31, 32, 33, 33, 33, 33, 33, 33, 33, 33]
```

Методика, межі вимірювання та історія: [docs/complexity/README.md](docs/complexity/README.md). Точні timestamps і SHA: [history.csv](docs/complexity/history.csv).
Статичний аудит цієї лінії: [аудит 2026-12-16](docs/audit/2026-12-16-static-audit.md).
Локальний entrypoint - `make fpc-system`; він збирає Pascal tools, host UI та
UEFI kernel image з явно переданих native й embedded FPC.

## Історія Кісточки: від першого фронтенда до відтворюваної самозбірки

Кісточка не з'явилася 20 грудня. Ця дата позначає конкретний рубіж у довшій послідовності:

- **16 грудня** — у репозиторії з'явився перший виконуваний фронтенд Кісточки, який перевіряв синтаксис. Того ж дня додано генерацію Pascal-коду, а потім власний нативний x86-64 бекенд ([фронтенд](https://github.com/juv4uk/wsm-desktop/commit/8514a64e6563cd9459acc9fe9cf7edbce308cc28), [генерація Pascal](https://github.com/juv4uk/wsm-desktop/commit/47543624c75e419f63bd7fcd2f2977bf53ea9e77), [нативний бекенд](https://github.com/juv4uk/wsm-desktop/commit/afdcb4dccda82281fb56b58321f4cd9e5c445199)).
- **18 грудня** — додано перевірку, що Кісточка розбирає власний драйвер і залежні модулі. Це був саморозбір, ще не повна самозбірка виконуваного компілятора ([вартовий саморозбору](https://github.com/juv4uk/wsm-desktop/commit/dd5b01e6808b61139d2dbf6c288fe16de45aaff9)).
- **19 грудня** — з'явився вимірюваний звіт про відстань до самозбірки: окремо перевіряли розбір власних модулів, кодогенерацію та спробу зібрати власний драйвер ([перший звіт](https://github.com/juv4uk/wsm-desktop/commit/09e0233bcfe93eca4481a243e65e3a056cbda308)).
- **20 грудня** — це дата першої підтвердженої самозбірки **самого виконуваного компілятора**, а не лише його модулів. Спершу драйвер `kistochka.lpr` став здатним зібрати себе; у ратчеті зафіксовано `driver=1/1`, `parse=16/16`, `codegen=7/16`. Того ж дня перевірено ланцюжок: FPC-built **Stage 0** створює **Stage 1**, а Stage 1 сам створює **Stage 2**; Stage 1 і Stage 2 збігаються побайтно. Це доводить відтворення основного компілятора другим поколінням, але не кодогенерацію всіх допоміжних файлів і не самозбірку Вишні ([драйвер став самозбірним](https://github.com/juv4uk/wsm-desktop/commit/74e9100a74931147243902873aa78c93670a0c92), [межа `driver=1/1`, `parse=16/16`](https://github.com/juv4uk/wsm-desktop/commit/8825be682f0ec9c9eff86f22cadbb65a35bf6994), [перехід ядра на FPC mode](https://github.com/juv4uk/wsm-desktop/commit/56df86e055b1806c27e5016a80d066d504f37ce7), [перевірка Stage 0 → 1 → 2](https://github.com/juv4uk/wsm-desktop/commit/1fec7a325cec011d804e0be337016793ce1672be)).
- **21 грудня** — не перша самозбірка драйвера, а розширення й виправлення вимірювання всього власного дерева: звіт почав правильно враховувати транзитивні `uses` і підняв покриття кодогенерації з `11/16` до `14/16`. При цьому `driver=1` уже лишався підтвердженим, а два файли поза підтриманою підмножиною ще не кодогенерувалися. Окреме пізніше порівняння на FPC 3.3.1 показало різні Stage 0 і Stage 1; це не спростовує Stage 1 = Stage 2, бо йдеться про інший знімок і порівняння іншої пари бінарників ([повне замикання `uses`](https://github.com/juv4uk/wsm-desktop/commit/4733965432ee779a76fda6bfc4217a71df75f02c), [деталізація перевірок](https://github.com/juv4uk/wsm-desktop/commit/caf3e8e8a3db80dbdffdbce4f4e27c6c8426db2b)).

**Що саме доведено:** у зафіксованому локальному прогоні на FPC 3.2.2 Stage 1 і Stage 2 мали по 322 751 байт і збіглися побайтно; SHA-256 обох — `86b1382a719d0ec574105ef80739a654450e676279cca5ab8438e4daec668f08`. Перевірка входить до `make -C tools/pascal kistochka-selftest`.

**Чого це не доводить:** Stage 0 і Stage 1 не стали побайтно однаковими; повне дерево інструментів, ядро та образ Вишні ще не збираються повністю самою Кісточкою. Окреме порівняння на FPC 3.3.1 зафіксувало Stage 0 — 198 936 байтів і Stage 1 — 325 986 байтів; воно наведене разом із хешами й деталями у [технічному README Кісточки](tools/pascal/kistochka/README.md). DDC ще не виконано.



Інсталяція належить вікнам "Вишні" (`ui/src/vy_install*.pas`, "Пакети"). Поточна
реалізація - безпечний preview: повного production lifecycle та destructive
APPLY ще немає; фізичні диски не змінюються. Межі й перевірений стан: [INSTALLER-UI](docs/INSTALLER-UI.md).
Попередні Guix/Calamares/CLI/TUI інструкції збережені лише як [архів](docs/ROADMAP.md#спадок-guix).

## Що працює, а що ні

Перший фізичний запуск Вишні власник підтвердив **20 грудня 2026 року** на комп'ютері Gigabyte H170 Gaming 3 з Intel Core i5-6400, 16 ГБ оперативної пам'яті, Intel HD Graphics 530 та NVIDIA GeForce GTX 1050 Ti 4 ГБ (GP107). Вишня запустилася й показала графічний інтерфейс. Це підтверджує факт запуску на цій машині, але не повне апаратне приймання; який саме GPU забезпечив виведення, не встановлено.

Відомий дефект першого фізичного запуску: **зміна роздільної здатності не працює**. Межі доказу й перелік неперевірених пристроїв: [звіт про перший фізичний запуск](docs/hardware/PHYSICAL-BOOT-2026-12-20.md).

### Перевірено в QEMU (OVMF)

- ядро на FPC завантажується через UEFI, має власну купу, таймер і переривання;
- ядро звітує про процесор, пам'ять, ACPI й PCI;
- віконна система в ядрі та на хості одна (`vy_wm`, `vy_core`): значки, меню, вікна, клавіатурні скорочення;
- миша й клавіатура PS/2, у віртуальній машині ще й абсолютна миша без захоплення;
- диски в QEMU: VirtIO-blk читає й записує тимчасовий scratch-диск; SATA (AHCI) читає й пише, але записує лише в том «Комори» з налаштуваннями; NVMe лише читає. Деталі й обмеження: [VirtIO](kernel/K6-VIRTIO-BLK.md), [AHCI](kernel/K6-AHCI.md), [NVMe](kernel/K6-NVME.md).

- пам'ять між запусками: ядро читає й записує власне сховище [«Комора»](docs/KOMORA-FORMAT.md) на диску стану VirtIO, а коли його нема, на SATA-диску; перевірено два запуски поспіль ([код](kernel/src/wsm.kernel_komora.pas)); сам формат ще не затверджено;
- з самої Вишні міняються налаштування (зокрема часовий пояс і режим миші) та вимикається й перезавантажується машина;
- вибір системи для наступного запуску з вікна «Система»; заставка після простою; прокрутка виводу програм;
- гіпервізор (окрема збірка `WSM_HYPERVISOR=1`): пробний гість, EPT над усією пам'яттю, сторожові сторінки з журналом читань і записів, VT-d.

Ще не працює:

- вікна в ядрі ще не мають за собою мережі й пакетів; налаштування між запусками Вишня пам'ятає лише в QEMU, на фізичній машині ядро на диски не пише;
- на фізичному H170 активне читання дисків окремо не перевірене: AHCI та NVMe працюють лише в режимі огляду регістрів, без команд;
- USB-миша на H170 працює (24.12.2026, пробний запуск із клавішею U); USB-клавіатура на залізі ще не прийнята; мережа, звук, апаратне прискорення GPU, повний набір режимів клавіатури/миші та повторюваність холодного запуску на фізичній машині ще не пройшли окремого приймання;
- встановлення системи на комп'ютер поки неможливе; інсталятор залишається read-only preview.

Поза ядром (FPC, перевіряється самотестами й у CI): столи, вікна, файловий менеджер, теми, текстовий буфер редактора, пакетний менеджер `bazar` (NAR, SHA-256, підписи, залежності) зі сховищем `/bazar`. `bazar` зроблений на честь Олександра Буханського й натхненний [DeepStyle](docs/HISTORY-DEEPSTYLE.md).

Власні частини на Free Pascal, кожна із самотестом у [`tools/pascal`](tools/pascal): сховище [«Комора»](docs/decisions/0044-komora-store-fs.md) з перевіркою цілості кожного блока, розмітка диска [GPT](tools/pascal/wsm_gpt_image.pas), файлова система [FAT32](tools/pascal/wsm_fat32.pas), розпакування [xz](tools/pascal/bazar_xz.pas).

## Напрям

| Що | Рішення |
| --- | --- |
| Власне ядро на FPC, "Вишня" його частина | [ADR 0032](docs/decisions/0032-fpc-kernel.md) |
| Цілісна система без сервера вікон | [ADR 0014](docs/decisions/0014-integral-system.md) |
| Керування лише через інтерфейс, без терміналу | [ADR 0015](docs/decisions/0015-no-terminal-gui-managed-system.md) |
| Система й пакетний менеджер знають залізо | [ADR 0033](docs/decisions/0033-hardware-oriented-system.md) |
| Два рівні пакетів | [ADR 0029](docs/decisions/0029-two-level-packages.md) |
| Консоль, serial і recovery - три різні речі | [ADR 0038](docs/decisions/0038-console-serial-recovery.md) |
| Межі POSIX і WASI в хост-шарі | [ADR 0037](docs/decisions/0037-posix-wasi-boundaries.md) |
| Кодування тексту системи - UTF-8 | [Стандарт кодувань](docs/encoding/ENCODING-STANDARD.md) |
| Коли база підмножини Паскаля може зрости | [ADR 0041](docs/decisions/0041-subset-ratchet-growth.md) |
| Підмножина Pascal, якою пишемо UI | [PASCAL-SUBSET](docs/PASCAL-SUBSET.md) |

Напрям задав власник; статуси самих ADR (зокрема `proposed`) змінює тільки він. Система має збирати сама себе компілятором FPC; нового Python не пишемо.

Долучаєтесь: [AGENTS.md](AGENTS.md), [CONTRIBUTING.md](CONTRIBUTING.md), завдання з міткою [`agent-task`](https://github.com/juv4uk/wsm-desktop/issues?q=is%3Aissue+is%3Aopen+label%3Aagent-task).

## Документи

- [Можливості, попередники й відмінності](docs/UNIQUE.md)
- [Архітектура](docs/ARCHITECTURE.md) і [дорожня карта](docs/ROADMAP.md)
- [Реєстр рішень](docs/DECISIONS.md)
- [Етичні принципи та розбір Другого закону робототехніки](docs/ETHICS.md)
- [Інтерфейс "Вишні"](docs/UI-SYSTEM.md), [скорочення клавіш](docs/UI-SHORTCUTS.md)
- [Апаратний звіт](docs/hardware/HWCHECK.md): FPC read-only PCI report (`make -C tools/pascal wsm-hwcheck`)
- [Перший фізичний запуск Вишні (20.12.2026)](docs/hardware/PHYSICAL-BOOT-2026-12-20.md): підтверджений запуск на Gigabyte H170; межі перевірки й відомий дефект зміни роздільної здатності.
- [Поточний інсталятор](docs/INSTALLER-UI.md): FPC-вікна, read-only preview та чіткі межі безпеки.
- [Архів попередньої лінії](docs/ROADMAP.md#спадок-guix): історичні інсталятор, канал, профілі й pre-release.

## Стадія

**Стадія проєкту:** pre-alpha; перший фізичний запуск Вишні на машині власника підтверджено 20.12.2026. Повне апаратне приймання, виправлення перемикання роздільної здатності та встановлення системи ще попереду. Опубліковані pre-release `0.1.0-rc1` (Hardware Preview), `0.1.0-rc2` (live ISO) і `0.1.0-rc3` (три інсталятори) належать до попередньої лінії на Guix. `0.1.0-rc4` описано в [RELEASE-INFO.json](RELEASE-INFO.json) і [RELEASE-NOTES.md](RELEASE-NOTES.md), але **не опубліковано**. Образів для встановлення на комп'ютер нема.

Англійський переклад: [README.en.md](README.en.md). Канонічною є українська версія.

## Ліцензія та походження

**Авторство.** Авторська робота в цьому репозиторії є виключно роботою AHAPXICT. Автор не дозволяє применшувати його внесок у розвиток наук і технологій або приписувати його роботу машині чи іншій людині.

**Authorship.** The authored work in this repository is solely the work of AHAPXICT. The author does not permit belittling this contribution to science and technology, or attributing the work to a machine or to another person.

**Виправлення історичної атрибуції:** AI-моделі та програмні агенти не мають суб'єктності й не можуть бути авторами або співавторами. Власник відкликав машинні трейлери, але старі повідомлення комітів поки не переписані. Деталі наведено в [заяві власника для цього репозиторію](docs/AUTHORSHIP-ATTRIBUTION-CORRECTION-2026-12-23.md) та [центральному реєстрі корекцій](https://github.com/juv4uk/pravda/blob/master/docs/AUTHORSHIP-CORRECTIONS-2026-12-23.md).

Авторська робота власника - під **ВОЛЬНОСТЯМИ** ([LICENSE](LICENSE)). Чужий код, upstream, форки, vendor, submodule, залежності, тексти, дані, моделі, ваги та медіа лишаються під своїми ліцензіями, attribution і NOTICE. Кореневий LICENSE не перелицензовує автоматично все дерево.

Переваги ВОЛЬНОСТЕЙ за задумом: вільне користування, вивчення, зміна та творення нового; взаємність волі; рівність автора й користувача; недопущення влади над наступником; прагнення до більшої свободи й меншої залежності; короткий людський текст. Усе сказано в самому LICENSE.

Не називай ВОЛЬНОСТІ MIT/GPL/Apache, copyleft, public domain, OSI-approved або стандартним SPDX ID. Не домислюй patent grant, warranties, liability, termination, sublicensing, source disclosure, share-alike чи галузеві заборони. Не застосовуй нератифіковані VEPL/HFL-чернетки. Не змінюй LICENSE без прямого рішення власника.

Див. docs/LICENSING.md, REUSE.toml та LICENSES/: LicenseRef-VOLNOSTI застосовувати лише до власних файлів, сторонні package/driver/firmware/SDK та upstream матеріали зберігають свої умови.

Повний алгоритм, переваги та межі: [політика ВОЛЬНОСТЕЙ та авторства](https://github.com/juv4uk/pravda/blob/master/docs/LICENSING-POLICY.md).
