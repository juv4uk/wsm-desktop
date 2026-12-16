# WSM Desktop RC4 — попередній перегляд інсталятора

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **Архівна примітка (2026-12-16).** Нижче збережено історичний опис RC4
> (стан джерел на 2026-11-26), а не поточну архітектуру `main`. Після RC4
> напрям системи перейшов на FPC + Bazar. Старий Python installer/live
> runtime, Calamares та `systems/live-compat.scm` видаляються у
> [PR #1615](https://github.com/juv4uk/wsm-desktop/pull/1615); новий FPC UI
> поки має лише preview-функції, APPLY не реалізовано. Новий RC/tag чи
> release artifacts цією зміною не створюються. Історичні версії та їхні
> артефакти не переписуються.

- Версія: `0.1.0-rc4` (`RELEASE-INFO.json`)
- Дата: 2026-11-26
- Статус: **попередній випуск / попередній перегляд вихідного коду; APPLY інсталятора вимкнено**
- Вихідний коміт: точний SHA та хеші артефактів записуються в `release-manifest.json`

## Що змінилося від RC3

- Виправлено опис межі привілеїв: root-агент лише перевіряє структуру плану й показує попередній перегляд; він не запускає інсталяційні команди.
- Усі заплановані кроки мають статус `not-run`; APPLY вимкнено в усіх точках входу інсталятора.
- Версію кандидата, очікувану назву вихідного архіву та `RELEASE-INFO.json` узгоджено на RC4. Опублікований RC3 та його артефакти не переписуються; цей PR не створює й не публікує RC4.
- Розділено статуси Free та Compatibility channel inputs: pin і структурна політика самі по собі не доводять криптографічну автентифікацію чи успішну збірку Compatibility-образу.

## Єдиний контракт інсталятора: план і preview

WSM має один спільний контракт типізованого плану й попереднього перегляду. Поточний minimal-live напрямок — CLI/TUI. Guided використовує той самий контракт; Calamares лишається deprioritized/reference-only, не обраним frontend і не підтвердженим шляхом інсталяції. Жоден із цих входів не створює окремий backend.

| Вхід | Що робить | Фактична межа |
| --- | --- | --- |
| `wsm-install --install` | Перевіряє план і показує його | Лише попередній перегляд |
| `wsm-install --guided` | Покроково збирає дані й показує план | Лише попередній перегляд |
| `wsm-install --tui` | Дає текстову навігацію та попередній перегляд | Лише попередній перегляд |
| Calamares `wsm_deploy` | Необраний reference adapter | Не входить до обраного minimal-live шляху; лише preview, не встановлення |

Інтеграція Calamares у цьому RC не є окремим системним backend-ом, не входить до обраного мінімального live-шляху й не ратифікує Calamares як frontend продукту. Поточна позиція зафіксована в [CALAMARES-FEASIBILITY.md](docs/CALAMARES-FEASIBILITY.md) та [реєстрі рішень](docs/DECISIONS.md).

**Межа привілеїв.** Непривілейована частина формує план. `wsm-install-agent` перевіряє його структуру та передає спільному виконавцю попереднього перегляду. Список `ALLOWED_PROGRAMS` використовується лише для перевірки форми команд у плані — це не дозвіл на їх запуск. Агент не запускає `partprobe`, `mkfs`, `mount`, `guix` або інші інсталяційні команди, не змінює розділи й не розгортає систему. `dry_run=false` відхиляється.

**Статус кожного кроку.** Усі заплановані кроки повертаються як `not-run` із поясненням, що команда не виконувалась. Це не `pass`, не доказ готовності диска й не успішна інсталяція. Див. [канонічний контракт виконавця](docs/EXECUTOR.md).

**Журнал і відновлення.** Засоби відновлення можуть читати явно переданий журнал і пояснювати його записи. Оскільки цей RC не змінює диск, він не створює доказу реального форматування чи монтування, не підтверджує встановлення та не обіцяє автоматичного відкату. Межі відновлення описано в [RECOVERY.md](docs/RECOVERY.md).

**Попередня перевірка середовища.** Вона аналізує наявність потрібних інструментів і вхідних даних до будь-якого майбутнього APPLY. У режимі попереднього перегляду це не дає підстав запускати команди запису на диск.

## Канали, походження та ліцензії

- `channels.lock.scm` — зафіксований набір каналів Free Guix; свідчення автентифікованого отримання зафіксовані в [#39](https://github.com/juv4uk/wsm-desktop/issues/39).
- `channels/compatibility.lock.scm` — окремий pin для Compatibility/Nonguix. Наявність pin і проходження структурної перевірки не доводять криптографічної автентифікації: це має окремо підтвердити Guix release gate на точному lock-файлі.
- Наявність рецепта збирання або lock-файлу не доводить, що відповідний образ зібрано, завантажено чи перевірено на фізичному обладнанні.
- WSM Desktop використовує ліцензію ВОЛЬНОСТІ (`LicenseRef-VOLNOSTI`). Ліцензії Guix, Calamares, Linux, драйверів і firmware залишаються власними; умови розповсюдження перевіряються окремо. Див. [LICENSING.md](docs/LICENSING.md).

## Попередній ISO: фактичний стан перевірок

У [реєстрі перевірених артефактів](docs/VERIFIED-ARTIFACTS.md) описано попередній файл
`wsm-desktop-kde-hardened-20261125.iso` з релізу `0.1.0-rc2-live-iso`. Для нього
підтверджено збіг SHA-256 (`d1a000f8c465b496565b0f611ae6f65095086a8457c663f212ca5b17073fd7ef`),
розмір і структуру ISO9660. Це перевірка цілісності та вмісту саме старого файла,
а не поточного RC4.

У тому ISO не знайдено маркер `WSM_LIVE_READY`; BIOS- і UEFI-завантаження не
перевірялися. Образ також містить старіший `wsm-install`, без Guided/TUI/
`--check-env` та `wsm-install-agent`. Тому цей запис не доводить завантаження
образу, роботу інсталятора або встановлення WSM. Маркер додано до поточних
вихідних live-профілів, але новий ISO з цим виправленням ще потрібно зібрати й
окремо перевірити в BIOS та UEFI.

## Окремий Compatibility ISO (`0.1.0-rc2-live-iso`)

Це не RC4 і не частина поточного source-only candidates: реліз
`0.1.0-rc2-live-iso` лишається окремим треком для завантажувальних образів.
26.11.2026 о 17:57 EET зібрано `wsm-desktop-kde-compat-nvidia-20261126.iso`
(10382727168 байт, SHA-256
`19a1ca6fc1377fbfb878e1cf670fc521faf7ea0389579f3a6501d956b6df6da0`) із
власним ядром `linux-wsm-gp107-7.3.5`: `customize-linux` + `localmodconfig`
з whitelist під i5-6400 / H170-Gaming 3 / GTX 1050 Ti, 69 модулів замість 6519.
NVIDIA 580.178.04, `nouveau` у чорному списку, `nvidia-drm.modeset=1`,
firmware `nvidia/gp107` присутні в ISO. QEMU з `accel=tcg` без KVM показав
маркери `WSM_LIVE_READY`, `This is the GNU system.` і `wsm-kde login:`;
наявність підтримки реальної GPU цим не доводиться — потрібен boot із
Ventoy на цільовій машині. Докладніше — у git-історії (`ISO-RELEASE.md`, прибрано разом із конвеєром старого ISO).

## Оновлення live ISO: консольний доступ (26.11.2026)

У відповідь на запит про пароль підготовлено нові образи з тими самими
профілями, але з консольним доступом: логін `wsm`, пароль `wsm`, користувач
у групі `wheel`. Порожній пароль лишається забороненим; SDDM auto-login у
Plasma не змінено. Старі опубліковані ISO не перезаписуються — нові файли
мають суфікс `-login` і власні контрольні суми в `ISO-CHECKSUMS.sha256`:
`wsm-desktop-kde-hardened-20261126-login.iso` (8277964800 байт, SHA-256
`deec276886656b99c3f3f58e51d9fd3fc89baf814e38e5f6e9ddc704976b17f7`) і
`wsm-desktop-kde-compat-nvidia-20261126-login.iso` (10382725120 байт, SHA-256
`41486ff5c86db95c63a45c7fb1cf753e604eb97fef1f777093c4325a4edebd60`).
Обидва зібрано 26.11.2026 о 22:45 і 22:58 EET відповідно (`build_exit=0`).
QEMU TCG підтвердив консольний вхід `wsm`/`wsm` і `sudo -S id -u -> 0` в обох.
Вільний `-login`-ISO публікується частинами в GitHub Release; Compatibility
`-login`-ISO лишається локальним кандидатом і копією на Ventoy до завершення
ліцензійної перевірки NVIDIA binary payload (§1.1(d) + `patchelf`), як і
попередній compatibility-образ.

Зміна стосується лише облікового запису live-користувача й вилучення
`man-db`/`manual-database` із вільного профілю (як у compatibility-профілі),
щоб збірка не витрачала годину на непотрібну live-системі базу man-сторінок.
Характеристики ядра, NVIDIA і firmware лишаються незмінними.

## Що цей RC не доводить

- Немає реального APPLY: не виконується жодна операція з розділами, файловими системами, точками монтування, EFI чи завантажувачем.
- Немає підтвердженої інсталяції WSM у QEMU або на фізичному ПК.
- Немає твердження, що рецепти KDE desktop/live із цього вихідного набору зібрані в перевірений WSM ISO.
- QEMU CI smoke, синтетичний ISO для перевірки тестового стенда та запуск read-only hardware collector у гостьовій системі без диска не є доказом повного завантаження WSM installer або встановлення системи.
- Немає сертифікації сумісності еталонного обладнання без окремого запису доказів із фізичного обладнання.
- Немає вимірювання продуктивності на фізичному обладнанні.

## Що змінилося від RC1 (архів)
**Ліцензія.** Робота проєкту перейшла з GPL-3.0-or-later (код) і CC-BY-SA-4.0
(документація) на власну ліцензію **ВОЛЬНОСТІ**. Це стосується RC2 і далі.
Той, хто вже взяв RC1, отримав його під GPL-3.0-or-later і CC-BY-SA-4.0 — та
ліцензія не відкликається і лишається чинною для тих артефактів.

**Десктоп.** Додано `systems/desktop.scm` (KDE Plasma, SDDM як єдиний
дисплейний менеджер, NetworkManager, звук, шрифти з кирилицею, українська
локаль) і `systems/live.scm` з `scripts/build_iso.sh`. **Це рецепти, а не
образ:** жоден із них не зібрано, бо в середовищі написання немає Guix.
У реліз вони входять як вихідний текст із явною позначкою «не перевірено».

**Захист релізної збірки.** `build_release_bundle.py` відмовляється збирати
артефакт під іменем, відмінним від канонічного: інакше `SHA256SUMS` посилався б
на файл, якого ніхто не завантажує, і перевірка контрольної суми падала б тихо.

**Запобіжник проти обрізаних файлів.** `tests/test_python_syntax.py` парсить
кожен `.py` у репозиторії. За одну добу чотири pull request прийшли з файлом,
записаним наполовину; тепер це червона перевірка, а не зламаний релізний
інструмент.

**Безпека.** Обмежено initramfs і serial-вивід у CXL QEMU guest; додано
перевірку стану Guix-плану (`mountinfo`, digest); DisplayID parser вимкнено за
замовчуванням до підтвердженого upstream-виправлення.

**Документація.** ADR 0006 (hardware-first frontend) і реєстр рішень;
дослідницькі документи позначено як такі, що не блокують реліз; мовна політика
зафіксована — українська канонічна, англійська як `.en.md`.

## Що це є

Це read-only релізний кандидат для збору апаратних доказів на Linux-ПК. Він **не встановлює WSM Desktop** і не змінює систему поза явно вибраним output-каталогом. Він виконує чотири речі:

1. `wsm-hwcheck` 0.2.0 читає локальні `/sys` і `/proc`; стандартно додає runtime-діагностику з `/lib/modules/<kernel>/modules.*` і фіксованих команд лише для читання `journalctl -k -b --no-pager --output=cat --lines=4096` / `dmesg --color=never`. Якщо дані недоступні без прав, поле лишається `unknown` і з'являється warning.
2. `wsm-install --preflight --dry-run` валідує цей звіт і видає **єдиний diagnostic-only** план першого preview з backend ID `guix-system`; CLI відхиляє `nix` і `nixos`, які залишаються лише дослідницьким напрямом.
3. `scripts/wsm_hardware_check.py` перевіряє `plan_status`, `plan_mode`, `plan_readiness.confirmable=false`, збіг `backend.id`, digest-и, а також що `dry_run=true`, `mutations_authorized=false`, `backend_invoked=false`, `disk_access_performed=false`, після чого пише manifest і `SHA256SUMS`. Команди в manifest зберігаються як argv-масиви з `<out>` замість абсолютних шляхів.
4. `channels.lock.scm` фіксує автентифіковані метадані вільного офіційного Guix-каналу. Для цього lock підтверджено authenticated `guix pull` і `time-machine ... describe`; збірку або запуск VM із цим самим lock у межах RC1 ще не підтверджено.

Покрокова інструкція для реального заліза — у [docs/RELEASE-TESTING.md](docs/RELEASE-TESTING.md).

## Що можна перевірити на своєму ПК

- чи визначається ваша конфігурація CPU/GPU/storage/network/input у звіті;
- чи не містить звіт заборонених ідентифікаторів (serial, MAC, UUID, WWN, hostname, username, IP);
- чи видає Guix безпечний diagnostic-only план і чи CLI відхиляє відкладені aliases `nix` та `nixos`;
- чи з'являються зрозумілі `blockers`/`warnings` замість тихого «успіху»;
- чи збігаються checksums завантаженого tarball із опублікованими.

## Що прямо заборонено в цьому RC

- немає завантажувального ISO/USB-інсталятора;
- немає `guix system init`, `nixos-install`, форматування, монтування чи зміни розділів;
- немає запису поза явним output-каталогом, зокрема в `/dev`, `/sys`, `/proc`, EFI або bootloader хоста;
- немає викликів Guix/Nix backend-у з метою розгортання;
- немає мережевих запитів чи завантаження драйверів/firmware;
- немає Nonguix або nonfree firmware у `channels.lock.scm`;
- немає другого підтримуваного backend-а: [ADR 0004](docs/decisions/0004-nix-guix-backend-strategy.md) ратифіковано 25.11.2026 для GNU Guix, а Nix/NixOS лишається дослідженням у [#55](https://github.com/juv4uk/wsm-desktop/issues/55).

## Channel lock

`channels.lock.scm` створено з ізольованого профілю, де `guix pull` виконувався **без** `--disable-authentication`. Lock містить `make-channel-introduction` і коміт `4e5195be20d9b124df8a8bb69213412236e4668e`; докази — у [#39](https://github.com/juv4uk/wsm-desktop/issues/39). Це вільний набір каналів: тільки офіційний Guix, без Nonguix і додаткових ключів чи substitute serverів.

Відтворення:

```sh
guix time-machine -C channels.lock.scm -- describe -f channels
guix time-machine -C channels.lock.scm -- system build systems/minimal.scm
guix time-machine -C channels.lock.scm -- system vm --no-graphic systems/minimal.scm
```

Раніший знімок у [systems/README.md](systems/README.md) справді було отримано з вимкненою автентифікацією як дослідницький checkout. Цей lock — окремий автентифікований pull того самого коміту в ізольованому профілі. `guix time-machine` може попереджати «channel is not trusted», бо локальний channels-файл не внесено до `trusted-channels.scm`; це не повідомлення про failing signature. `--disable-authentication` не використовувався, `time_machine_exit=0`.

Цей lock є зафіксованим автентифікованим channel input, але не доказом збірки чи завантаження системи саме з нього. Команди вище наведено як спосіб провести таку окрему перевірку; їхні успішні результати не заявляються в цьому RC.

## Підтверджені межі

Попередній QEMU/TCG boot мінімального Guix System із маркером `wsm-desktop login:` описано в [systems/README.md](systems/README.md), але він походить з окремого shallow checkout, отриманого з вимкненою автентифікацією. Тому цей результат **не** зараховується як build/boot proof для `channels.lock.scm`. Щоб отримати такий доказ, потрібно окремо успішно виконати `guix time-machine -C channels.lock.scm -- system build systems/minimal.scm` і `guix time-machine -C channels.lock.scm -- system vm --no-graphic systems/minimal.scm`, зберегти точні exit codes та логи. Повний GRUB `--full-boot` до ядра також не доведено, тому це **не** доказ завантаження з реального USB.

NixOS-експеримент для #55 має `nix_build_exit=0`. Окремий boot у QEMU/TCG дійшов до systemd-маркерів `Reached target Login Prompts` і `Reached target Multi-User System`, але завершився `vm_exit=124` за timeout 420 і не видав маркера `login:`. Логи й точні exit codes публікуються окремо в [#55](https://github.com/juv4uk/wsm-desktop/issues/55); це не є частиною обіцянки цього RC.

## Відомі обмеження

- `wsm-hwcheck` 0.2.0 зі схемою звіту 1.0.0 — inventory-only: він не виконує функціональних тестів і не доводить ініціалізацію firmware чи працездатність драйвера.
- `wsm-install` 0.1.0 завжди повертає `diagnostic-only`; у нього немає режиму apply або підтвердження плану.
- `plan_readiness.confirmable=false` навіть тоді, коли список `blockers` порожній: вибір цільового диска завжди лишається за користувачем і перевіряється окремо.
- Звіт може містити model/manufacturer пристроїв. Це не секрети, але перед публічним постом зробіть окрему санітизовану копію; на корпоративному ноуті чутливі деталі варто надіслати приватно.

## Як перевірити цілісність

Метадані релізу (`RELEASE-INFO.json`) мають версійовану схему [`schemas/release-info.schema.json`](schemas/release-info.schema.json): `make check-release-info` відмовляє на невідомій версії схеми, на артефакті з шляхом замість імені файлу і на версії, якої немає в жодній назві артефакту.

Завантажте `wsm-desktop-0.1.0-rc1-source.tar.gz`, `SHA256SUMS` і `release-manifest.json` з одного релізу:

```sh
sha256sum -c SHA256SUMS
python3 -c 'import json; d=json.load(open("release-manifest.json")); n="wsm-desktop-0.1.0-rc1-source.tar.gz"; print(d["source_commit"], d["artifacts"][n]["sha256"])'
```

Tarball побудовано з `git archive HEAD | gzip -n -9` (`mtime=0`), тобто однаковий коміт дає однакові байти. `release-manifest.json` містить точний `source_commit` і розміри артефактів.

## Зворотний зв'язок

Додайте до [#10](https://github.com/juv4uk/wsm-desktop/issues/10) або [#8](https://github.com/juv4uk/wsm-desktop/issues/8):

- версію/release ID з `manifest.json`;
- `overall` і статус єдиного Guix-плану;
- стислий human-readable summary зі stderr;
- модель пристрою/проблему, але **не** сирі serial/MAC/UUID/WWN.

Не надсилайте `report.json` публічно без попередньої перевірки: хоча v1 має redactions, публічний звіт може розкрити модель обладнання або середовище. За потреби підготуйте санітизований фрагмент і надішліть його приватно.

Що саме перевірено в опублікованих артефактах, чим і з яким результатом — у [docs/VERIFIED-ARTIFACTS.md](docs/VERIFIED-ARTIFACTS.md). Артефакт, не згаданий там, вважається неперевіреним.
