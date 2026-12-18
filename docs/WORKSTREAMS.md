# Напрями розвитку: смуги й оркестр

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

Стан на 2026-12-15, з╕ сл╕в власника й журналу розробки. Це робочий документ: перед кроком зв╕ряйте його з `git log` ╕ в╕дкритими PR, а не дов╕ряйте на слово. В╕хи першого preview лишаються в [ROADMAP.md](ROADMAP.md), тут напрями розвитку само╖ системи "Вишня".

## Нав╕що смуги

Розробка йшла довго, бо к╕лька агент╕в вели р╕зне в тих самих файлах ╕ чекали одне на одного. **Смуга** це напрям ╕з власними файлами й ч╕тким контрактом ╕з сус╕дами. Це не заборона: власник ╕ вс╕ агенти це одна сторона (див. [AGENTS.md](../AGENTS.md)), смуги лише стають м╕ж агентами, щоб вони не писали в т╕ сам╕ рядки й не робили одне й те саме дв╕ч╕.

## Активн╕ шляхи (стан 2026-12-17)

Це карта власност╕ й фактичних шлях╕в, а не л╕чильник ком╕т╕в. Для актуально╖ зайнятост╕ перев╕ряйте `main`, в╕дкрит╕ PR та CI безпосередньо перед захопленням вузла.

| Напрям | Активний шлях | Межа доказ╕в |
| :--- | :--- | :--- |
| UI та оболонка | `ui/src/vy_*`, `ui/tests/` | QEMU-вигляд ╕ ф╕зичне обладнання - окрем╕ докази; не п╕дм╕нювати ╖х host self-test. |
| ╤нсталятор | `ui/src/vy_install*.pas`, `tools/pascal/wsm_install*.pas` | ╢дине user-facing керування - GUI "Вишн╕"; нин╕ preview-only, production lifecycle та APPLY в╕дсутн╕. |
| Ядро й образ | `kernel/`, `kernel/build-uefi-image.sh` | UEFI/FPC path ма╓ QEMU-докази; ф╕зичний H170 boot залиша╓ться `NOT_TESTED`. |
| Пакети | `tools/pascal/bazar*.pas`, `/bazar`, `wsm/packages/` | Bazar/NAR self-tests не доводять повний system install, persistent generations або physical storage. |
| CI та зб╕рка | `.github/workflows/fpc-*.yml`, `bazar.yml` | Активна л╕н╕я FPC + Bazar; Guix channel/substitutes не ╓ required build path. |
| WASM/WASI | `tools/pascal/vy_wasm*`, `docs/WASI*.md` | CI збира╓ declared FPC `wasip1` modules; byte-exact witness ╓ для конкретного fixture, не для повного user app runtime. |
| Документац╕я | `docs/`, `docs/DECISIONS.md` | ADR statuses owned by the user; archive/provenance stays, but legacy commands are not active instructions. |

**Арх╕вна межа:** `wsm_install/` Python runtime, Guix System/Linux-libre, KDE/Shepherd, Calamares ╕ стар╕ CLI/TUI ╕нсталятори не розвиваються як продукт. ╥хн╕ документи, рел╕зи та provenance збер╕гаються з явною позначкою `legacy`; не в╕дновлюйте ╖хн╕ команди чи залежност╕.

## Правила оркестру

1. **Одна смуга, одна г╕лка за раз на наб╕р файл╕в.** Два автори в одному файл╕ не працюють одночасно.
2. **Контракт м╕ж смугами це модуль ╕ його ╕нтерфейс**, а не домовлен╕сть у чат╕. Зм╕ню╓те ╕нтерфейс, зм╕ню╓те тести цього ╕нтерфейсу в тому самому PR.
3. **Гаряч╕ точки конфл╕кт╕в** (проявилися на практиц╕): `docs/DECISIONS.md` (рядки ADR), `ui/src/vy_wm.pas` (д╕алоги, нумерац╕я елемент╕в `Ctl`), `ui/src/vyshnia_m0.lpr` (selftest), генерований `ui/src/vy_icons_data.inc`. Рядок ре╓стру ADR додають наприк╕нц╕ у сво╓му PR; конфл╕кт розв'язують злиттям `main` у г╕лку, не перезаписом ╕стор╕╖. Генерован╕ файли не правлять руками: правлять генератор.
4. **Стек PR** зливають знизу вгору. Незалежн╕ зливають у будь-якому порядку, щойно перев╕рки зелен╕.
5. **Готово** означа╓: selftest, unit-тести й перев╕рки документ╕в проходять (`ui/check-fast.ps1 -Linux`), а для зм╕ни, яку видно на екран╕, ще й перев╕рка в образ╕ QEMU. CI ╕ QEMU - незалежн╕ ворота: жодне не зам╕ню╓ ╕нше. У опис╕ PR чесно сказано, що не перев╕рено.
6. **╤нструменти без терм╕налу в продукт╕** (ADR 0015) ╕ без Python там, де можна FPC. Python допуска╓ться лише для repository maintenance ╕ CI policy scripts; Python product/runtime не п╕дтриму╓ться. Нове системне виконання - FPC/Bazar.
7. **Безпека:** н╕чого не пишемо на ф╕зичн╕ диски п╕д час розробки, секрет╕в у репозитор╕╖ нема, QEMU лише з `snapshot=on` ([AGENTS.md](../AGENTS.md)).

## Смуги

| Смуга | Файли | Стан | Найближч╕ кроки | В╕д кого чека╓ |
|---|---|---|---|---|
| **A. Ядро UI** | `ui/src/vy_frame`, `vy_region`, `vy_wm`, `vy_core`, `vy_events`, `vy_input`, `vy_run` | кадр 1 б╕т, в╕кна, ст╕л, меню-зоря (ADR 0030) у `main` | в╕дступ ╕з п╕дменю зор╕; зор╕ б╕ля краю екрана; перев╕рка довгого натискання на справжньому сенсор╕ | B: с╕тка й вигляд; C: нов╕ в╕кна |
| **B. В╕зуальна мова** | `vy_icons*`, `tools/pascal/wsm_gen_icons.pas`, шрифт "Вишнева", фон столу (`vy_galaxy`, `vy_ornament`) | значки 32x32; перемикач "Плоск╕ / З дизерингом" злито в #1144; settings round-trip у #1162 - PASS; зм╕шаний наб╕р з [#1213](https://github.com/juv4uk/wsm-desktop/pull/1213) ╕ [#1215](https://github.com/juv4uk/wsm-desktop/pull/1215) злито: дизеринг лише на "Налаштуваннях", "Зерн╕" та "Вишнях", решта чотири значки п╕ксельно тотожн╕ пласкому режиму; QEMU-в╕зуальне приймання й persistence - **NOT_VERIFIED** | QEMU-зн╕мки обох стил╕в ╕ перев╕рка persistence на disposable QCOW2 за [#1169](https://github.com/juv4uk/wsm-desktop/issues/1169); коригувати зм╕шану класиф╕кац╕ю [#1179](https://github.com/juv4uk/wsm-desktop/issues/1179) лише за результатом QEMU-перегляду; словник знак╕в для д╕й; усереднення орнаменту при в╕ддаленн╕ | A: кадр; власник: затвердження вигляду |
| **C. Оболонка й програми** | `vy_wm` (д╕алоги), `vy_cmd`, Командер, "Налаштування", диспетчер, щиток, "Про систему" | ADR 0031 `proposed`; в╕кно "Про систему" реал╕зоване в #1217: вишня в╕дкрива╓ локальну ╕нформац╕ю (верс╕я, полотно, масштаб, режим/розкладка клав╕атури, uptime); ан╕мац╕я лише у видимому передньому в╕кн╕; CI PASS, QEMU - **NOT_VERIFIED** | отримати QEMU-зн╕мок; перев╕рити вигляд ╕ в╕дновлення п╕сля згортання/перекриття; надал╕ п╕д'╓днати те саме `WmAboutInfo` до Командера та ╕нших поверхонь | A: таймер кадр╕в; E: дан╕ системи |
| **D. ╤нсталятор** | `ui/src/vy_install*.pas`, `tools/pascal/wsm_install*.pas`, `bazar` | FPC window integration ╕ read-only plan/preview ╓; повний install lifecycle не реал╕зований, APPLY вимкнений | посл╕довно закрити #1651-#1655: offline Bazar source, FPC plan, image writer, GUI flow, QEMU reboot/install witness; лише disposable files/QEMU | E: kernel/image; G: Bazar; K: hardware facts |
| **E. Ядро й UEFI-образ** | `kernel/`, `kernel/build-uefi-image.sh`, `ui/src/vy_*` | FPC kernel завантажу╓ться через UEFI в QEMU; QEMU не ╓ ф╕зичним H170 acceptance | K2 пам'ять/стор╕нки; K4 WASM/WASI; K5 filesystem + `/bazar`; K6 драйвери; окремо QEMU boot regression | A/C: UI; D: installer image plan; H: WASM |
| **F. CI та в╕дтворювана зб╕рка** | `.github/workflows/fpc-build.yml`, `fpc-package.yml`, `bazar.yml`, `fpc-wasi-build.yml`, native/desktop guards | Required path - FPC 3.3.1 + Bazar; Python budget/runner guards залишаються policy gates. Guix publish/substitutes не ╓ активним кеш-backend | тримати native/desktop/FPC/Bazar/WASI checks exact-head green; не додавати Guix jobs як залежн╕сть активно╖ системи | E: kernel/image; G: packages |
| **G. Пакети й Bazar** | `tools/pascal/bazar*.pas`, `wsm/packages/`, `/bazar`, ADR 0029/0036 | Нативний FPC Bazar чита╓ NAR/narinfo, перев╕ря╓ SHA-256/п╕дписи й залежност╕; повне persistent store/generation та installation acceptance ще окрем╕ в╕хи | завершити manifest/generation, trust verification, offline media/cache path ╕ QEMU install/reboot acceptance; не повертати Guix як package manager | D: installer; E: kernel storage |
| **H. SENS ╕ WASM/WASI** | [ADR 0016](decisions/0016-programs-as-wasm-modules.md), `docs/WASI*.md`, `ui/src/vy_wasm.pas`, `tools/pascal/wasi-capabilities.json` | FPC `wasip1` modules збираються в CI; policy/import checks та byte-exact witness покривають конкретн╕ модул╕/fixtures. Це не доводить повний in-kernel user-app lifecycle; ADR 0016 лиша╓ться `proposed` | узгодити Toolbox admission/import policy; розширювати witness по одному модулю; окремо довести kernel runtime execution; тримати SENS семантику в SENS repo | E: kernel; зовн╕шн╕ `sens`/`cml` |
| **I. Документац╕я й л╕ценз╕я** | `docs/`, `docs/DECISIONS.md`, заголовки SPDX | чинний ╕дентиф╕катор - `LicenseRef-VOLNOSTI`: м╕грац╕ю вс╕х файл╕в ╕з `LicenseRef-Volnist` виконано за прямою вказ╕вкою власника (2026-12-15); #1143 цим зам╕нено | нов╕ файли ставити з `LicenseRef-VOLNOSTI`; сторонн╕ файли збер╕гають сво╖ л╕ценз╕╖ | ус╕: заголовки нових файл╕в |
| **J. Як╕сть ╕ швидк╕сть** | `ui/tests/`, `vyshnia_m0.lpr` (selftest), `docs/PERFORMANCE.md` | швидка перев╕рка 20-35 с на Windows ╕ Linux | мутац╕йна перев╕рка нових тест╕в; бюджет кадру для ан╕мац╕й | A, C |
| **K. Обладнання** | `docs/hardware/`, `docs/drivers/`, зв╕ти | Gigabyte GA-H170-Gaming 3 як перша машина власника | п╕дтверджен╕ зв╕ти обладнання; лише читання | D |

## Як агентов╕ взяти завдання

1. Знайти смугу в таблиц╕ й перев╕рити, чи не в╕дкритий PR на т╕ сам╕ файли (`gh pr list`).
2. Г╕лка в╕д св╕жого `main`, одна тема.
3. Спершу тест (selftest або unit), пот╕м код; генероване не правити руками.
4. Перев╕рити: `ui/check-fast.ps1 -Linux` ╕ перев╕рки документ╕в; для видимого ще образ у QEMU.
5. PR з чесним списком "не перев╕рено". Оновити рядок смуги в цьому документ╕, якщо зм╕нився стан.
6. Зелений PR злива╓ться; стек злива╓ться знизу вгору.

## В╕дкладене р╕шенням власника

Експерименти з╕ с╕ткою 27/54/108, круглими й двоповерховими кнопками **в╕дкладен╕** (2026-12-15): лиша╓мо с╕тку 32x32, ╕де╖ не загублено, але в репозитор╕й вони не входять.
