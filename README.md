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

# WSM Desktop

[![Перевірки репозиторію](https://github.com/juv4uk/wsm-desktop/actions/workflows/checks.yml/badge.svg)](https://github.com/juv4uk/wsm-desktop/actions/workflows/checks.yml)
[![Ліцензія: ВОЛЬНІСТЬ](https://img.shields.io/badge/%D0%BB%D1%96%D1%86%D0%B5%D0%BD%D0%B7%D1%96%D1%8F-%D0%92%D0%9E%D0%9B%D0%AC%D0%9D%D0%86%D0%A1%D0%A2%D0%AC-blue.svg)](LICENSE)

> Апаратно-орієнтований десктопний Linux на основі GNU Guix System; Nix/NixOS збережено як відкладений дослідницький напрям.

**WSM Desktop** — незалежний апаратно-орієнтований проєкт, мета якого — зручна й відтворювана десктопна система Linux із графічним інсталятором. Його головне призначення — відбирати й інтегрувати перевірені upstream-ядра, драйвери, firmware та апаратні інструменти для конкретних конфігурацій обладнання, роблячи докази сумісності зрозумілими ще до встановлення. GNU Guix System обрано системним backend-ом для першого релізу; Nix/NixOS відкладено, а не відкинуто. Проєкт не об'єднує їхні сховища пакетів і системні менеджери. Власні Guix-модулі WSM поширюватимуться через [окремий GNU Guix channel](docs/GUIX-CHANNEL.md); перший channel release цілиться лише в еталонне обладнання H170.

## Спробувати зараз

Єдина частина цього репозиторію, яка працює вже сьогодні, — апаратний колектор. Інвентаризація використовує sysfs і procfs; додатково колектор читає локальні індекси модулів ядра з `/lib/modules/<kernel>/` і, коли доступно, обмежену діагностику журналу ядра через фіксовані read-only команди `journalctl -k -b` або `dmesg`. Він не змінює block devices, таблиці розділів, файлові системи чи системний стан. За замовчуванням звіт іде в stdout; `--output PATH` записує лише JSON-звіт у явно вказаний файл.

```console
$ git clone https://github.com/juv4uk/wsm-desktop.git
$ cd wsm-desktop
$ python3 -m wsm_hwcheck --compact            # звіт JSON у stdout
$ python3 -m wsm_hwcheck --output hw.json     # або у файл
```

Доступний лише для читання **Hardware Preview RC1**: [примітки до релізу](RELEASE-NOTES.md) й [інструкція перевірки на реальному обладнанні](docs/RELEASE-TESTING.md). Він збирає звіт про обладнання та діагностичні плани, не встановлює WSM і не змінює диски. Використовується автентифікований вільний [channel lock](channels.lock.scm).

Звіт валідовується за версіонованою схемою і ставить `unknown` там, де доказів бракує,
замість того щоб вгадувати:

```console
$ python3 -m venv .venv
$ . .venv/bin/activate
$ python -m pip install 'jsonschema[format]==4.26.0'
$ python -m wsm_install --preflight --report hw.json --backend guix --dry-run
```

Команда `wsm_install` друкує діагностичний план для цієї машини. Це чернетка за задумом:
вона не стає планом встановлення, доки не обрано цільовий диск і не підтверджено
обов'язкові ролі пристроїв.

> **Статус: pre-alpha.** Повний disk-APPLY та підтримуваний шлях встановлення ще не готові.
> Репозиторій визначає архітектуру проєкту та основи розробки; колектор вище працює
> лише на читання і безпечний для запуску.

## Єдина UI-система «Вишня» (ранній прототип)

Паралельно з окремими frontend-ами інсталятора CLI/TUI/Calamares розробляється власна графічна оболонка для всіх програм WSM; її вбудований інсталяторний модуль описаний у [ADR 0017](docs/decisions/0017-installer-as-system-module.md) та [INSTALLER-UI.md](docs/INSTALLER-UI.md): 1-бітний кадровий буфер, вікна з областями відсікання, док, клавіатура, журнал подій з відтворенням, піксельний шрифт «Вишнева» з усією українською абеткою (пам'яті Василя Чебаника). Чистий Free Pascal без LCL, працює на `/dev/fb0` і evdev, без X11 і Wayland. Збирається в образ QEMU на Guix, де оболонка є службою Shepherd. Це прототип: перевірено на Windows, Linux у CI і в QEMU, на реальному залізі ще ні. Опис і запуск: [ui/README.md](ui/README.md), задум: [docs/UI-SYSTEM.md](docs/UI-SYSTEM.md), рішення: [ADR 0011](docs/decisions/0011-unified-ui-system.md). Лише наша робота йде під нашою ліцензією; чужі літери й код ми не присвоюємо.

## Мінімальний live-носій WSM

Компактний [Minimal Live Installer Preview RC3](https://github.com/juv4uk/wsm-desktop/releases/tag/0.1.0-rc3-minimal-live)
збирається на GitHub runner із `systems/live-minimal.scm` та обмеженням менше
2 GiB. Він містить власні `wsm-hwcheck`, `wsm-install` і `wsm-install-live`.
Цей RC дає hardware preflight і перегляд плану; APPLY вимкнено, тому він не
змінює розділи й не встановлює систему. Деталі — у
[документації live-релізу](docs/RELEASE-MINIMAL-LIVE.md).

## Реліз 0.1.0-rc1

Перший публічний pre-release — [WSM Desktop 0.1.0-rc1 — Hardware Preview](https://github.com/juv4uk/wsm-desktop/releases/tag/0.1.0-rc1). Це read-only інструменти та відтворюваний вихідний бандл, а не інсталяційний образ: підтримуваного встановлення в ньому немає.

Перевірка цілісності завантаженого:

```sh
sha256sum -c SHA256SUMS
python3 -c 'import json; d=json.load(open("release-manifest.json")); n="wsm-desktop-0.1.0-rc1-source.tar.gz"; print(d["source_commit"], d["artifacts"][n]["sha256"])'
```

Tarball будується з `git archive HEAD | gzip -n -9` з `mtime=0`, тож той самий коміт дає ті самі байти. Повні межі, відомі обмеження й порядок зворотного зв'язку — у [RELEASE-NOTES.md](RELEASE-NOTES.md).

## Стан проєкту

- [x] Ідентичність і межі проєкту
- [x] Початкова архітектура та політика ліцензування
- [ ] Подальше дослідження Nix/NixOS (не блокує перший Guix preview)
- [x] Обрати перший системний backend (GNU Guix; Nix відкладено, див. ADR 0004)
- [ ] Вибір frontend-а інсталятора та перевірка live-середовища
- [x] Підготовка Guix handoff-плану (dry-run; без виконання та запису на цільовий диск)
- [ ] Наскрізне встановлення в QEMU
- [ ] Тестування сумісності з обладнанням
- [ ] Перший публічний preview-образ

Milestones і критерії приймання — у [дорожній карті](docs/ROADMAP.md). Frontend інсталятора оцінюється в [issue #10](https://github.com/juv4uk/wsm-desktop/issues/10); Calamares не є зафіксованою залежністю. Напрямок «спершу обладнання, спершу upstream» розкрито в [апаратному preflight](docs/hardware/HWCHECK.md) та [аудиті upstream-інструментів](docs/hardware/UPSTREAM-TOOLING.md). [ADR 0004](docs/decisions/0004-nix-guix-backend-strategy.md) фіксує ратифіковане рішення про backend: перший — GNU Guix, Nix відкладено. Напрямок frontend-а «спершу обладнання» запропоновано в [ADR 0006](docs/decisions/0006-hardware-first-installer-frontend.md); його теж ще не ратифіковано. Поточна оцінка Calamares 3.4.2 — у [docs/CALAMARES-FEASIBILITY.md](docs/CALAMARES-FEASIBILITY.md).

Канонічні issue та документи для кожної теми рішень перелічено в [docs/DECISIONS.md](docs/DECISIONS.md). Загальна картина шарів системи — у [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Технології

| Компонент | Відповідальність |
| --- | --- |
| GNU Guix System | Обраний backend першого релізу: декларативна конфігурація системи й керування пакетами |
| Nix / NixOS | Відкладений backend; лише дослідження, не входить у перший preview-образ |
| Frontend інсталятора | В оцінці; Calamares — один із кандидатів, не обрана залежність |
| Адаптер WSM backend | Власна інтеграція між frontend-ом і обраним системним backend-ом |
| Nonguix (опційно) | Окремо обрані nonfree firmware, драйвери чи інші пакети, коли вони потрібні |
| QEMU | Безпечне тестування у віртуальній машині перед встановленням на фізичне обладнання |

WSM Desktop не є форком GNU Guix, Nonguix чи Calamares. Ми прагнемо повторно використовувати upstream-проєкти й повертати виправлення в upstream, коли це практично доцільно.

## Принципи

1. **Придатність до використання за замовчуванням.** Мета — зручна десктопна операційна система, а не демонстрація лише з командного рядка.
2. **Спершу обладнання.** Сумісність є першорядною системною проблемою. WSM інвентаризує конкретне обладнання та комбінації, фіксує докази для кожного пристрою й функції та чесно повідомляє про невідоме замість того, щоб рекламувати непідтверджену сумісність.
3. **Повторне використання upstream.** Надавати перевагу підтримуваним upstream-ядрам, драйверам, firmware, інструментам, пакетам і довіреним артефактам збірки. Не перебудовувати й не переписувати те, що вже добре працює. Збирати, патчити чи форкати лише тоді, коли цього вимагає вимірювана потреба сумісності чи інтеграції; загальні виправлення повертати в upstream.
4. **Відтворюваність за задумом.** Фіксувати ревізії каналів і джерел для релізних збірок, записувати вхідні дані збірки й робити конфігурацію системи придатною до перегляду.
5. **Спершу вільне програмне забезпечення.** Профіль за замовчуванням не повинен потребувати Nonguix чи nonfree компонентів.
6. **Явні рішення щодо сумісності.** Опційні nonfree компоненти мають бути чітко ідентифіковані, обґрунтовані апаратними потребами й обрані свідомо.
7. **Жодної прихованої довіри.** Перевіряти походження джерел, ліцензії, підписи та довіру до підстановок. Ніколи не додавати binary cache чи ключ підпису непомітно.
8. **Безпечна відмова.** Інсталятор повинен перевірити апаратний звіт і план цілі до запису на диски. Невідомі результати мають бути пояснені; небезпечні або неможливі шляхи встановлення повинні зупинятися до змін на диску.
9. **Повага до upstream.** Зберігати upstream-повідомлення, ліцензії, торгові марки, процеси безпеки й правила спільнот.

## Концепція встановлення

Цільовий потік встановлення:

```text
Live-середовище
    |
    v
Обраний frontend інсталятора WSM (ще не обрано)
    |
    +--> власні сторінки frontend-а для підтриманих задач
    |
    +--> конфігурація та preflight, специфічні для WSM
              |
              v
       Адаптер WSM backend (wsm_install/backend_guix.py)
              |
              +--> шлях розгортання GNU Guix (обраний, ADR 0004)
              |
              +--> шлях розгортання Nix/NixOS (відкладено, не реалізовано)
              |
              v
       встановлена система WSM Desktop
```

Це проєктна ціль, а не працюючий інсталятор. Адаптер генерує декларацію `operating-system` з підтвердженого плану й повертає argv з allow-list; його запуск ще не реалізовано. Шлях Nix відкладено, а не вилучено, і жодне встановлення не може мати два backend-и.

### Власність над backend-ом

Кожна встановлена система WSM повинна мати рівно один backend, відповідальний за конфігурацію та активацію системи. Шляхи Nix/NixOS і Guix є окремими й не повинні обидва намагатися керувати тим самим кореневим файловим середовищем, bootloader-ом чи менеджером служб.

Для **Guix backend-а** згенерована конфігурація Guix володіє цільовими файловими системами, обліковими записами користувачів, службами та bootloader-ом. Не можна дозволяти стандартній задачі bootloader-а в Calamares і `guix system init` одночасно встановлювати чи налаштовувати bootloader. Якщо Calamares обрано, його загальний крок створення користувача не можна вважати заміною декларативного `user-account` у Guix.

Nix/NixOS backend потребує власного проєкту розгортання; він не реалізується повторним використанням команд Guix.

## Профілі

Проєкт має намір надати два чітко розділені варіанти програмної політики:

- **WSM Free** — лише компоненти, що відповідають політиці вільного програмного забезпечення проєкту.
- **WSM Compatibility** — явно обрані компоненти поза цією політикою, з розкриттям їхніх ліцензій і умов розповсюдження.

Це політичні позначки WSM, а не твердження, що обидва профілі вже реалізовані в Guix. Їхні джерела пакетів і точна поведінка мають визначатися окремо. На шляху Guix Nonguix може розглядатися як опційний незалежний канал; він не схвалений проєктом GNU Guix.

## Структура репозиторію

```text
channels/          приклади входів Guix-каналів і пояснення до них
channels.lock.scm  автентифікований вільний snapshot каналу для релізу
docs/              архітектура, рішення, етика та настанови з розробки
installer/         конфігурація Calamares та проєкт інтеграції WSM
systems/           приклади конфігурацій Guix System
tests/             тести власних інструментів проєкту
ui/                UI-система «Вишня»: ядро на Free Pascal, шрифт, еталонні кадри, образ QEMU
wsm/               майбутні модулі Guix-каналу проєкту
```

Каталоги отримають реалізацію в міру завершення відповідних проєктних рішень і тестів.

## Upstream-документація

Офіційні посилання на Guix, Calamares і Nonguix, які використовує цей проєкт, — у [docs/UPSTREAMS.md](docs/UPSTREAMS.md).

## Розробка

Починайте з [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md). Початковий робочий процес — перевіряти й валідовувати конфігурацію Guix у віртуальній машині. Не тестуйте незавершений інсталятор на диску, дані якого вам потрібні.

## Поточний стан архітектури

Рішення про backend закрито. [ADR 0004](docs/decisions/0004-nix-guix-backend-strategy.md) ратифіковано 25.11.2026: GNU Guix System — перший і єдиний підтримуваний backend, що узгоджується з уже прийнятим [ADR 0001](docs/decisions/0001-guix-as-system-foundation.md). Експеримент із Nix збережено як дослідження, він поза критичним шляхом. [Issue #2](https://github.com/juv4uk/wsm-desktop/issues/2) відстежує архітектурне рішення Guix-first і відкладення Nix/NixOS; frontend інсталятора залишається окремою темою [#10](https://github.com/juv4uk/wsm-desktop/issues/10). Для першого preview авторитетним backend-ом є лише Guix. Майбутній Nix/NixOS backend потребуватиме окремого ADR, власного незалежного шляху розгортання й окремих доказів; проєкт не об'єднує сховища пакетів та механізми активації.

## Ліцензування та ідентичність проєкту

Оригінальна робота, створена для WSM Desktop і належна авторам проєкту, поширюється під [ВОЛЬНІСТЮ](LICENSE); розгорнутий опис меж і процедур: [docs/LICENSING.md](docs/LICENSING.md) та [VOLNOST-POLICY.md](https://github.com/juv4uk/ecosystem/blob/master/docs/policy/VOLNOST-AND-AUTHORSHIP.md).

GNU Guix, Calamares, Nonguix, Linux, драйвери, firmware, сторонні пакети, шрифти, іконки й інші зовнішні компоненти зберігають свої ліцензії та notices. ВОЛЬНІСТЬ не перелiцензовує їх.

Її переваги — коротка людяна мова, свобода вивчення/зміни/творення, взаємність, рівність автора й отримувача, свобода наступників і прагнення не створювати залежність. Це етичний задум, а не гарантія додаткових правових положень про патенти, copyleft, гарантії, відповідальність або сумісність.


Уся робота, створена для WSM Desktop у цьому репозиторії (код, конфігурації, тести й документація), поширюється під ліцензією **ВОЛЬНІСТЬ**. Див. [LICENSE](LICENSE) і [docs/LICENSING.md](docs/LICENSING.md).

Сторонні компоненти — GNU Guix, Calamares, Nonguix, Linux, драйвери, firmware — зберігають власні ліцензії. Ця ліцензія їх не змінює і не переліцензовує.

---

**Стадія проєкту:** pre-alpha / інтеграція GNU Guix System. Опубліковано три
pre-release: `0.1.0-rc1` (Hardware Preview), `0.1.0-rc2` (live ISO) і `0.1.0-rc3`
(три інсталятори). `0.1.0-rc4` описано в [RELEASE-INFO.json](RELEASE-INFO.json) і
[RELEASE-NOTES.md](RELEASE-NOTES.md), але **не опубліковано**: метадані релізу
існують раніше за сам реліз.

**Поточна гарантія:** підтримки виробничого встановлення немає; підтримуваного інсталяційного ISO немає; перевіреного переліку обладнання немає.

Англійський переклад цього документа: [README.en.md](README.en.md). Канонічною є українська версія.

## Ліцензія та походження

Наш підтверджений оригінальний авторський внесок — під **ВОЛЬНІСТЮ** ([LICENSE](LICENSE)). Чужий код, upstream, форки, vendor, submodule, залежності, тексти, дані, моделі, ваги та медіа лишаються під своїми ліцензіями, attribution і NOTICE. Кореневий LICENSE не перелицензовує автоматично все дерево.

Переваги ВОЛЬНОСТІ за задумом: вільне користування, вивчення, зміна та творення нового; взаємність волі; рівність автора й користувача; недопущення влади над наступником; прагнення до більшої свободи й меншої залежності; короткий людський текст. Це цінності, не окремі юридичні гарантії.

Не називай ВОЛЬНІСТЬ MIT/GPL/Apache, copyleft, public domain, OSI-approved або стандартним SPDX ID. Не домислюй patent grant, warranties, liability, termination, sublicensing, source disclosure, share-alike чи галузеві заборони. Не застосовуй нератифіковані VEPL/HFL-чернетки. Не змінюй LICENSE/VOLNOST.md без прямого рішення власника.

Див. docs/LICENSING.md, REUSE.toml та LICENSES/: LicenseRef-Volnist застосовувати лише до власних файлів, сторонні package/driver/firmware/SDK та upstream матеріали зберігають свої умови.

Повний алгоритм, переваги та межі: [політика ВОЛЬНОСТІ та авторства](https://github.com/juv4uk/ecosystem/blob/master/docs/policy/VOLNOST-AND-AUTHORSHIP.md).
