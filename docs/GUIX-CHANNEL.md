# Канал GNU Guix WSM

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **АРХ╤В / LEGACY - стан 2026-12-17.** Цей документ опису╓ попередню Guix System/Linux-libre та Python/Calamares ╕нсталяц╕йну л╕н╕ю. Вона не ╓ активною ОС, build backend, package manager, runtime або required CI. Наведен╕ команди, конф╕гурац╕╖ та acceptance-критер╕╖ збережен╕ лише як ╕сторичн╕ докази й provenance; не виконувати ╖х як поточн╕ ╕нструкц╕╖ та не в╕дновлювати старий шлях.
>
> **Поточна реальн╕сть:** активна система - FPC UEFI kernel + UI "Вишня" + Bazar + WASM/WASI. ╤нсталятор доступний лише як FPC GUI preview без повного production lifecycle ╕ без ф╕зичного APPLY. Див. [INSTALLER-UI.md](INSTALLER-UI.md), [FPC-ONLY-BUILD.md](FPC-ONLY-BUILD.md) та [ROADMAP.md](ROADMAP.md).

- Канон╕чне завдання: [#534](https://github.com/juv4uk/wsm-desktop/issues/534).
- Субститути для пакет╕в каналу: [SUBSTITUTES.md](SUBSTITUTES.md) - статичний кеш без окремого хоста.
- Сп╕льне виконання через WASI: [WASI.md](WASI.md).
- Перший hardware target: [H170 firmware matrix](hardware/H170-FIRMWARE-MATRIX.md), [Free manifest](../drivers/profiles/h170-free.json), [Compatibility manifest](../drivers/profiles/h170-compatibility.json).
- Стан документа: channel skeleton; криптограф╕чний trust bootstrap ще не виконано.

## Призначення

`juv4uk/wsm-desktop` ╓ джерелом WSM-owned Guix-модул╕в. Це звичайний GNU Guix channel, а не форк Guix ╕ не другий package manager. Upstream-пакети залишаються в оф╕ц╕йному Guix/Nonguix; WSM дода╓ лише власн╕ ╕нтеграц╕╖, серв╕си, package definitions та проф╕л╕, для яких ╓ конкретна потреба.

Кореневий [`.guix-channel`](../.guix-channel) оголошу╓ формат метаданих каналу v0 ╕ його canonical URL. Модул╕ вже мають правильний кореневий namespace:

| Scheme module | Файл | Стан |
|---|---|---|
| `(wsm systems performance)` | `wsm/systems/performance.scm` | source-tree evaluation на pinned Guix; authenticated channel lookup потребу╓ окремого Phase B bootstrap |
| `(wsm packages wsm)` | `wsm/packages/wsm.scm` | package metadata використову╓ сп╕льний авторський об'╓кт `wsm-license` (`LicenseRef-VOLNOSTI`, `file://LICENSE`); рецепт усп╕шно з╕брано системним Guix 1.5.0 2026-11-28 (EET), channel lookup/authentication - окремий Phase B |
| `(wsm packages fpc-trunk)` | `wsm/packages/fpc-trunk.scm` | нативний Free Pascal 3.3.1 (trunk), п╕н `fpc/source@9f09d0a4...`: той самий комп╕лятор, яким збира╓ться образ "Вишн╕" (з╕браний ╕ перев╕рений там). Л╕ценз╕ю успадковано в╕д upstream `fpc`, не в╕д `wsm-license`. Оц╕ню╓ться в `tests/guix/source-module-evaluation.scm`; зб╕рка з автентиф╕кованого каналу не доведена |

| `(wsm packages vyshnia)` | `wsm/packages/vyshnia.scm` | UI-система "Вишня" ([ui/README.md](../ui/README.md)): `vyshnia-m0` (оболонка, ВОЛЬНОСТ╤) ╕ `vyshnia-fp` (IDE fp з нашими драйверами). Оц╕ню╓ться в `tests/guix/source-module-evaluation.scm` |
| `(wsm systems vyshnia)` | `wsm/systems/vyshnia.scm` | `vyshnia-os`: система Guix "Вишн╕" (linux-libre, оболонка як служба Shepherd, DHCP) |

Не переносити модул╕ з `wsm/` без необх╕дност╕: цей шлях уже в╕дпов╕да╓ Scheme namespace `(wsm ...)`. Файли `systems/*.scm` залишаються machine/release configurations, а не публ╕чним API channel namespace.

### "Вишня" з каналу

Образ "Вишн╕" збира╓ться з цього каналу, а не з окремих файл╕в. Каталог `ui/guix` м╕стить лише `vyshnia-os.scm`, обгортку на два рядки (`(use-modules (wsm systems vyshnia)) vyshnia-os`), щоб звичн╕ команди працювали, а ╓дине джерело правди лежало в `wsm/`.

П╕дключення з нашого репозитор╕ю (канал ще не автентиф╕кований, див. нижче, тому прапорець потр╕бен ╕ його наявн╕сть чесно означа╓, що перев╕рку п╕дпис╕в вимкнено):

```sh
guix time-machine -C channels/wsm.scm --disable-authentication -- \
  system image --image-type=qcow2 ui/guix/vyshnia-os.scm
```

Якщо канал уже в `~/.config/guix/channels.scm`, п╕сля `guix pull` у проф╕л╕ з'являються `vyshnia-m0` ╕ `vyshnia-fp`, а `(wsm systems vyshnia)` можна п╕дключити у власн╕й систем╕: `(use-modules (wsm systems vyshnia))` ╕ дал╕ `vyshnia-os` або власний `operating-system`, що бере пакети з `(wsm packages vyshnia)`.

Перев╕рено 2026-12-14 (Guix `4e5195be`, `--disable-authentication`, канал ╕з г╕лки на GitHub): `guix time-machine ... -- system build -d` да╓ пох╕дну `vyshnia-os`, а `build -e '(@ (wsm packages vyshnia) vyshnia-m0)'` збира╓ оболонку, ╕ ╖╖ `--selftest` проходить. Пох╕дна з каналу в╕др╕зня╓ться в╕д зб╕рки з дерева на `/mnt/c`: вм╕ст джерел той самий, р╕зн╕ лише б╕ти виконання файл╕в (0777 у Windows-том╕, 0644 у чекаут╕ каналу). Зб╕рка з каналу в╕дтворюван╕ша, тож образи для рел╕зу сл╕д робити з не╖, а не з `/mnt/c`. Зб╕рку повного образу з каналу ще не виконано.

### Нативний FPC 3.3.1 у канал╕

Системний Guix нада╓ FPC 3.2.2. Рецепт `fpc-trunk` потр╕бен, бо оболонка "Вишня" й IDE fp збираються з 3.3.1. Ран╕ше в канал╕ був ╕нший, неперев╕рений рецепт (з `fpc/build`), яким н╕хто не користувався; його зам╕нено рецептом, що з╕брано й перев╕рено в образ╕, щоб у канал╕ був один комп╕лятор. Локальний store м╕стить з╕браний `fpc-trunk-3.3.1`; це не доказ зб╕рки з автентиф╕кованого каналу, release readiness чи hardware acceptance.

### Чому канал ма╓ власний self-build

Стандартний збирач канал╕в Guix комп╕лю╓ **кожен** `.scm` п╕д коренем checkout ╕ оч╕ку╓, що файл оголошу╓ модуль, який в╕дпов╕да╓ його шляху. У WSM кор╕нь м╕стить конф╕гурац╕╖ без `define-module` (`channels.lock.scm`, `systems/*.scm`, `ci/cuirass/*.scm`), тому звичайний `guix pull` каналу пада╓ ще до комп╕ляц╕╖ пакет╕в: `no code for module (channels.lock)`. Вар╕ант `(directory "wsm")` не п╕дходить: в╕н прибира╓ преф╕кс `wsm` з ╕мен модул╕в ╕ лама╓ публ╕чний API `(wsm packages wsm)`.

Тому [`build-aux/build-self.scm`](../build-aux/build-self.scm) робить канал **source-only**: checkout симл╕нку╓ться в `share/guile/site/3.0`, а `.go`-файли не створюються. Guile завантажу╓ `.scm` напряму, тому кор╕нь checkout лиша╓ться module root, `(wsm ...)` namespace ╕ в╕дносн╕ `local-file "../.."` не зм╕нюються, а звичайний `-L .` ╕ дал╕ працю╓ для source-tree перев╕рок. Спроба комп╕лювати модул╕ з ╕мпортованими модулями Guix у порожньому gexp-оточенн╕ пада╓ (`no code for module (guix build compile)`, пот╕м `(git oid)`) - source-only форма уника╓ цього класу помилок ╕ не зм╕ню╓ API каналу. Комп╕ляц╕ю можна додати п╕зн╕ше через inferior з повним pinned Guix, коли будуватиметься trust bootstrap.

### Вим╕рян╕ перев╕рки 2026-11-28 (EET)

Системний GNU Guix 1.5.0, обмеження `-M 2 -c 2`, локальний checkout:

- `guix build -L <checkout> -e '(@ (wsm packages wsm) wsm-tools)'` - усп╕шно, output `/gnu/store/vxhyad24yj0cp7c9xlfmd8b3yzf5c1k3-wsm-tools-0.1.0-rc6`;
- `guix package -L <checkout> -p <isolated-profile> -e '(@ (wsm packages wsm) wsm-tools)'` - усп╕шно, `wsm-hwcheck 0.3.0` запущено з проф╕лю й повернуло read-only JSON report;
- `guix repl -q -L <checkout> tests/guix/source-module-evaluation.scm` - `WSM-SOURCE-MODULE-EVAL-OK 3 services, channel package: wsm-tools 0.1.0-rc6`;
- `guix time-machine -q -C <channels.scm> -M 2 -c 2 -- describe -f channels` - усп╕шно: WSM channel завантажено як channel без `-L .` ╕ без `--disable-authentication`, commit `82ad44d2ad64e3859385b3badaa73a4d5ec02281`;
- той самий `guix time-machine ... -- repl` з `(use-modules (wsm packages wsm))` - `CHANNEL-PACKAGE wsm-tools 0.1.0-rc6`; тобто source-only self-build справд╕ в╕дкрива╓ публ╕чний модуль через channel, а не лише через source-tree `-L .`.

Канал WSM дос╕ **не автентиф╕кований** у криптограф╕чному сенс╕: у наведеному тест╕ оф╕ц╕йний Guix channel автентиф╕ку╓ться за introduction, а WSM ма╓ лише звичайне завантаження без authorizations. Ц╕ результати не означають authenticated channel, завантаження пакета як release input або hardware acceptance.

## Перший рел╕з: т╕льки H170

Release target - одна конкретна платформа власника:

- Gigabyte GA-H170-Gaming 3, BIOS F22e;
- Intel Core i5-6400 (Skylake);
- Intel HD Graphics 530 (i915);
- NVIDIA GeForce GTX 1050 Ti, GP107, PCI ID `10de:1c82`;
- ╕нш╕ компоненти - лише т╕, що п╕дтверджен╕ hardware inventory та manifests.

Канон╕чн╕ факти пристро╖в ╕ р╕вн╕ доказ╕в збер╕гаються в JSON manifests. Не створювати другу, розб╕жну коп╕ю цих факт╕в у Scheme.

### H170 Free

- Оф╕ц╕йний Guix channel lock, Linux-libre та upstream Mesa.
- Нема╓ Nonguix, proprietary driver або nonfree firmware у default closure.
- Для GP107 не заявляти Free 3D/compute без потр╕бно╖ NVIDIA FECS/GPCCS firmware; базовий display/KMS перев╕ряти окремо.
- Для Intel HD 530 в╕докремлювати базовий i915 graphics в╕д DMC-backed runtime power management та ╕нших optional capabilities.
- CPU microcode, firmware ╕ кожна перифер╕йна функц╕я мають окремий evidence state.

### H170 Compatibility - лише явний opt-in

Compatibility - це окрема родина проф╕л╕в, а не один зм╕шаний наб╕р драйвер╕в. Кожен вар╕ант ма╓ власний system definition, closure, release evidence та ч╕тко визначений активний GPU driver. У межах одного boot profile не завантажувати Nouveau ╕ proprietary NVIDIA kernel driver одночасно.

#### Nouveau + GP107 firmware - RESEARCH ONLY / NOT SHIPPABLE

Цей техн╕чний вар╕ант опису╓ в╕дкритий kernel/userspace stack Nouveau + Mesa/NVK ╕з зовн╕шньою GP107 firmware. В╕н залиша╓ться **досл╕дницьким кандидатом**, а не дозволеним WSM Compatibility package/profile. GP107 docs/39 - source-only карта FECS/GPCCS, ACR, SEC2 та NVDEC paths; вона не доводить boot request/load, точний runtime file set або Guix closure.

LICENCE.nvidia п.2.1.2 м╕стить умову щодо використання firmware на ОС, що розповсюджуються п╕д OSI-approved open-source license, незм╕нених binaries та коп╕╖ л╕ценз╕╖. Саме opt-in позначення Compatibility не п╕дтверджу╓ виконання ц╕╓╖ умови: `LicenseRef-VOLNOSTI` ╓ власною л╕ценз╕╓ю WSM ╕ не деклару╓ться як OSI-approved. Виправлення Guix metadata не зм╕ню╓ цю сторонню умову. Зг╕дно з прийнятим release gate #586, до письмового clearance для конкретно╖ distribution model **WSM не включа╓ й не перерозповсюджу╓ NVIDIA GP107 firmware ан╕ в Free, ан╕ в Compatibility channel/ISO**.

- Не додавати firmware blobs, subset packages, downloader, package assets або коп╕╖ до репозитор╕ю чи release.
- Не заявляти цей вар╕ант як доступний для встановлення, build-ready чи shippable.
- Не трактувати сторонн╕й Kali/NVK compute witness як доказ package closure, firmware provenance, Guix runtime або H170 acceptance.
- Повернутися до оц╕нки розповсюдження лише п╕сля письмового clearance для конкретно╖ ОС/л╕ценз╕йно╖ модел╕ та окремих closure/runtime acceptance gates.

#### Proprietary NVIDIA 580.x

Це ╕нший, вза╓мовиключний boot path: proprietary NVIDIA kernel modules/userspace для Pascal та ╖хн╕й власний firmware stack.

- NVIDIA 580.x - лише окремий досл╕дницький кандидат для Pascal, не package для WSM channel/ISO ╕ не release-ready. Будь-яке використання/розповсюдження потребу╓ окремого owner/legal clearance за EULA та перев╕рки вс╕х модиф╕кац╕й package recipe.
- У pinned Nonguix recipe nvidia-firmware-580 ╓ GSP firmware для proprietary NVIDIA driver; це **не** Nouveau FECS/GPCCS firmware. Для Nouveau потр╕бен окремий linux-firmware path.
- Потр╕бн╕ точна верс╕я/source archive, kernel ABI build, module signing/runtime binding, userspace closure, firmware provenance й redistribution review.
- Перев╕ряти також ELF patching/relocation у package recipe проти умов NVIDIA EULA; не публ╕кувати в╕дпов╕дн╕ binary artifacts, доки л╕ценз╕йний review не завершено.

Обидва Compatibility paths ╓ досл╕дницькими кандидатами. ╥х не можна вважати готовими лише через наявн╕сть recipe, firmware package або драйверного модуля в ISO. Package resolution, build, closure, initrd/rootfs presence, runtime binding та функц╕ональн╕ тести залишаються окремими acceptance gates.

Compatibility не зм╕ню╓ H170 Free closure ╕ не може бути непом╕тною залежн╕стю Free channel.

Wi-Fi, Bluetooth, Thunderbolt, webcam та ╕нша не╕нвентаризована перифер╕я залишаються `unknown/not-assessed`. Не об╕цяти ун╕версальну п╕дтримку ПК у першому рел╕з╕.

## Pinning ╕ використання

Поточний `channels.lock.scm` навмисно залиша╓ться lock-файлом оф╕ц╕йного Guix для наявних Free acceptance gates. Не додавати до нього WSM channel непом╕тно: це зм╕нить чинний contract ╕ checker.

П╕сля trust bootstrap для рел╕зу буде опубл╕ковано окрем╕ lock-файли, як╕ pin-ять **обидва** джерела - Guix та WSM - на точн╕ commit SHA. Compatibility lock додатково pin-ить Nonguix. Жоден release lock не використовуватиме рухому `main` як невизначений input.

Шаблон запису WSM у користувацькому `channels.scm` (значення в кутових дужках - навмисн╕ placeholders; це не готовий конф╕г):

```scheme
(channel
 (name 'wsm)
 (url "https://github.com/juv4uk/wsm-desktop.git")
 (commit "<WSM_CHANNEL_COMMIT>")
 (introduction
  (make-channel-introduction
   "<SIGNED_INTRODUCTION_COMMIT>"
   (openpgp-fingerprint "<OWNER_OPENPGP_FINGERPRINT>"))))
```

Не коп╕ювати introduction ╕з неперев╕реного пов╕домлення. Точний commit ╕ fingerprint будуть опубл╕кован╕ разом ╕з перев╕реним trust bootstrap.

## Автентиф╕кац╕я каналу - ще не налаштована

Наявн╕сть `.guix-channel` сама по соб╕ **не** робить канал authenticated. У репозитор╕╖ ще нема╓ п╕дтвердженого WSM `.guix-authorizations`, signed introduction commit ╕ публ╕чного `.key` на `main`. Тому зараз не можна рекламувати WSM channel як криптограф╕чно автентиф╕кований або включати його до production release lock.

Bootstrap ма╓ бути виконаний власником ключа. Нижче - точний формат ╕ порядок локально╖ операц╕╖; placeholders не можна коп╕ювати як готов╕ значення.

1. Перев╕рити локальн╕ secret keys та повний fingerprint, включно з signing subkey:
   ```sh
   gpg --list-secret-keys --keyid-format=long --with-subkey-fingerprint
   ```
   Вибрати ключ, яким реально п╕дписуватиметься introduction commit. Перев╕рити його повний fingerprint локально; короткий key ID не п╕дходить.
2. Створити `.guix-authorizations` у формат╕ Guix. Для одного owner key структура така:
   ```scheme
   (authorizations
    (version 0)
    (("FULL OPENPGP FINGERPRINT WITH SPACES"
      (name "WSM channel owner"))))
   ```
   Зам╕нити placeholder на повний fingerprint ключа з попереднього кроку. Це публ╕чна ╕нформац╕я; приватний ключ н╕коли не передавати в репозитор╕й або чат.
3. Експортувати **лише публ╕чний** ключ у файл ╕з розширенням `.key`. Перев╕рити fingerprint:
   ```sh
   FPR='FULL OPENPGP FINGERPRINT WITH SPACES'
   KEY_NAME="$(printf '%s' "$FPR" | tr -d ' ')"
   gpg --armor --export "$FPR" > "/tmp/$KEY_NAME.key"
   gpg --show-keys --with-fingerprint "/tmp/$KEY_NAME.key"
   ```
4. Покласти публ╕чний ключ у кор╕нь репозитор╕ю на `main`:
   ```sh
   cp "/tmp/$KEY_NAME.key" "$KEY_NAME.key"
   ```
   Окрему `keyring`-г╕лку не створювати: `.guix-channel` уже вказу╓ `keyring-reference` на `main`. У репозитор╕╖ мають бути лише публ╕чн╕ `.key`-файли; не додавати приватн╕ exports, GPG home, revocation certificates або ╕нш╕ секрети.
5. Перев╕рити чистий worktree ╕ створити **один п╕дписаний** commit, який дода╓ `.guix-authorizations` та публ╕чний `.key`:
   ```sh
   git status --short
   git add .guix-authorizations "$KEY_NAME.key"
   git -c user.signingkey="$FPR" commit -S -m "security(guix): introduce channel authorizations"
   INTRO="$(git rev-parse HEAD)"
   ```
   Не використовувати GitHub web editor, REST contents API або неп╕дписаний PR merge для introduction commit: вони не виконують owner-local OpenPGP signing.
6. Перев╕рити локальний п╕дпис ╕ автентиф╕кац╕ю (вказу╓мо `main` як keyring):
   ```sh
   git log -1 --show-signature --format=fuller "$INTRO"
   guix git authenticate --keyring=main "$INTRO" "$FPR"
   ```
   Переконатися, що команда завершилася з exit code 0 без `--disable-authentication`, ╕ перев╕рити звичайний `guix time-machine` consumer на окремому тимчасовому channels file.
7. Лише п╕сля усп╕шно╖ перев╕рки опубл╕кувати introduction commit ╕ fingerprint у цьому документ╕ та release notes, а точний WSM commit внести в окрем╕ release locks.

**Критична властив╕сть ╕стор╕╖:** кожен commit п╕сля introduction ма╓ бути п╕дписаний ключем, дозволеним у `.guix-authorizations` його батьк╕вського commit. Merge commit ма╓ бути п╕дписаний ключем, дозволеним в обох батьк╕вських г╕лках. Тому до Phase B сл╕д узгодити signed fast-forward/rebase workflow; звичайний GitHub-generated merge commit не можна автоматично вважати authenticated. Не вмикати branch protection / required authentication, доки owner не перев╕рив повний шлях на тестов╕й г╕лц╕.

### Чому наявн╕ п╕дписи не зараховуються (вим╕ряно 2026-11-28)

╤стор╕я `main` **уже частково п╕дписана**, ╕ саме тому це небезпечне м╕сце:

```text
git log --format="%G? %GK" -40 origin/main
  21  E  B5690EEEBB952194   <- ключ GitHub web-flow
  19  N  (без п╕дпису)
```

Ключ `B5690EEEBB952194` належить GitHub (committer `GitHub <noreply@github.com>`),
не власнику. Насл╕дки:

- **"ком╕т п╕дписаний" != "ком╕т автентичний"** - статус `E` означа╓ лише, що
  п╕дпис вал╕дний, а не що його поставив авторизований розробник;
- **додати цей fingerprint у `.guix-authorizations` означало б авторизувати
  ключ GitHub**, тобто дозволити будь-якому веб-мерджу в╕д ╕мен╕ акаунта;
- п╕сля introduction **звичайний PR-мердж через веб лама╓ канал**: merge commit
  п╕дпису╓ GitHub, а не власник. Потр╕бен signed rebase/fast-forward.

Тому к╕льк╕сть п╕дпис╕в в ╕стор╕╖ не ╓ аргументом "канал майже готовий": вона
показу╓ р╕вно те, проти чого написаний цей розд╕л.

П╕сля introduction кожен commit у канал╕ ма╓ бути п╕дписаний авторизованим ключем. Не використовувати неп╕дписан╕ GitHub-generated merge commits у захищен╕й ╕стор╕╖; узгодити signed fast-forward/rebase workflow та правила GitHub перед вмиканням channel release. Не використовувати `--disable-authentication` для acceptance.

## В╕дкрите питання: substitute-сервер

У `channels.lock.scm` сто╖ть рядок "no substitute server and no signing key are
added here". Це **опис вм╕сту файлу, а не р╕шення власника**: жодного
п╕дтвердженого р╕шення про substitute-сервер у репозитор╕╖ нема╓, ╕ жоден ADR його
не ф╕ксу╓ (ADR 0004 згаду╓ substitutes лише як критер╕й UX).

Питання **в╕дкрите**, ╕ вир╕шу╓ його власник, а не агент:

1. чи потр╕бен власний substitute-сервер узагал╕ (GitHub Pages / Releases / R2);
2. хто волод╕╓ приватним ключем п╕дпису ╕ де в╕н збер╕га╓ться;
3. чи вклада╓ться розм╕р closure `wsm-tools` у л╕м╕ти хостингу. Пакет
   з╕брано 2026-11-28 (EET), `guix size` показу╓ **452.3 MiB** для
   `/gnu/store/vxhyad24yj0cp7c9xlfmd8b3yzf5c1k3-wsm-tools-0.1.0-rc6`; це
   вим╕рювання не ╓ р╕шенням про публ╕кац╕ю.

Доки на ц╕ три питання нема╓ в╕дпов╕д╕, будь-який workflow для substitutes буде
передчасним.

## Що перев╕ря╓ CI до trust bootstrap

До появи owner-signed introduction CI може перев╕ряти Scheme API/evaluation сум╕сн╕сть WSM source tree з pinned Guix. Поточний smoke-test використову╓ `-L .`, тому module lookup ╕де з checkout репозитор╕ю. Його усп╕х познача╓ться т╕льки як `WSM-SOURCE-MODULE-EVAL-OK`; це **не** channel import ╕ не authentication.

П╕сля Phase B потр╕бна окрема **автентиф╕кована** перев╕рка channel consumer: заф╕ксувати owner-approved WSM commit у H170 release lock, запустити стандартний `guix time-machine` без `-L .` ╕ без `--disable-authentication`, а тод╕ ╕мпортувати той самий public module. ╥╖ не можна вмикати ран╕ше п╕дписаного introduction та п╕дтверджено╖ authorizations chain. Вим╕ряний вище тест ╕з локальним mirror справд╕ завантажу╓ WSM як channel, але не перев╕ря╓ owner chain, тому не ╓ цим release gate.

## Release gates

| Р╕вень | Що доводить | Чого не доводить |
|---|---|---|
| Channel metadata | Guix розп╕зна╓ структуру репозитор╕ю | Authentication або package correctness |
| Authentication | Commit chain походить в╕д authorized key | Scheme evaluation/build |
| Source-tree module evaluation (CI) | WSM Scheme module imports/evaluation сум╕сн╕ з pinned Guix API п╕д час завантаження з checkout (`-L .`) | Завантаження WSM як channel, authentication, closure або runtime |
| Authenticated channel consumer test | П╕сля owner-signed bootstrap `guix time-machine` завантажу╓ точний WSM commit без локального `-L .` | Package/system build або hardware runtime |
| Package/system build | Derivations ╕ closure збираються | Boot або ф╕зичне обладнання |
| QEMU boot | Загальний boot path у VM | Ф╕зичну H170/GPU функц╕ональн╕сть |
| H170 functional test | Точна функц╕я перев╕рена на ц╕льовому ПК | ╤нш╕ пристро╖/конф╕гурац╕╖ |

Для кожного gate збер╕гати commit SHA, Guix revision, команду, exit code та артефакти. `unknown` н╕коли не перетворю╓ться на `pass` лише через усп╕шний build.

## Л╕ценз╕йна межа

Ус╕ власн╕ Guix-пакети WSM мають передавати фактичну л╕ценз╕ю через сп╕льний `wsm-license` (`LicenseRef-VOLNOSTI`, `file://LICENSE`); це прибира╓ попередню хибну заяву `GPL-3+` без зм╕ни тексту ВОЛЬНОСТ╤. Ц╕ метадан╕ сам╕ по соб╕ не класиф╕кують л╕ценз╕ю як OSI-approved/FSDG-compatible ╕ не означають автоматичного upstream GNU Guix acceptance. Окремий merged policy #586 забороня╓ включення або redistribution NVIDIA GP107 firmware у Free чи Compatibility channel/ISO до письмового owner/legal clearance для exact distribution model.

## Джерела

- [GNU Guix Reference Manual - Channels](https://guix.gnu.org/manual/en/html_node/Channels.html)
- [Channel Authentication](https://guix.gnu.org/manual/en/html_node/Channel-Authentication.html)
- [Specifying Channel Authorizations](https://guix.gnu.org/manual/en/html_node/Specifying-Channel-Authorizations.html)
- [Invoking guix git authenticate](https://guix.gnu.org/manual/en/html_node/Invoking-guix-git-authenticate.html)
