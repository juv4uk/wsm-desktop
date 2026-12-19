# WSM Desktop RC4 - попередн╕й перегляд ╕нсталятора

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

- Верс╕я: `0.1.0-rc4` (`RELEASE-INFO.json`)
- Дата: 2026-11-26
- Статус: **попередн╕й випуск / попередн╕й перегляд вих╕дного коду; APPLY ╕нсталятора вимкнено**
- Вих╕дний ком╕т: точний SHA та хеш╕ артефакт╕в записуються в `release-manifest.json`

## Що зм╕нилося в╕д RC3

- Виправлено опис меж╕ прив╕ле╖в: root-агент лише перев╕ря╓ структуру плану й показу╓ попередн╕й перегляд; в╕н не запуска╓ ╕нсталяц╕йн╕ команди.
- Ус╕ запланован╕ кроки мають статус `not-run`; APPLY вимкнено в ус╕х точках входу ╕нсталятора.
- Верс╕ю кандидата, оч╕кувану назву вих╕дного арх╕ву та `RELEASE-INFO.json` узгоджено на RC4. Опубл╕кований RC3 та його артефакти не переписуються; цей PR не створю╓ й не публ╕ку╓ RC4.
- Розд╕лено статуси Free та Compatibility channel inputs: pin ╕ структурна пол╕тика сам╕ по соб╕ не доводять криптограф╕чну автентиф╕кац╕ю чи усп╕шну зб╕рку Compatibility-образу.

## ╢диний контракт ╕нсталятора: план ╕ preview

WSM ма╓ один сп╕льний контракт тип╕зованого плану й попереднього перегляду. Поточний minimal-live напрямок - CLI/TUI. Guided використову╓ той самий контракт; Calamares лиша╓ться deprioritized/reference-only, не обраним frontend ╕ не п╕дтвердженим шляхом ╕нсталяц╕╖. Жоден ╕з цих вход╕в не створю╓ окремий backend.

| Вх╕д | Що робить | Фактична межа |
| --- | --- | --- |
| `wsm-install --install` | Перев╕ря╓ план ╕ показу╓ його | Лише попередн╕й перегляд |
| `wsm-install --guided` | Покроково збира╓ дан╕ й показу╓ план | Лише попередн╕й перегляд |
| `wsm-install --tui` | Да╓ текстову нав╕гац╕ю та попередн╕й перегляд | Лише попередн╕й перегляд |
| Calamares `wsm_deploy` | Необраний reference adapter | Не входить до обраного minimal-live шляху; лише preview, не встановлення |

╤нтеграц╕я Calamares у цьому RC не ╓ окремим системним backend-ом, не входить до обраного м╕н╕мального live-шляху й не ратиф╕ку╓ Calamares як frontend продукту. Поточна позиц╕я заф╕ксована в [CALAMARES-FEASIBILITY.md](docs/CALAMARES-FEASIBILITY.md) та [ре╓стр╕ р╕шень](docs/DECISIONS.md).

**Межа прив╕ле╖в.** Неприв╕лейована частина форму╓ план. `wsm-install-agent` перев╕ря╓ його структуру та переда╓ сп╕льному виконавцю попереднього перегляду. Список `ALLOWED_PROGRAMS` використову╓ться лише для перев╕рки форми команд у план╕ - це не дозв╕л на ╖х запуск. Агент не запуска╓ `partprobe`, `mkfs`, `mount`, `guix` або ╕нш╕ ╕нсталяц╕йн╕ команди, не зм╕ню╓ розд╕ли й не розгорта╓ систему. `dry_run=false` в╕дхиля╓ться.

**Статус кожного кроку.** Ус╕ запланован╕ кроки повертаються як `not-run` ╕з поясненням, що команда не виконувалась. Це не `pass`, не доказ готовност╕ диска й не усп╕шна ╕нсталяц╕я. Див. [канон╕чний контракт виконавця](docs/EXECUTOR.md).

**Журнал ╕ в╕дновлення.** Засоби в╕дновлення можуть читати явно переданий журнал ╕ пояснювати його записи. Оск╕льки цей RC не зм╕ню╓ диск, в╕н не створю╓ доказу реального форматування чи монтування, не п╕дтверджу╓ встановлення та не об╕ця╓ автоматичного в╕дкату. Меж╕ в╕дновлення описано в [RECOVERY.md](docs/RECOVERY.md).

**Попередня перев╕рка середовища.** Вона анал╕зу╓ наявн╕сть потр╕бних ╕нструмент╕в ╕ вх╕дних даних до будь-якого майбутнього APPLY. У режим╕ попереднього перегляду це не да╓ п╕дстав запускати команди запису на диск.

## Канали, походження та л╕ценз╕╖

- `channels.lock.scm` - заф╕ксований наб╕р канал╕в Free Guix; св╕дчення автентиф╕кованого отримання заф╕ксован╕ в [#39](https://github.com/juv4uk/wsm-desktop/issues/39).
- `channels/compatibility.lock.scm` - окремий pin для Compatibility/Nonguix. Наявн╕сть pin ╕ проходження структурно╖ перев╕рки не доводять криптограф╕чно╖ автентиф╕кац╕╖: це ма╓ окремо п╕дтвердити Guix release gate на точному lock-файл╕.
- Наявн╕сть рецепта збирання або lock-файлу не доводить, що в╕дпов╕дний образ з╕брано, завантажено чи перев╕рено на ф╕зичному обладнанн╕.
- WSM Desktop використову╓ л╕ценз╕ю ВОЛЬНОСТ╤ (`LicenseRef-VOLNOSTI`). Л╕ценз╕╖ Guix, Calamares, Linux, драйвер╕в ╕ firmware залишаються власними; умови розповсюдження перев╕ряються окремо. Див. [LICENSING.md](docs/LICENSING.md).

## Попередн╕й ISO: фактичний стан перев╕рок

У [ре╓стр╕ перев╕рених артефакт╕в](docs/VERIFIED-ARTIFACTS.md) описано попередн╕й файл
`wsm-desktop-kde-hardened-20261125.iso` з рел╕зу `0.1.0-rc2-live-iso`. Для нього
п╕дтверджено зб╕г SHA-256 (`d1a000f8c465b496565b0f611ae6f65095086a8457c663f212ca5b17073fd7ef`),
розм╕р ╕ структуру ISO9660. Це перев╕рка ц╕л╕сност╕ та вм╕сту саме старого файла,
а не поточного RC4.

У тому ISO не знайдено маркер `WSM_LIVE_READY`; BIOS- ╕ UEFI-завантаження не
перев╕рялися. Образ також м╕стить стар╕ший `wsm-install`, без Guided/TUI/
`--check-env` та `wsm-install-agent`. Тому цей запис не доводить завантаження
образу, роботу ╕нсталятора або встановлення WSM. Маркер додано до поточних
вих╕дних live-проф╕л╕в, але новий ISO з цим виправленням ще потр╕бно з╕брати й
окремо перев╕рити в BIOS та UEFI.

## Окремий Compatibility ISO (`0.1.0-rc2-live-iso`)

Це не RC4 ╕ не частина поточного source-only candidates: рел╕з
`0.1.0-rc2-live-iso` лиша╓ться окремим треком для завантажувальних образ╕в.
26.11.2026 о 17:57 EET з╕брано `wsm-desktop-kde-compat-nvidia-20261126.iso`
(10382727168 байт, SHA-256
`19a1ca6fc1377fbfb878e1cf670fc521faf7ea0389579f3a6501d956b6df6da0`) ╕з
власним ядром `linux-wsm-gp107-7.3.5`: `customize-linux` + `localmodconfig`
з whitelist п╕д i5-6400 / H170-Gaming 3 / GTX 1050 Ti, 69 модул╕в зам╕сть 6519.
NVIDIA 580.178.04, `nouveau` у чорному списку, `nvidia-drm.modeset=1`,
firmware `nvidia/gp107` присутн╕ в ISO. QEMU з `accel=tcg` без KVM показав
маркери `WSM_LIVE_READY`, `This is the GNU system.` ╕ `wsm-kde login:`;
наявн╕сть п╕дтримки реально╖ GPU цим не доводиться - потр╕бен boot ╕з
Ventoy на ц╕льов╕й машин╕. Докладн╕ше - у git-╕стор╕╖ (`ISO-RELEASE.md`, прибрано разом ╕з конве╓ром старого ISO).

## Оновлення live ISO: консольний доступ (26.11.2026)

У в╕дпов╕дь на запит про пароль п╕дготовлено нов╕ образи з тими самими
проф╕лями, але з консольним доступом: лог╕н `wsm`, пароль `wsm`, користувач
у груп╕ `wheel`. Порожн╕й пароль лиша╓ться забороненим; SDDM auto-login у
Plasma не зм╕нено. Стар╕ опубл╕кован╕ ISO не перезаписуються - нов╕ файли
мають суф╕кс `-login` ╕ власн╕ контрольн╕ суми в `ISO-CHECKSUMS.sha256`:
`wsm-desktop-kde-hardened-20261126-login.iso` (8277964800 байт, SHA-256
`deec276886656b99c3f3f58e51d9fd3fc89baf814e38e5f6e9ddc704976b17f7`) ╕
`wsm-desktop-kde-compat-nvidia-20261126-login.iso` (10382725120 байт, SHA-256
`41486ff5c86db95c63a45c7fb1cf753e604eb97fef1f777093c4325a4edebd60`).
Обидва з╕брано 26.11.2026 о 22:45 ╕ 22:58 EET в╕дпов╕дно (`build_exit=0`).
QEMU TCG п╕дтвердив консольний вх╕д `wsm`/`wsm` ╕ `sudo -S id -u -> 0` в обох.
В╕льний `-login`-ISO публ╕ку╓ться частинами в GitHub Release; Compatibility
`-login`-ISO лиша╓ться локальним кандидатом ╕ коп╕╓ю на Ventoy до завершення
л╕ценз╕йно╖ перев╕рки NVIDIA binary payload (п.1.1(d) + `patchelf`), як ╕
попередн╕й compatibility-образ.

Зм╕на стосу╓ться лише обл╕кового запису live-користувача й вилучення
`man-db`/`manual-database` ╕з в╕льного проф╕лю (як у compatibility-проф╕л╕),
щоб зб╕рка не витрачала годину на непотр╕бну live-систем╕ базу man-стор╕нок.
Характеристики ядра, NVIDIA ╕ firmware лишаються незм╕нними.

## Що цей RC не доводить

- Нема╓ реального APPLY: не викону╓ться жодна операц╕я з розд╕лами, файловими системами, точками монтування, EFI чи завантажувачем.
- Нема╓ п╕дтверджено╖ ╕нсталяц╕╖ WSM у QEMU або на ф╕зичному ПК.
- Нема╓ твердження, що рецепти KDE desktop/live ╕з цього вих╕дного набору з╕бран╕ в перев╕рений WSM ISO.
- QEMU CI smoke, синтетичний ISO для перев╕рки тестового стенда та запуск read-only hardware collector у гостьов╕й систем╕ без диска не ╓ доказом повного завантаження WSM installer або встановлення системи.
- Нема╓ сертиф╕кац╕╖ сум╕сност╕ еталонного обладнання без окремого запису доказ╕в ╕з ф╕зичного обладнання.
- Нема╓ вим╕рювання продуктивност╕ на ф╕зичному обладнанн╕.

## Що зм╕нилося в╕д RC1 (арх╕в)
**Л╕ценз╕я.** Робота про╓кту перейшла з GPL-3.0-or-later (код) ╕ CC-BY-SA-4.0
(документац╕я) на власну л╕ценз╕ю **ВОЛЬНОСТ╤**. Це стосу╓ться RC2 ╕ дал╕.
Той, хто вже взяв RC1, отримав його п╕д GPL-3.0-or-later ╕ CC-BY-SA-4.0 - та
л╕ценз╕я не в╕дклика╓ться ╕ лиша╓ться чинною для тих артефакт╕в.

**Десктоп.** Додано `systems/desktop.scm` (KDE Plasma, SDDM як ╓диний
дисплейний менеджер, NetworkManager, звук, шрифти з кирилицею, укра╖нська
локаль) ╕ `systems/live.scm` з `scripts/build_iso.sh`. **Це рецепти, а не
образ:** жоден ╕з них не з╕брано, бо в середовищ╕ написання нема╓ Guix.
У рел╕з вони входять як вих╕дний текст ╕з явною позначкою "не перев╕рено".

**Захист рел╕зно╖ зб╕рки.** `build_release_bundle.py` в╕дмовля╓ться збирати
артефакт п╕д ╕менем, в╕дм╕нним в╕д канон╕чного: ╕накше `SHA256SUMS` посилався б
на файл, якого н╕хто не завантажу╓, ╕ перев╕рка контрольно╖ суми падала б тихо.

**Запоб╕жник проти обр╕заних файл╕в.** `tests/test_python_syntax.py` парсить
кожен `.py` у репозитор╕╖. За одну добу чотири pull request прийшли з файлом,
записаним наполовину; тепер це червона перев╕рка, а не зламаний рел╕зний
╕нструмент.

**Безпека.** Обмежено initramfs ╕ serial-вив╕д у CXL QEMU guest; додано
перев╕рку стану Guix-плану (`mountinfo`, digest); DisplayID parser вимкнено за
замовчуванням до п╕дтвердженого upstream-виправлення.

**Документац╕я.** ADR 0006 (hardware-first frontend) ╕ ре╓стр р╕шень;
досл╕дницьк╕ документи позначено як так╕, що не блокують рел╕з; мовна пол╕тика
заф╕ксована - укра╖нська канон╕чна, англ╕йська як `.en.md`.

## Що це ╓

Це read-only рел╕зний кандидат для збору апаратних доказ╕в на Linux-ПК. В╕н **не встановлю╓ WSM Desktop** ╕ не зм╕ню╓ систему поза явно вибраним output-каталогом. В╕н викону╓ чотири реч╕:

1. `wsm-hwcheck` 0.2.0 чита╓ локальн╕ `/sys` ╕ `/proc`; стандартно дода╓ runtime-д╕агностику з `/lib/modules/<kernel>/modules.*` ╕ ф╕ксованих команд лише для читання `journalctl -k -b --no-pager --output=cat --lines=4096` / `dmesg --color=never`. Якщо дан╕ недоступн╕ без прав, поле лиша╓ться `unknown` ╕ з'явля╓ться warning.
2. `wsm-install --preflight --dry-run` вал╕ду╓ цей зв╕т ╕ вида╓ **╓диний diagnostic-only** план першого preview з backend ID `guix-system`; CLI в╕дхиля╓ `nix` ╕ `nixos`, як╕ залишаються лише досл╕дницьким напрямом.
3. `scripts/wsm_hardware_check.py` перев╕ря╓ `plan_status`, `plan_mode`, `plan_readiness.confirmable=false`, зб╕г `backend.id`, digest-и, а також що `dry_run=true`, `mutations_authorized=false`, `backend_invoked=false`, `disk_access_performed=false`, п╕сля чого пише manifest ╕ `SHA256SUMS`. Команди в manifest збер╕гаються як argv-масиви з `<out>` зам╕сть абсолютних шлях╕в.
4. `channels.lock.scm` ф╕ксу╓ автентиф╕кован╕ метадан╕ в╕льного оф╕ц╕йного Guix-каналу. Для цього lock п╕дтверджено authenticated `guix pull` ╕ `time-machine ... describe`; зб╕рку або запуск VM ╕з цим самим lock у межах RC1 ще не п╕дтверджено.

Покрокова ╕нструкц╕я для реального зал╕за - у [docs/RELEASE-TESTING.md](docs/RELEASE-TESTING.md).

## Що можна перев╕рити на сво╓му ПК

- чи визнача╓ться ваша конф╕гурац╕я CPU/GPU/storage/network/input у зв╕т╕;
- чи не м╕стить зв╕т заборонених ╕дентиф╕катор╕в (serial, MAC, UUID, WWN, hostname, username, IP);
- чи вида╓ Guix безпечний diagnostic-only план ╕ чи CLI в╕дхиля╓ в╕дкладен╕ aliases `nix` та `nixos`;
- чи з'являються зрозум╕л╕ `blockers`/`warnings` зам╕сть тихого "усп╕ху";
- чи зб╕гаються checksums завантаженого tarball ╕з опубл╕кованими.

## Що прямо заборонено в цьому RC

- нема╓ завантажувального ISO/USB-╕нсталятора;
- нема╓ `guix system init`, `nixos-install`, форматування, монтування чи зм╕ни розд╕л╕в;
- нема╓ запису поза явним output-каталогом, зокрема в `/dev`, `/sys`, `/proc`, EFI або bootloader хоста;
- нема╓ виклик╕в Guix/Nix backend-у з метою розгортання;
- нема╓ мережевих запит╕в чи завантаження драйвер╕в/firmware;
- нема╓ Nonguix або nonfree firmware у `channels.lock.scm`;
- нема╓ другого п╕дтримуваного backend-а: [ADR 0004](docs/decisions/0004-nix-guix-backend-strategy.md) ратиф╕ковано 25.11.2026 для GNU Guix, а Nix/NixOS лиша╓ться досл╕дженням у [#55](https://github.com/juv4uk/wsm-desktop/issues/55).

## Channel lock

`channels.lock.scm` створено з ╕зольованого проф╕лю, де `guix pull` виконувався **без** `--disable-authentication`. Lock м╕стить `make-channel-introduction` ╕ ком╕т `4e5195be20d9b124df8a8bb69213412236e4668e`; докази - у [#39](https://github.com/juv4uk/wsm-desktop/issues/39). Це в╕льний наб╕р канал╕в: т╕льки оф╕ц╕йний Guix, без Nonguix ╕ додаткових ключ╕в чи substitute server╕в.

В╕дтворення:

```sh
guix time-machine -C channels.lock.scm -- describe -f channels
guix time-machine -C channels.lock.scm -- system build systems/minimal.scm
guix time-machine -C channels.lock.scm -- system vm --no-graphic systems/minimal.scm
```

Ран╕ший зн╕мок у [systems/README.md](systems/README.md) справд╕ було отримано з вимкненою автентиф╕кац╕╓ю як досл╕дницький checkout. Цей lock - окремий автентиф╕кований pull того самого ком╕ту в ╕зольованому проф╕л╕. `guix time-machine` може попереджати "channel is not trusted", бо локальний channels-файл не внесено до `trusted-channels.scm`; це не пов╕домлення про failing signature. `--disable-authentication` не використовувався, `time_machine_exit=0`.

Цей lock ╓ заф╕ксованим автентиф╕кованим channel input, але не доказом зб╕рки чи завантаження системи саме з нього. Команди вище наведено як спос╕б провести таку окрему перев╕рку; ╖хн╕ усп╕шн╕ результати не заявляються в цьому RC.

## П╕дтверджен╕ меж╕

Попередн╕й QEMU/TCG boot м╕н╕мального Guix System ╕з маркером `wsm-desktop login:` описано в [systems/README.md](systems/README.md), але в╕н походить з окремого shallow checkout, отриманого з вимкненою автентиф╕кац╕╓ю. Тому цей результат **не** зарахову╓ться як build/boot proof для `channels.lock.scm`. Щоб отримати такий доказ, потр╕бно окремо усп╕шно виконати `guix time-machine -C channels.lock.scm -- system build systems/minimal.scm` ╕ `guix time-machine -C channels.lock.scm -- system vm --no-graphic systems/minimal.scm`, зберегти точн╕ exit codes та логи. Повний GRUB `--full-boot` до ядра також не доведено, тому це **не** доказ завантаження з реального USB.

NixOS-експеримент для #55 ма╓ `nix_build_exit=0`. Окремий boot у QEMU/TCG д╕йшов до systemd-маркер╕в `Reached target Login Prompts` ╕ `Reached target Multi-User System`, але завершився `vm_exit=124` за timeout 420 ╕ не видав маркера `login:`. Логи й точн╕ exit codes публ╕куються окремо в [#55](https://github.com/juv4uk/wsm-desktop/issues/55); це не ╓ частиною об╕цянки цього RC.

## В╕дом╕ обмеження

- `wsm-hwcheck` 0.2.0 з╕ схемою зв╕ту 1.0.0 - inventory-only: в╕н не викону╓ функц╕ональних тест╕в ╕ не доводить ╕н╕ц╕ал╕зац╕ю firmware чи працездатн╕сть драйвера.
- `wsm-install` 0.1.0 завжди поверта╓ `diagnostic-only`; у нього нема╓ режиму apply або п╕дтвердження плану.
- `plan_readiness.confirmable=false` нав╕ть тод╕, коли список `blockers` порожн╕й: виб╕р ц╕льового диска завжди лиша╓ться за користувачем ╕ перев╕ря╓ться окремо.
- Зв╕т може м╕стити model/manufacturer пристро╖в. Це не секрети, але перед публ╕чним постом зроб╕ть окрему сан╕тизовану коп╕ю; на корпоративному ноут╕ чутлив╕ детал╕ варто над╕слати приватно.

## Як перев╕рити ц╕л╕сн╕сть

Метадан╕ рел╕зу (`RELEASE-INFO.json`) мають верс╕йовану схему [`schemas/release-info.schema.json`](schemas/release-info.schema.json): `make check-release-info` в╕дмовля╓ на нев╕дом╕й верс╕╖ схеми, на артефакт╕ з шляхом зам╕сть ╕мен╕ файлу ╕ на верс╕╖, яко╖ нема╓ в жодн╕й назв╕ артефакту.

Завантажте `wsm-desktop-0.1.0-rc1-source.tar.gz`, `SHA256SUMS` ╕ `release-manifest.json` з одного рел╕зу:

```sh
sha256sum -c SHA256SUMS
python3 -c 'import json; d=json.load(open("release-manifest.json")); n="wsm-desktop-0.1.0-rc1-source.tar.gz"; print(d["source_commit"], d["artifacts"][n]["sha256"])'
```

Tarball побудовано з `git archive HEAD | gzip -n -9` (`mtime=0`), тобто однаковий ком╕т да╓ однаков╕ байти. `release-manifest.json` м╕стить точний `source_commit` ╕ розм╕ри артефакт╕в.

## Зворотний зв'язок

Додайте до [#10](https://github.com/juv4uk/wsm-desktop/issues/10) або [#8](https://github.com/juv4uk/wsm-desktop/issues/8):

- верс╕ю/release ID з `manifest.json`;
- `overall` ╕ статус ╓диного Guix-плану;
- стислий human-readable summary з╕ stderr;
- модель пристрою/проблему, але **не** сир╕ serial/MAC/UUID/WWN.

Не надсилайте `report.json` публ╕чно без попередньо╖ перев╕рки: хоча v1 ма╓ redactions, публ╕чний зв╕т може розкрити модель обладнання або середовище. За потреби п╕дготуйте сан╕тизований фрагмент ╕ над╕шл╕ть його приватно.

Що саме перев╕рено в опубл╕кованих артефактах, чим ╕ з яким результатом - у [docs/VERIFIED-ARTIFACTS.md](docs/VERIFIED-ARTIFACTS.md). Артефакт, не згаданий там, вважа╓ться неперев╕реним.
