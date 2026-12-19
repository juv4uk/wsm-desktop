# H170 Free - субститути Guix

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

- Workflow: `.github/workflows/substitutes.yml`
- Ман╕фест пакет╕в: `drivers/profiles/h170-free-packages.scm`
- Lock Guix: `channels.lock.scm` (лише оф╕ц╕йний канал Guix)
- Стан публ╕кац╕╖: workflow налаштований; усп╕шно╖ публ╕кац╕╖ кешу поки не заф╕ксовано (ус╕ попередн╕ запуски були скасован╕ наступним push)
- Збер╕гання: незм╕нн╕ assets GitHub Release для NAR; GitHub Pages для `.narinfo`, `nix-cache-info` та `signing-key.pub`

## Перший наб╕р пакет╕в

Початковий H170 Free cache м╕стить р╕вно 11 upstream-пакет╕в ╕з ф╕ксованого ман╕фесту:

- `linux-libre`
- `mesa`
- `vulkan-loader`
- `vulkan-tools`
- `pciutils`
- `usbutils`
- `alsa-utils`
- `ethtool`
- `nvme-cli`
- `smartmontools`
- `lm-sensors`

Наб╕р резолвиться через `guix time-machine -C channels.lock.scm`; в╕н не залежить в╕д рухомо╖ рев╕з╕╖ Guix або неперев╕реного списку назв пакет╕в ╕з workflow input. Workflow збира╓ ман╕фест, доруча╓ `guix publish` п╕дписати й кешувати NAR, збер╕га╓ NAR-файли як assets GitHub Release та розгорта╓ перетворен╕ метадан╕ `.narinfo` на Pages.

Це в╕дтворювана upstream-основа для H170, а не заява про сертиф╕ковану апаратну сум╕сн╕сть чи оптим╕зоване ядро. У набор╕ нема╓ WSM-owned пакет╕в, вход╕в Nonguix, пропр╕╓тарного NVIDIA-драйвера або firmware blob. Зокрема, цей наб╕р не п╕дтверджу╓ 3D/compute для GTX 1050 Ti.

## Пакети каналу WSM

Усе, що збирають git-раннери з нашого каналу, публ╕ку╓ться тим самим потоком: одн╕╓ю п╕дписаною сер╕╓ю NAR у тому ж Release ╕ з тим самим ключем (кл╕╓нт авторизу╓ один ключ, а не два). Склад зада╓ `drivers/profiles/wsm-channel-packages.scm`:

- `fpc-trunk`, комп╕лятор, на якому збираються наш╕ програми (без нього кл╕╓нт збирав би його сам);
- ш╕сть FPC-╕нструмент╕в `wsm-*-fpc`;
- оболонка `vyshnia-m0` ╕ `vyshnia-fp`.

Збира╓ться з тим самим `channels.lock.scm` (оф╕ц╕йний канал Guix з автентиф╕кац╕╓ю), канал WSM береться з витягнутого дерева через `-L .`, тож перев╕рка автентиф╕кац╕╖ не вимика╓ться. Python-пакет `wsm-tools` у кеш не входить (Python у систем╕ не потр╕бен, питання л╕ценз╕╖ #367 не закрито). Нове в цьому потоц╕: запуск не скасову╓ться наступним push, бо ран╕ше кожен запуск скасовувався до публ╕кац╕╖ й кеш не з'явився жодного разу.

Економ╕я: чиста VM кожного запуску не ма╓ сховища, тож перед зб╕ркою workflow бере ключ ╕ `.narinfo` з наших Pages ╕ дода╓ ╖х до джерел п╕дстановок (`--substitute-urls`): те, що вже опубл╕коване, завантажу╓ться, а не збира╓ться. Якщо вс╕ шляхи вже ╓ в кеш╕, нового Release, ключа й Pages не створю╓ться. Перший запуск збира╓ все, бо Pages ще порожн╕.

Не перев╕рено: повний прог╕н у GitHub Actions. Зб╕рку ман╕фесту й `--dry-run` перев╕рено локально на тому самому lock; публ╕кац╕я потребу╓ запуску workflow на main.

## Кеш bazar

CI-перев╕рка реального кешу: `.github/workflows/bazar.yml` запуска╓ `tests/test-bazar-published-cache.sh` ╕ для кожного оновлення `bazar/**`. Тест бере `hodynnyk` з `bazar/index.txt`, розпакову╓ саме опубл╕кований `bazar/nar/*.nar.xz` ╕ переда╓ в╕дпов╕дний справжн╕й `.narinfo` до `bazar install`. Два негативн╕ проходи п╕дм╕нюють `NarHash` ╕ `NarSize`; обидва мають бути в╕дхилен╕ до створення сховища. Це не згенерований fixture ╕ не мережевий тест: усе чита╓ться з поточного дерева, а пробн╕ сховища живуть лише в тимчасов╕й тец╕.
Видим╕сть в╕дмови ма╓ два р╕вн╕ доказу. `ui/tests/vy_packages_selftest.lpr` перев╕ря╓, що системне в╕кно показу╓ помилку з callback. `ui/tests/vy_packages_host_selftest.lpr` проходить справжн╕м `PackagesHostBind` ╕ `HostInstall`: для трьох коп╕й одного реального NAR ╕з сус╕дн╕ми `.narinfo` в╕н перев╕ря╓ усп╕шне встановлення, видиму в╕дмову `NarHash` та видиму в╕дмову `NarSize`, а також в╕дсутн╕сть каталогу пакета п╕сля кожно╖ в╕дмови. Самотест ма╓ режим `--selftest` для загального циклу `vy_*_selftest`; повний real-cache сценар╕й ╕з правильним sidecar та двома п╕дм╕нами запуска╓ `tests/test-bazar-published-cache.sh` у Bazar CI. Другий рядок статусу обмежений 63 байтами, тому довгий опис обр╕за╓ться; назва поля лиша╓ться. Host-адаптер бере sidecar через `ChangeFileExt(NarPath, '.narinfo')`; перев╕рка лиша╓ться в `bazar_manager`, UI показу╓ ╖╖ результат.

Раннери збирають пакети `bazar`, `vyshnia`, `hodynnyk` ╕ `fpc-3.3.1` (workflow `bazar-cache.yml`), перев╕ряють кожен встановленням ╕ публ╕кують у теку `bazar/` г╕лки `main` цього репозитор╕ю: `nix-cache-info`, `<32 nix32>.narinfo`, `nar/<╕м'я-верс╕я-7hex>.nar.xz`, `index.txt`. Тека зам╕ню╓ться ком╕том бота `cache: покол╕ння N з SHA` лише коли зм╕нилися вх╕дн╕ файли кешу; стар╕ NAR лишаються для в╕дкату покол╕нь. Narinfo поки **без п╕дпису**: перев╕ря╓ться лише хеш, походження - н╕. Вжиток:

```sh
base=https://raw.githubusercontent.com/juv4uk/wsm-desktop/main/bazar
curl -fsSL $base/index.txt                      # ╕м'я й narinfo кожного пакета
curl -fsSL -O $base/nar/ПАКЕТ.nar.xz && xz -d ПАКЕТ.nar.xz
curl -fsSL -O $base/ХЕШ.narinfo
bazar install ПАКЕТ.nar --narinfo ХЕШ.narinfo
```

## Що не входить до цього потоку

- Цей кеш ╓ H170 Free upstream-only набором: `wsm-tools`, `wsm-live-tools` та Compatibility live tools до нього не входять незалежно в╕д власно╖ л╕ценз╕╖ WSM. ╥хн╕ Guix metadata тепер правильно в╕дображають `LicenseRef-VOLNOSTI`; окремий WSM-owned package/channel шлях потребу╓ власних build, closure, trust та release evidence. Це не зм╕ню╓ склад upstream-only набору й не затриму╓ його публ╕кац╕ю.
- Прошивка NVIDIA GP107 виключена. Тому issue [#586](https://github.com/juv4uk/wsm-desktop/issues/586) не ╓ передумовою для цього набору.
- Phase B автентиф╕кац╕╖ WSM-каналу окремий в╕д цього кешу: результати збираються з оф╕ц╕йного Guix lock, а не з WSM-owned модул╕в каналу. Phase B лиша╓ться обов'язковою перед тим, як просити користувач╕в дов╕ряти або ф╕ксувати в╕ддален╕ рев╕з╕╖ WSM-owned каналу, наприклад майбутн╕й пакет `linux-libre-h170`.
- Nouveau atomic-KMS overlay у PR [#767](https://github.com/juv4uk/wsm-desktop/pull/767) - окремий кандидат. В╕н ма╓ пройти Scheme evaluation на точному lock ╕ повну зб╕рку ядра, перш н╕ж потрапити до майбутнього ман╕фесту кешу.

## П╕дписний ключ кешу

Кожен запуск створю╓ окрему пару ключ╕в командою `guix archive --generate-key` на тимчасов╕й GitHub-hosted VM. GitHub Release спершу створю╓ться як Draft: оприлюднення дозволене лише п╕сля attestation, завантаження assets назад, SHA-256 перев╕рок ╕ `zstd -t` для кожного NAR. Це одноразова ╕дентичн╕сть конкретного cache release, а не пост╕йний ключ WSM.

Приватний `/etc/guix/signing-key.sec` використову╓ться лише на runner для п╕дпису NAR; в╕н не запису╓ться в артефакти, Release, Pages, репозитор╕й або журнали. П╕сля завершення job тимчасова VM видаля╓ться. В╕дкритий `signing-key.pub` публ╕ку╓ться разом ╕з NAR, контрольними сумами й `provenance.json`. GitHub artifact attestation додатково пов'язу╓ ц╕ файли з workflow run та вих╕дним commit. Guix збер╕га╓ ключ╕ у `/etc/guix/signing-key.pub` ╕ `/etc/guix/signing-key.sec`; приватний ключ необх╕дно тримати в секрет╕. Джерело: [GNU Guix Reference Manual - `guix archive`](https://guix.gnu.org/manual/en/guix.html#Invoking-guix-archive).

Тому в╕дкритий ключ зм╕ню╓ться з кожним cache release. Перед використанням кл╕╓нт ма╓ завантажити в╕дпов╕дний Release, перев╕рити `SHA256SUMS`, provenance та GitHub attestation, пор╕вняти його публ╕чний ключ ╕з `signing-key.pub` у метаданих Pages ╕ лише тод╕ авторизувати:

```sh
sudo guix archive --authorize < signing-key.pub
```

Цей режим дозволя╓ опубл╕кувати перший перев╕рюваний кеш без довготривалого приватного ключа в GitHub Secrets. В╕н не створю╓ сталу ╕дентичн╕сть substitute-сервера: кожен новий ключ треба перев╕рити й авторизувати окремо. Не авторизуйте ключ лише тому, що файл доступний за URL. Guix в╕дхиля╓ ╕мпорт, якщо п╕дпис нед╕йсний або ключ не авторизований. Джерело: [GNU Guix Reference Manual - `guix archive`](https://guix.gnu.org/manual/en/guix.html#Invoking-guix-archive).

Новий незм╕нний cache release ма╓ назву `h170-free-cache-<workflow-run-id>-attempt-<attempt>`. `GITHUB_RUN_ID` в╕докремлю╓ р╕зн╕ запуски, а `GITHUB_RUN_ATTEMPT` - повторний запуск того самого workflow: невдалий draft не конфл╕кту╓ з наступною спробою. Workflow запуска╓ться п╕сля злиття релевантних зм╕н у `main` або вручну з `main`; дов╕льний список пакет╕в через workflow input не прийма╓ться.

## Дов╕ра кл╕╓нта

П╕сля усп╕шно╖ публ╕кац╕╖ в╕зьм╕ть Pages URL ╕ release tag з╕ зв╕ту Actions. Авторизуйте опубл╕кований публ╕чний ключ:

```sh
curl -fsS <PAGES_URL>/signing-key.pub | sudo guix archive --authorize
```

Пот╕м додайте Pages URL до `--substitute-urls` демона поряд з оф╕ц╕йними серверами Guix. Не авторизуйте ключ лише тому, що файл доступний за URL: спочатку зв╕рте його з публ╕чним ключем, заф╕ксованим у provenance конкретного рел╕зу.

## Меж╕ доказ╕в

Усп╕шний workflow п╕дтверджу╓ derivations пакет╕в, створення п╕дписаних NAR, завантаження assets у Release та розгортання метаданих Pages для заф╕ксованого ман╕фесту. В╕н не п╕дтверджу╓:

- прив'язку драйвер╕в п╕д час виконання на плат╕ H170 власника;
- завантаження firmware або ф╕зичну роботу GPU;
- завантаження BIOS/UEFI, роботу ╕нсталятора чи зм╕ни диска;
- GP107 3D/compute, reclocking або повну продуктивн╕сть;
- доступн╕сть окремого WSM-owned каналу чи його автентиф╕кованого ланцюжка Phase B.

ISO, NAR та ╕нш╕ результати зб╕рки не ком╕тяться у звичайн╕ Git-г╕лки.
