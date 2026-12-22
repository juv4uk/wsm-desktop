# Напрями розвитку: смуги й оркестр

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

Стан на 2026-12-20, зі слів власника й журналу розробки. Це робочий документ: перед кроком звіряйте його з `git log` і відкритими PR, а не довіряйте на слово. Віхи першого preview лишаються в [ROADMAP.md](ROADMAP.md), тут напрями розвитку самої системи "Вишня".

## Навіщо смуги

Розробка йшла довго, бо кілька агентів вели різне в тих самих файлах і чекали одне на одного. **Смуга** це напрям із власними файлами й чітким контрактом із сусідами. Це не заборона: власник і всі агенти це одна сторона (див. [AGENTS.md](../AGENTS.md)), смуги лише стають між агентами, щоб вони не писали в ті самі рядки й не робили одне й те саме двічі.

## Активні шляхи (стан 2026-12-20)

Це карта власності й фактичних шляхів, а не лічильник комітів. Для актуальної зайнятості перевіряйте `main`, відкриті PR та CI безпосередньо перед захопленням вузла.

| Напрям | Активний шлях | Межа доказів |
| :--- | :--- | :--- |
| UI та оболонка | `ui/src/vy_*`, `ui/tests/` | Перший фізичний boot 20.12.2026 підтверджено власником. QEMU довів перемикання логічного полотна 960×540 ↔ 480×270, автоматичний відкат і явне підтвердження (PR #2824, K2 PASS); це не доводить фізичного GOP modesetting або H170 input acceptance. |
| Інсталятор | `ui/src/vy_install*.pas`, `tools/pascal/wsm_install*.pas` | Єдине user-facing керування - GUI "Вишні"; нині preview-only, production lifecycle та APPLY відсутні. |
| Ядро й образ | `kernel/`, `kernel/build-uefi-image.sh`, [матриця паритету](NATIVE-KERNEL-PARITY.md) | FPC UEFI image та QEMU logical-canvas acceptance PASS (#2824); K5 GPT primary reader і QEMU acceptance-сценарій додані, exact-head CI ще очікується. Фізичний GOP mode selection ще потребує pre-boot config і H170 owner proof. USB HID, physical input, мережа, живлення й повна storage/filesystem вертикаль не сертифіковані. |
| Пакети | `tools/pascal/bazar*.pas`, `/bazar`, `wsm/packages/` | Bazar/NAR self-tests є; kernel API file-read self-test доданий, QEMU GPT partition acceptance ще очікує exact-head результату. Повний VFS, UI/Bazar integration, запис ядром, persistent generations і recovery ще не доведені. |
| CI та збірка | `.github/workflows/fpc-*.yml`, `bazar.yml` | Активна лінія FPC + Bazar; Guix channel/substitutes не є required build path. |
| WASM/WASI | `tools/pascal/vy_wasm*`, `docs/WASI*.md` | CI збирає declared FPC `wasip1` modules; byte-exact witness є для конкретного fixture, не для повного user app runtime. |
| Документація | `docs/`, `docs/DECISIONS.md` | Зафіксувати звіт про фізичний запуск 20.12.2026; ADR statuses owned by the user; archive/provenance stays, legacy commands are not active instructions. |

**Архівна межа:** `wsm_install/` Python runtime, Guix System/Linux-libre, KDE/Shepherd, Calamares і старі CLI/TUI інсталятори не розвиваються як продукт. Їхні документи, релізи та provenance зберігаються з явною позначкою `legacy`; не відновлюйте їхні команди чи залежності.

## Перехід на власне ядро: оновлені функціональні докази (2026-12-20)

Раніше Guix/Linux надавав драйвери, мережевий стек, файлові системи й системні інтерфейси; ці можливості не переходять автоматично зі спільним UI-кодом. PR [#2824](https://github.com/juv4uk/wsm-desktop/pull/2824) злитий після успішних FPC та OVMF/QEMU acceptance: логічне полотно перемикається `960×540 ↔ 480×270`, автоматичний відкат і явне підтвердження пройшли. Golden frame незмінний і PASS. Окремий K6 QEMU job довів VirtIO scratch write/flush/readback та AHCI/NVMe read-only сценарії на тимчасових образах. Це не є доказом фізичного GOP mode change, H170 input/storage, persistent filesystem/Bazar generation чи повного recovery. Детальна матриця й команди acceptance — [NATIVE-KERNEL-PARITY.md](NATIVE-KERNEL-PARITY.md); координація — [#2828](https://github.com/juv4uk/wsm-desktop/issues/2828).

## Правила оркестру

1. **Одна смуга, одна гілка за раз на набір файлів.** Два автори в одному файлі не працюють одночасно.
2. **Контракт між смугами це модуль і його інтерфейс**, а не домовленість у чаті. Змінюєте інтерфейс, змінюєте тести цього інтерфейсу в тому самому PR.
3. **Гарячі точки конфліктів** (проявилися на практиці): `docs/DECISIONS.md` (рядки ADR), `ui/src/vy_wm.pas` (діалоги, нумерація елементів `Ctl`), `ui/src/vyshnia_m0.lpr` (selftest), генерований `ui/src/vy_icons_data.inc`. Рядок реєстру ADR додають наприкінці у своєму PR; конфлікт розв'язують злиттям `main` у гілку, не перезаписом історії. Генеровані файли не правлять руками: правлять генератор.
4. **Стек PR** зливають знизу вгору. Незалежні зливають у будь-якому порядку, щойно перевірки зелені.
5. **Готово** означає: selftest, unit-тести й перевірки документів проходять (`ui/check-fast.ps1 -Linux`), а для зміни, яку видно на екрані, ще й перевірка в образі QEMU. CI і QEMU - незалежні ворота: жодне не замінює інше. У описі PR чесно сказано, що не перевірено.
6. **Інструменти без терміналу в продукті** (ADR 0015) і без Python там, де можна FPC. Python допускається лише для repository maintenance і CI policy scripts; Python product/runtime не підтримується. Нове системне виконання - FPC/Bazar.
7. **Безпека:** нічого не пишемо на фізичні диски під час розробки, секретів у репозиторії нема, QEMU лише з `snapshot=on` ([AGENTS.md](../AGENTS.md)).

## Смуги

| Смуга | Файли | Стан | Найближчі кроки | Від кого чекає |
|---|---|---|---|---|
| **A. Ядро UI** | `ui/src/vy_frame`, `vy_region`, `vy_wm`, `vy_core`, `vy_events`, `vy_input`, `vy_run` | логічне полотно, спільний viewport, масштаб і rollback/confirm пройшли QEMU acceptance у #2824; фізичний GOP mode й H170 input ще не доведені | налаштувати pre-boot GOP minimum mode config; довести absolute VMMouse окремим сценарієм; далі USB HID і owner-run H170 display/input | B: сітка й вигляд; C: нові вікна; E: фізичний GOP/input |
| **B. Візуальна мова** | `vy_icons*`, `tools/pascal/wsm_gen_icons.pas`, шрифт "Вишнева", фон столу (`vy_galaxy`, `vy_ornament`) | значки 32x32; перемикач "Плоскі / З дизерингом" злито в #1144; settings round-trip у #1162 - PASS; змішаний набір з [#1213](https://github.com/juv4uk/wsm-desktop/pull/1213) і [#1215](https://github.com/juv4uk/wsm-desktop/pull/1215) злито: дизеринг лише на "Налаштуваннях", "Зерні" та "Вишнях", решта чотири значки піксельно тотожні пласкому режиму; QEMU-візуальне приймання й persistence - **NOT_VERIFIED** | QEMU-знімки обох стилів і перевірка persistence на disposable QCOW2 за [#1169](https://github.com/juv4uk/wsm-desktop/issues/1169); коригувати змішану класифікацію [#1179](https://github.com/juv4uk/wsm-desktop/issues/1179) лише за результатом QEMU-перегляду; словник знаків для дій; усереднення орнаменту при віддаленні | A: кадр; власник: затвердження вигляду |
| **C. Оболонка й програми** | `vy_wm` (діалоги), `vy_cmd`, Командер, "Налаштування", диспетчер, щиток, "Про систему" | ADR 0031 `proposed`; вікно "Про систему" реалізоване в #1217: вишня відкриває локальну інформацію (версія, полотно, масштаб, режим/розкладка клавіатури, uptime); анімація лише у видимому передньому вікні; CI PASS, QEMU - **NOT_VERIFIED** | отримати QEMU-знімок; перевірити вигляд і відновлення після згортання/перекриття; надалі під'єднати те саме `WmAboutInfo` до Командера та інших поверхонь | A: таймер кадрів; E: дані системи |
| **D. Інсталятор** | `ui/src/vy_install*.pas`, `tools/pascal/wsm_install*.pas`, `bazar` | FPC window integration і read-only plan/preview є; повний install lifecycle не реалізований, APPLY вимкнений | послідовно закрити #1651-#1655: offline Bazar source, FPC plan, image writer, GUI flow, QEMU reboot/install witness; лише disposable files/QEMU | E: kernel/image; G: Bazar; K: hardware facts |
| **E. Ядро й UEFI-образ** | `kernel/`, `kernel/build-uefi-image.sh`, `ui/src/vy_*` | FPC build і OVMF/QEMU boot PASS; логічне полотно, K6 VirtIO/AHCI/NVMe disposable-image сценарії та K5 read-only відкриття Komora через VirtIO PASS. H170 залишається лише H170-OBSERVED для boot, не functional acceptance | GOP mode selection до handoff; owner-run H170 display/input; USB HID; VFS та запис у `/bazar`; install/reboot/recovery | A/C: UI; D: installer image plan; H: WASM |
| **F. CI та відтворювана збірка** | `.github/workflows/fpc-build.yml`, `fpc-package.yml`, `bazar.yml`, `fpc-wasi-build.yml`, native/desktop guards | Required path - FPC 3.3.1 + Bazar; Python budget/runner guards залишаються policy gates. Guix publish/substitutes не є активним кеш-backend | тримати native/desktop/FPC/Bazar/WASI checks exact-head green; не додавати Guix jobs як залежність активної системи | E: kernel/image; G: packages |
| **G. Пакети й Bazar** | `tools/pascal/bazar*.pas`, `wsm/packages/`, `/bazar`, ADR 0029/0036 | FPC cache/generation і NAR tests PASS; K5 read-only відкриває Komora у QEMU, а K6 перевіряє block I/O. Повний VFS, запис ядром, persistent `/bazar` після reboot та install/recovery ще не доведені | додати VFS/під'єднання пакета до Bazar, атомарний запис і перемикання поколінь, recovery та install/reboot/rollback; не повертати Guix як package manager | D: installer; E: kernel storage |
| **H. SENS і WASM/WASI** | [ADR 0016](decisions/0016-programs-as-wasm-modules.md), `docs/WASI*.md`, `ui/src/vy_wasm.pas`, `tools/pascal/wasi-capabilities.json` | FPC `wasip1` modules збираються в CI; policy/import checks та byte-exact witness покривають конкретні модулі/fixtures. Це не доводить повний in-kernel user-app lifecycle; ADR 0016 лишається `proposed` | узгодити Toolbox admission/import policy; розширювати witness по одному модулю; окремо довести kernel runtime execution; тримати SENS семантику в SENS repo | E: kernel; зовнішні `sens`/`cml` |
| **I. Документація й ліцензія** | `docs/`, `docs/DECISIONS.md`, заголовки SPDX | чинний ідентифікатор - `LicenseRef-VOLNOSTI`: міграцію всіх файлів зі старого ідентифікатора виконано за прямою вказівкою власника (2026-12-15); #1143 цим замінено | нові файли ставити з `LicenseRef-VOLNOSTI`; сторонні файли зберігають свої ліцензії | усі: заголовки нових файлів |
| **J. Якість і швидкість** | `ui/tests/`, `vyshnia_m0.lpr` (selftest), `docs/PERFORMANCE.md` | швидка перевірка 20-35 с на Windows і Linux | мутаційна перевірка нових тестів; бюджет кадру для анімацій | A, C |
| **K. Обладнання** | `docs/hardware/`, `docs/drivers/`, звіти | Перший boot на Gigabyte H170 Gaming 3 — H170-OBSERVED. QEMU synthetic: logical canvas/UI PASS; VirtIO scratch I/O, AHCI/NVMe read-only PASS. Який GPU виводив зображення, не встановлено; жоден із цих QEMU-доказів не сертифікує H170 peripheral path. | owner-run H170 GOP/display/input/storage checks; записувати кожний пристрій і функцію окремо; не заявляти USB/мережу/звук/GPU acceleration без окремих доказів | A/E/D |

## Як агентові взяти завдання

1. Знайти смугу в таблиці й перевірити, чи не відкритий PR на ті самі файли (`gh pr list`).
2. Гілка від свіжого `main`, одна тема.
3. Спершу тест (selftest або unit), потім код; генероване не правити руками.
4. Перевірити: `ui/check-fast.ps1 -Linux` і перевірки документів; для видимого ще образ у QEMU.
5. PR з чесним списком "не перевірено". Оновити рядок смуги в цьому документі, якщо змінився стан.
6. Зелений PR зливається; стек зливається знизу вгору.

## Відкладене рішенням власника

Експерименти зі сіткою 27/54/108, круглими й двоповерховими кнопками **відкладені** (2026-12-15): лишаємо сітку 32x32, ідеї не загублено, але в репозиторій вони не входять.
