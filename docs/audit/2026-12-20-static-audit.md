# Технічний аудит `juv4uk/wsm-desktop`

**Дата аудиту:** 20 грудня 2026 року
**Гілка:** `main`
**Перевірений commit:** `1bd04f1653404161ff33e559210ec56c7b36e674`
**Репозиторій:** [github.com/juv4uk/wsm-desktop](https://github.com/juv4uk/wsm-desktop)

## Висновок

`wsm-desktop` - це цікавий pre-alpha прототип власної операційної системи, а не готовий Linux-дистрибутив для встановлення. Найсильніша частина проєкту - дисциплінована модель доказів: автори чітко розділяють native FPC-збірку, host UI, kernel image, QEMU acceptance і фізичне обладнання. Друга сильна частина - пакетний менеджер Bazar із детермінованими NAR-операціями, SHA-256, перевіркою залежностей і окремими self-test.

Головний технічний ризик - великий розрив між якістю контрактів і фактичною зрілістю runtime. Ядро працює в обмежених QEMU-сценаріях, але ще не має файлової системи, мережі, USB, звуку, GPU-прискорення, повноцінного процесного середовища або persistence. Інсталятор навмисно не пише на фізичні диски, тому це поки UI і планувальник, а не інсталятор ОС.

Поточний рівень готовності: **добре організований дослідницький прототип; непридатний для production, щоденного використання або довіреного live-образу**.

Найважливіші дії:

1. Додати digest/signature-перевірку для Wasmtime та FPC WASI archive до їх розпаковування.
2. Закріпити всі зовнішні GitHub Actions на повні commit SHA, а не на `@v7`, `@v8`, `@v5`.
3. Виправити stale-документацію, яка посилається на вже вилучений `systems/live-compat.scm`.
4. Завершити негативні тести для kernel heap: forged header, foreign/unaligned pointer, межі блоку та overflow ініціалізації.
5. Не розширювати installer APPLY, доки не з'являться target identity, recovery journal, postconditions і окремий disposable-QEMU acceptance.

## Що саме перевірено

Я клонувала поточний `main` у shallow clone, перевірила дерево, commit, Makefile, GitHub Actions, FPC/Pascal-код, kernel allocator, installer contract, Bazar/NAR-код, активні та legacy-профілі, shell-синтаксис і доступні policy self-tests.

У checkout є 1 462 файли. Приблизний обсяг Pascal-коду:

| Область | Файлів | Рядків |
|---|---:|---:|
| `kernel/` | 100 | 18 376 |
| `ui/src/` | 116 | 47 457 |
| `tools/pascal/` | 392 | 70 559 |

Також у репозиторії є 246 файлів із назвами `test`, `selftest` або replay-fixture і 140 tracked binary/archive-файлів. Checkout займає близько 242 MiB, з яких значну частину становлять NAR/XZ-артефакти Bazar.

У середовищі аудиту не було встановлено `fpc`, `qemu-system-x86_64` або `guix`. Тому локальний compile/QEMU acceptance не оголошується виконаним. Окремі доступні shell policy tests пройшли.

## Архітектура

Архітектура має чотири основні шари:

- `kernel/` - UEFI-завантаження, пам'ять, переривання, PS/2, PCI, framebuffer і обмежені дискові драйвери.
- `ui/src/vy_*` - спільне віконне середовище "Вишні", яке має працювати і в kernel, і на host.
- `ui/` - системні програми-вікна та інтеграція дій через Крону.
- `tools/pascal/bazar*` - пакетний формат, NAR, хеші, narinfo, залежності та trust bridge.

Рішення "ядро і є інтерфейс" послідовно проведене в коді. UI не є просто оболонкою над окремим window server. Спільний диспетчер дій у `vy_action_dispatch` і `vy_krona` зменшує ризик різної поведінки меню, клавіатури та контекстних команд.

Ціна такого рішення - один великий адресний простір без процесів, IPC і сильної ізоляції. Документ архітектури прямо фіксує, що драйвери та програми живуть у тому самому системному середовищі, а ізоляція чужого коду планується через WASM/WASI. Поки WASM/WASI не став повноцінним runtime-контрактом, помилка в системному Pascal-коді може зупинити всю систему.

Окремий архітектурний ризик - одночасне існування активної FPC+Bazar-лінії та великого Guix compatibility/архівного дерева. Це корисно для provenance, але збільшує когнітивне навантаження і створює ризик випадкового відновлення старого build path.

## Реальний функціональний стан

README та `docs/FPC-ONLY-BUILD.md` чесно описують систему як pre-alpha. Підтверджена наскрізна FPC-збірка включає native Pascal tools, host UI, freestanding UEFI kernel і checksum manifest. Це ще не повністю self-hosted система: embedded compiler постачається як окремий checksum-pinned artifact і не будується з того самого upstream source lock.

У QEMU заявлені такі перевірені можливості:

- завантаження FPC kernel через UEFI/OVMF;
- власна heap, timer і interrupt path;
- CPU, memory, ACPI та PCI inventory;
- PS/2 keyboard/mouse і framebuffer UI;
- VirtIO-blk з обмеженим читанням/записом sector 0 scratch-диска;
- AHCI/SATA та NVMe у визначених QEMU-сценаріях.

Не реалізовано або не підтверджено:

- filesystem-backed windows і persistence;
- мережа, USB, звук і hardware GPU acceleration;
- повноцінне package runtime у kernel;
- фізичне активне читання дисків на H170;
- встановлення на реальний комп'ютер;
- повний installer APPLY lifecycle.

Отже назва "desktop" описує напрям і UI-прототип, але не поточну функціональну повноту desktop OS.

## Інсталятор і модель безпеки

Поточний інсталятор - одна з найкращих частин проєкту з точки зору безпечних меж. Документ [INSTALLER-UI.md](https://github.com/juv4uk/wsm-desktop/blob/main/docs/INSTALLER-UI.md) фіксує, що destructive APPLY вимкнений. Поточний код планує, показує та перевіряє дані, але не запускає partition, mkfs, mount або запис boot entries на реальний диск.

Позитивні рішення:

- target обмежується file-image у планувальнику;
- block devices відхиляються на ранніх етапах;
- GPT-образ формується через `.partial` і перейменовується лише після завершення;
- seed deterministically задає GUID та дозволяє повторюваний результат;
- план має фази observe -> plan -> consent -> apply -> verify;
- UI не складає shell-команди й не викликає block devices напряму;
- невідомий стан лишається `NOT_VERIFIED`, а не перетворюється на "підтримується".

Обмеження також чітко названі. `wsm_profile` не є повним JSON Schema validator і сам не перевіряє digest артефактів. Для майбутнього writer ще немає повного target-bound authorization, recovery journal і QEMU end-to-end acceptance інсталяції. Це означає, що вимкнений APPLY зараз є правильним станом, а не незавершеним cosmetic feature.

## Bazar і supply-chain дизайн

Bazar має добру основу для immutable package store:

- NAR має обмеження глибини, кількості вузлів і розміру токенів;
- імена та symlink target проходять path/NUL validation;
- залежності й package ID перевіряються;
- NAR hash, file hash, file size та narinfo звіряються на різних рівнях;
- staged installation використовує окрему директорію й atomic publication;
- trust/signature bridge відділяє selector у підписі від довіреного ключа;
- є багато self-tests для архівів, хешів, залежностей і trust receipts.

Є два важливі застереження.

Перше: пакетний store має бути формально визначений як trusted-local-store або захищений від ворожого локального процесу. У документації прямо зазначено, що відкриття образу ще без захисту від path race. Для hostile concurrent writer потрібні Unix `openat`/directory-FD, `O_NOFOLLOW`, `O_CREAT|O_EXCL`, `fstat` і перевірка ownership.

Друге: у поточній логіці `/bazar` для cache population підпис не є обов'язковим. Це допустимо для контрольованого локального build/cache сценарію, але небезпечно як модель довіри для майбутнього мережевого package distribution. Потрібно мати окремий policy-рівень: unsigned local seed, signed release package і untrusted remote candidate не повинні виглядати однаково для UI.

## CI та відтворюваність

Проєкт має незвично багато policy gates. Це сильна сторона: CI перевіряє runner boundary, line endings, KOI8-U правила, заборону Python у активному шляху, FPC build, Bazar, UI self-tests, WASI witness і QEMU serial markers.

Водночас є два підтверджені supply-chain дефекти.

### F-01 - WASI toolchain завантажується без digest-перевірки

У [`.github/workflows/fpc-wasi-build.yml`](https://github.com/juv4uk/wsm-desktop/blob/main/.github/workflows/fpc-wasi-build.yml) Wasmtime завантажується з GitHub release URL, а FPC WASI archive - з upstream snapshot URL. Workflow перевіряє версію Wasmtime після інсталяції, але не перевіряє SHA-256 або підпис самого архіву. FPC WASI snapshot також розпаковується без digest/signature gate.

Вплив: скомпрометований upstream asset, CDN або мережевий шлях може підкласти runner-у інший compiler/runtime. Це особливо важливо, бо workflow компілює і виконує код та публікує evidence.

**Пріоритет:** P1.
**Виправлення:** зберігати exact URL, SHA-256 у reviewable manifest, перевіряти `sha256sum --check` до `tar`, а для release path додати signature або provenance attestation.

### F-02 - GitHub Actions зафіксовані на плаваючих major-tags

У workflow використано `actions/checkout@v7`, `actions/upload-artifact@v7`, `actions/download-artifact@v8` і один старіший `actions/checkout@v5`. Major-tag може пересунутися на інший commit. Це не означає, що action зараз шкідливий, але не дає byte-level provenance для CI.

**Пріоритет:** P1 для release/security baseline.
**Виправлення:** повний commit SHA для кожної third-party action із коментарем версії. Додати CI-перевірку, яка відхиляє нові floating refs.

Сильний позитивний момент: embedded FPC artifact у FPC workflow вже має URL і SHA-256, а `tools/pascal/fpc-trunk.lock` містить upstream commit. Цю практику потрібно поширити на WASI path.

## Kernel memory safety

`kernel/src/wsm.kheap.pas` має власні mark/shift/block-map checks і перевіряє nil, overflow базової адреси, мінімальний розмір arena та межі блоку. Це краще, ніж простий bump allocator.

Набір тестів уже перевіряє:

- random allocation/reallocation;
- reuse та double-free;
- nil і foreign pointer;
- unaligned pointer;
- pointer after arena;
- exhaustion;
- повторну ініціалізацію heap.

Пробіл - негативні forged-структури. Тести не демонструють перевірку кожного з таких випадків:

- forged header із недійсним `Mark`;
- forged `Shift` поза `MinShift..MaxShift` через контрольовану підробку;
- pointer у header, але поза повним block end;
- stale pointer після нового розміщення;
- усі комбінації nil/zero/overflow/too-small для `KHeapInit`;
- pointer before/after arena на межі integer overflow.

Оскільки це kernel heap в одному адресному просторі, помилка тут має наслідком kernel crash або corruption. Це поки code-level robustness gap, а не доведена remote-exploitable вразливість.

**Пріоритет:** P1 до розширення драйверів і filesystem.
**Виправлення:** додати host-safe negative tests і центральну функцію перевірки `ArenaStart`, `ArenaEnd`, alignment, header range, mark, shift та block end. Не покладатися лише на `R-`/`Q-` directives.

## Якість коду та тестування

Сильні сторони:

- багато small self-tests замість лише інтеграційного smoke test;
- golden frames та replay-fixtures для UI;
- незалежна перевірка GPT/FAT32 через зовнішні утиліти;
- розділення host/kernel units;
- явні manifest і SHA256SUMS;
- чесні `NOT_TESTED`/`NOT_VERIFIED` стани;
- активна CI-політика не дозволяє непомітно повернути Python або Guix runtime.

Слабкі сторони:

- надзвичайно великий обсяг документації й історичного дерева для pre-alpha runtime;
- частина acceptance-контрактів описує майбутні фази, які ще не підключені до UI або kernel;
- tracked cache/archive payload робить репозиторій важким і збільшує поверхню provenance;
- KOI8-U/UTF-8 working-tree policy ускладнює локальну діагностику: звичайний `sh -n` дає хибні помилки для Bash-скриптів, хоча `bash -n` проходить;
- активний build path залежить від підготовленого FPC toolchain, тому claim "система збирає сама себе" ще сильніший за фактичний стан.

Під час локальної перевірки `bash -n` для shell-файлів пройшов без помилок. Запущені policy-тести `test-channel-auth.sh`, `test-runner-runtime.sh`, `test-fpc-build-concurrency.sh`, `test-apt-sources.sh` і `test-integration-boundary.sh` завершилися успішно. FPC/UI/kernel/QEMU тести не запускалися через відсутність відповідних інструментів у середовищі.

## Документаційні розриви

У поточному дереві `systems/live-compat.scm` відсутній, але три tracked references на нього залишилися:

- `RELEASE-INFO.json`;
- `channels/compatibility.lock.scm`;
- `docs/audit/2026-12-16-static-audit.md`.

Це не підтверджує стару знахідку про default password: старий файл уже вилучений. Але stale reference погіршує provenance і може змусити читача повірити, що compatibility live image ще є активним артефактом.

Рекомендація: замінити посилання на `systems/compatibility.scm`, або явно позначити їх як historical path; додати doc-ownership/check, який забороняє посилання на відсутній active source.

## Ліцензія та походження

Репозиторій правильно розділяє власний код і сторонні компоненти. Кореневий `LICENSE` не оголошує автоматичного переліцензування всього дерева. `REUSE.toml`, `LICENSES/`, `AGENTS.md` і README вимагають зберігати upstream licenses, notices та attribution.

Це правильний підхід для дерева, де присутні FPC, Guix-історія, Nonguix compatibility references, firmware metadata та package artifacts. Водночас назва `LicenseRef-VOLNOSTI` є локальним SPDX LicenseRef, а не стандартним SPDX ID або зовнішньою сертифікацією. Документація це пояснює коректно.

## Пріоритетний план розвитку

### P0 - перед будь-яким довіреним образом

- Прибрати stale references на видалений `systems/live-compat.scm`.
- Додати автоматичну перевірку, що active/release metadata посилається лише на існуючі canonical files.
- Зафіксувати security baseline для CI artifacts: archive digest до розпаковування.

### P1 - перед розширенням kernel runtime

- Pin усі GitHub Actions на commit SHA.
- Додати digest/signature verification для Wasmtime та FPC WASI snapshot.
- Розширити heap negative tests і додати sanitizer-подібні canary checks у hosted self-test.
- Визначити trust policy для unsigned local cache, signed release і remote package.
- Додати openat/dirfd-style file creation або документовано обмежити store trusted-owner boundary.

### P2 - перед production installer design

- Завершити filesystem/store integration у kernel.
- Додати persistence, recovery boot path і transactional generation switching.
- Реалізувати USB, network, audio і GPU paths.
- Побудувати disposable-QEMU installer acceptance із target identity, journal і postconditions.
- Лише після цього проєктувати фізичний APPLY. Фізичний диск не повинен бути першою acceptance-ціллю.

### P3 - перед публічним daily-driver release

- Визначити supported hardware matrix на реальному обладнанні.
- Додати процеси/ізоляцію або чітко обмежити модель довіри на один kernel address space.
- Публікувати release artifacts окремо від історичного Guix compatibility cache.
- Додати security response SLA або прямо залишити pre-alpha disclosure policy.

## Фінальна оцінка

Технічна ідея має внутрішню послідовність: один FPC-стек, власне kernel/UI, Bazar, детерміновані артефакти та evidence-first підхід. Автори добре контролюють межі небезпечних дій і не маскують відсутні можливості під готовий продукт.

Головна проблема не в одному критичному багу. Вона в масштабі системи: уже є 18 тисяч рядків kernel, майже 47 тисяч рядків UI і понад 70 тисяч рядків Pascal tools, тоді як базові OS-функції ще не завершені. Тому найкраща стратегія - звузити active surface, закрити supply-chain і heap gaps, а потім рухатися вертикальними slices: filesystem -> package store -> persistence -> recovery -> QEMU installation. Паралельне розширення драйверів, UI і майбутнього installer APPLY зараз збільшуватиме поверхню невизначеності швидше, ніж реальну користь.

## Джерела

- [Репозиторій і README](https://github.com/juv4uk/wsm-desktop)
- [Архітектура](https://github.com/juv4uk/wsm-desktop/blob/main/docs/ARCHITECTURE.md)
- [FPC-only build](https://github.com/juv4uk/wsm-desktop/blob/main/docs/FPC-ONLY-BUILD.md)
- [Installer UI contract](https://github.com/juv4uk/wsm-desktop/blob/main/docs/INSTALLER-UI.md)
- [Security policy](https://github.com/juv4uk/wsm-desktop/blob/main/SECURITY.md)
- [FPC build workflow](https://github.com/juv4uk/wsm-desktop/blob/main/.github/workflows/fpc-build.yml)
- [FPC WASI workflow](https://github.com/juv4uk/wsm-desktop/blob/main/.github/workflows/fpc-wasi-build.yml)
- [Kernel heap implementation](https://github.com/juv4uk/wsm-desktop/blob/main/kernel/src/wsm.kheap.pas)
- [Kernel heap self-test](https://github.com/juv4uk/wsm-desktop/blob/main/kernel/tests/wsm_kheap_selftest.lpr)
- [Historical static audit](https://github.com/juv4uk/wsm-desktop/blob/main/docs/audit/2026-12-16-static-audit.md)
