# H170 Free - субститути Guix

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **АРХІВ / LEGACY - стан 2026-12-23.** Документ описує попередню лінію на GNU Guix System/Linux. Вона не є активною системою, збіркою чи пакетним менеджером; команди звідси не виконувати. Чинне: [README](../README.md), [ROADMAP](ROADMAP.md).

- Workflow: `.github/workflows/substitutes.yml`
- Маніфест пакетів: `drivers/profiles/h170-free-packages.scm`
- Lock Guix: `channels.lock.scm` (лише офіційний канал Guix)
- Стан публікації: workflow налаштований; успішної публікації кешу поки не зафіксовано (усі попередні запуски були скасовані наступним push)
- Зберігання: незмінні assets GitHub Release для NAR; GitHub Pages для `.narinfo`, `nix-cache-info` та `signing-key.pub`

## Перший набір пакетів

Початковий H170 Free cache містить рівно 11 upstream-пакетів із фіксованого маніфесту:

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

Набір резолвиться через `guix time-machine -C channels.lock.scm`; він не залежить від рухомої ревізії Guix або неперевіреного списку назв пакетів із workflow input. Workflow збирає маніфест, доручає `guix publish` підписати й кешувати NAR, зберігає NAR-файли як assets GitHub Release та розгортає перетворені метадані `.narinfo` на Pages.

Це відтворювана upstream-основа для H170, а не заява про сертифіковану апаратну сумісність чи оптимізоване ядро. У наборі немає WSM-owned пакетів, входів Nonguix, пропрієтарного NVIDIA-драйвера або firmware blob. Зокрема, цей набір не підтверджує 3D/compute для GTX 1050 Ti.

## Пакети каналу WSM

Усе, що збирають git-раннери з нашого каналу, публікується тим самим потоком: однією підписаною серією NAR у тому ж Release і з тим самим ключем (клієнт авторизує один ключ, а не два). Склад задає `drivers/profiles/wsm-channel-packages.scm`:

- `fpc-trunk`, компілятор, на якому збираються наші програми (без нього клієнт збирав би його сам);
- шість FPC-інструментів `wsm-*-fpc`;
- оболонка `vyshnia-m0` і `vyshnia-fp`.

Збирається з тим самим `channels.lock.scm` (офіційний канал Guix з автентифікацією), канал WSM береться з витягнутого дерева через `-L .`, тож перевірка автентифікації не вимикається. Python-пакет `wsm-tools` у кеш не входить (Python у системі не потрібен, питання ліцензії #367 не закрито). Нове в цьому потоці: запуск не скасовується наступним push, бо раніше кожен запуск скасовувався до публікації й кеш не з'явився жодного разу.

Економія: чиста VM кожного запуску не має сховища, тож перед збіркою workflow бере ключ і `.narinfo` з наших Pages і додає їх до джерел підстановок (`--substitute-urls`): те, що вже опубліковане, завантажується, а не збирається. Якщо всі шляхи вже є в кеші, нового Release, ключа й Pages не створюється. Перший запуск збирає все, бо Pages ще порожні.

Не перевірено: повний прогін у GitHub Actions. Збірку маніфесту й `--dry-run` перевірено локально на тому самому lock; публікація потребує запуску workflow на main.

## Кеш bazar

CI-перевірка реального кешу: `.github/workflows/bazar.yml` запускає `tests/test-bazar-published-cache.sh` і для кожного оновлення `bazar/**`. Тест бере `hodynnyk` з `bazar/index.txt`, розпаковує саме опублікований `bazar/nar/*.nar.xz` і передає відповідний справжній `.narinfo` до `bazar install`. Два негативні проходи підмінюють `NarHash` і `NarSize`; обидва мають бути відхилені до створення сховища. Це не згенерований fixture і не мережевий тест: усе читається з поточного дерева, а пробні сховища живуть лише в тимчасовій теці.
Видимість відмови має два рівні доказу. `ui/tests/vy_packages_selftest.lpr` перевіряє, що системне вікно показує помилку з callback. `ui/tests/vy_packages_host_selftest.lpr` проходить справжнім `PackagesHostBind` і `HostInstall`: для трьох копій одного реального NAR із сусідніми `.narinfo` він перевіряє успішне встановлення, видиму відмову `NarHash` та видиму відмову `NarSize`, а також відсутність каталогу пакета після кожної відмови. Самотест має режим `--selftest` для загального циклу `vy_*_selftest`; повний real-cache сценарій із правильним sidecar та двома підмінами запускає `tests/test-bazar-published-cache.sh` у Bazar CI. Другий рядок статусу обмежений 63 байтами, тому довгий опис обрізається; назва поля лишається. Host-адаптер бере sidecar через `ChangeFileExt(NarPath, '.narinfo')`; перевірка лишається в `bazar_manager`, UI показує її результат.

Раннери збирають пакети `bazar`, `vyshnia`, `hodynnyk` і `fpc-3.3.1` (workflow `bazar-cache.yml`), перевіряють кожен встановленням і публікують у теку `bazar/` гілки `main` цього репозиторію: `nix-cache-info`, `<32 nix32>.narinfo`, `nar/<ім'я-версія-7hex>.nar.xz`, `index.txt`. Тека замінюється комітом бота `cache: покоління N з SHA` лише коли змінилися вхідні файли кешу; старі NAR лишаються для відкату поколінь. Narinfo поки **без підпису**: перевіряється лише хеш, походження - ні. Вжиток:

```sh
base=https://raw.githubusercontent.com/juv4uk/wsm-desktop/main/bazar
curl -fsSL $base/index.txt                      # ім'я й narinfo кожного пакета
curl -fsSL -O $base/nar/ПАКЕТ.nar.xz && xz -d ПАКЕТ.nar.xz
curl -fsSL -O $base/ХЕШ.narinfo
bazar install ПАКЕТ.nar --narinfo ХЕШ.narinfo
```

## Що не входить до цього потоку

- Цей кеш є H170 Free upstream-only набором: `wsm-tools`, `wsm-live-tools` та Compatibility live tools до нього не входять незалежно від власної ліцензії WSM. Їхні Guix metadata тепер правильно відображають `LicenseRef-VOLNOSTI`; окремий WSM-owned package/channel шлях потребує власних build, closure, trust та release evidence. Це не змінює склад upstream-only набору й не затримує його публікацію.
- Прошивка NVIDIA GP107 виключена. Тому issue [#586](https://github.com/juv4uk/wsm-desktop/issues/586) не є передумовою для цього набору.
- Phase B автентифікації WSM-каналу окремий від цього кешу: результати збираються з офіційного Guix lock, а не з WSM-owned модулів каналу. Phase B лишається обов'язковою перед тим, як просити користувачів довіряти або фіксувати віддалені ревізії WSM-owned каналу, наприклад майбутній пакет `linux-libre-h170`.
- Nouveau atomic-KMS overlay у PR [#767](https://github.com/juv4uk/wsm-desktop/pull/767) - окремий кандидат. Він має пройти Scheme evaluation на точному lock і повну збірку ядра, перш ніж потрапити до майбутнього маніфесту кешу.

## Підписний ключ кешу

Кожен запуск створює окрему пару ключів командою `guix archive --generate-key` на тимчасовій GitHub-hosted VM. GitHub Release спершу створюється як Draft: оприлюднення дозволене лише після attestation, завантаження assets назад, SHA-256 перевірок і `zstd -t` для кожного NAR. Це одноразова ідентичність конкретного cache release, а не постійний ключ WSM.

Приватний `/etc/guix/signing-key.sec` використовується лише на runner для підпису NAR; він не записується в артефакти, Release, Pages, репозиторій або журнали. Після завершення job тимчасова VM видаляється. Відкритий `signing-key.pub` публікується разом із NAR, контрольними сумами й `provenance.json`. GitHub artifact attestation додатково пов'язує ці файли з workflow run та вихідним commit. Guix зберігає ключі у `/etc/guix/signing-key.pub` і `/etc/guix/signing-key.sec`; приватний ключ необхідно тримати в секреті. Джерело: [GNU Guix Reference Manual - `guix archive`](https://guix.gnu.org/manual/en/guix.html#Invoking-guix-archive).

Тому відкритий ключ змінюється з кожним cache release. Перед використанням клієнт має завантажити відповідний Release, перевірити `SHA256SUMS`, provenance та GitHub attestation, порівняти його публічний ключ із `signing-key.pub` у метаданих Pages і лише тоді авторизувати:

```sh
sudo guix archive --authorize < signing-key.pub
```

Цей режим дозволяє опублікувати перший перевірюваний кеш без довготривалого приватного ключа в GitHub Secrets. Він не створює сталу ідентичність substitute-сервера: кожен новий ключ треба перевірити й авторизувати окремо. Не авторизуйте ключ лише тому, що файл доступний за URL. Guix відхиляє імпорт, якщо підпис недійсний або ключ не авторизований. Джерело: [GNU Guix Reference Manual - `guix archive`](https://guix.gnu.org/manual/en/guix.html#Invoking-guix-archive).

Новий незмінний cache release має назву `h170-free-cache-<workflow-run-id>-attempt-<attempt>`. `GITHUB_RUN_ID` відокремлює різні запуски, а `GITHUB_RUN_ATTEMPT` - повторний запуск того самого workflow: невдалий draft не конфліктує з наступною спробою. Workflow запускається після злиття релевантних змін у `main` або вручну з `main`; довільний список пакетів через workflow input не приймається.

## Довіра клієнта

Після успішної публікації візьміть Pages URL і release tag зі звіту Actions. Авторизуйте опублікований публічний ключ:

```sh
curl -fsS <PAGES_URL>/signing-key.pub | sudo guix archive --authorize
```

Потім додайте Pages URL до `--substitute-urls` демона поряд з офіційними серверами Guix. Не авторизуйте ключ лише тому, що файл доступний за URL: спочатку звірте його з публічним ключем, зафіксованим у provenance конкретного релізу.

## Межі доказів

Успішний workflow підтверджує derivations пакетів, створення підписаних NAR, завантаження assets у Release та розгортання метаданих Pages для зафіксованого маніфесту. Він не підтверджує:

- прив'язку драйверів під час виконання на платі H170 власника;
- завантаження firmware або фізичну роботу GPU;
- завантаження BIOS/UEFI, роботу інсталятора чи зміни диска;
- GP107 3D/compute, reclocking або повну продуктивність;
- доступність окремого WSM-owned каналу чи його автентифікованого ланцюжка Phase B.

ISO, NAR та інші результати збірки не комітяться у звичайні Git-гілки.
