# Детальний статичний аудит `juv4uk/wsm-desktop`

Дата аудиту: 2026-12-16
Перевірений commit: `e2ddfe8` - `fix(ui): повний перелік залежностей для packages-selftest (#1605)`
Репозиторій: https://github.com/juv4uk/wsm-desktop

## 1. Executive summary

`wsm-desktop` - великий pre-alpha проєкт власної Linux-подібної системи, який одночасно містить freestanding UEFI/FPC kernel, UI "Вишня", пакетний менеджер Bazar/NAR, Python-планувальник інсталяції та Guix/legacy compatibility layer. Архітектурно це вже не просто прототип UI: у репозиторії є значний обсяг коду й тестів, формалізовані контракти preview-only інсталятора, перевірки NAR-цілісності, dependency graph, trust receipts, hardware evidence і QEMU acceptance harness.

Головний практичний висновок: **поточний репозиторій не повинен розглядатися як готова ОС або інсталятор для фізичного ПК**. README і roadmap чесно фіксують pre-alpha стан: ядро перевірене в QEMU, а USB, диски, мережа, звук, GPU-драйвери та реальне встановлення ще не реалізовані. Це документовані обмеження, а не приховані дефекти.

Водночас виявлено три суттєві технічні ризики:

1. **MEDIUM/HIGH operational: статичні відомі облікові дані в legacy compatibility live-профілі.** `systems/live-compat.scm` містить SHA-512 crypt для користувача `wsm`, причому коментар прямо вказує пароль `wsm`; користувач має `wheel`, а SDDM налаштований на auto-login. Профіль не є основним free/release шляхом, але його можна зібрати через документований `make check-compatibility-eval` / `make build-compatibility-system`. Якщо такий образ реально завантажити в недовіреній мережі, це дає відомий локальний login із потенційним sudo/root-доступом.
2. **MEDIUM: CI supply-chain gap у WASI workflow.** Wasmtime та FPC WASI snapshot завантажуються через HTTPS `curl`, але у workflow не видно SHA-256, підпису або іншого pin-to-bytes контролю. Перевірка версії Wasmtime підтверджує назву/версію, але не автентичність байтів.
3. **LOW/MEDIUM: allocator contract/robustness gap.** `KMemSize`/`KFreeMem` перетворюють довільний pointer на header і читають `Mark`/`Shift` без перевірки належності pointer арені, вирівнювання, діапазону `Shift` або валідності меж. Self-test добре перевіряє normal use, exhaustion і double-free, але не чужі pointers, forged headers, malformed init чи overflow.

Позитивний висновок: **найнебезпечніша частина - інсталятор - зараз безпечно не виконує destructive дії.** CLI відхиляє `--execute` ще до обробки звіту, executor приймає лише буквальний `dry_run=True`, не містить subprocess/runner, а всі кроки повертаються як `not-run`. Це security control, а не функціональна неповнота, і його не слід "виправляти" шляхом простого увімкнення виконання.

## 2. Scope і методологія

Аудит був статичним і проводився за локальним shallow clone репозиторію на commit `e2ddfe8`. Переглянуто README, AGENTS як проєктний матеріал, архітектурну документацію, roadmap, security/threat-model документи, Makefile, GitHub Actions, Python installer, FPC/Pascal kernel і Bazar/NAR implementation, Scheme profiles та tests/self-tests.

Масштаб дерева на момент аудиту: приблизно 654 файли, 126 Pascal, 166 Python, 26 Scheme, 15 shell; близько 48 292 рядків Pascal, 35 451 Python, 1 871 Scheme, 938 shell, 1 594 YAML і 15 521 Markdown.

Не виконувалися проєктні скрипти, тести, Guix, FPC, kernel, QEMU чи інсталятор. Не проводилися hardware tests, fuzzing, race testing, network interception, binary reproducibility check або penetration test. Тому severity стосується статично підтвердженої поведінки/ризику, а не повного runtime exploitability.

## 3. Findings

| ID | Severity | Finding | Evidence | Impact | Confidence | Remediation |
|---|---|---|---|---|---|---|
| F-01 | **MEDIUM** у поточному репозиторії; **HIGH operational**, якщо образ зібрано й завантажено | Відомий пароль і auto-login у compatibility live profile | `systems/live-compat.scm:278-286` - user `wsm`, коментар `пароль wsm`, SHA-512 crypt, group `wheel`; `:305-309` - SDDM `auto-login-user "wsm"` | Будь-хто, хто знає профіль і має доступ до завантаженого live image/консолі, отримує локальну сесію; `wheel` підвищує наслідки до sudo/root залежно від policy | **High** для наявності credential; **Medium** для reachability, бо profile opt-in/legacy | Видалити password hash з git history або замінити на locked account; вимкнути auto-login або генерувати одноразовий пароль поза репозиторієм; прибрати `wheel` для live user; додати CI policy, яка блокує plaintext-equivalent/default credentials у всіх system profiles |
| F-02 | **MEDIUM** | Незаутентифіковані зовнішні toolchain downloads у WASI CI | `.github/workflows/fpc-wasi-build.yml:46-49` - Wasmtime через `curl`, лише version-prefix check на `:53-57`; `:60-69` - FPC WASI tarball через `curl` без видимого digest/signature check | Compromised mirror, CDN, release asset або MITM через runner/network може підмінити compiler/runtime; CI тоді виконує attacker-controlled toolchain і створює недовірені artifacts/logs | **High** | Додати SHA-256 у versioned manifest, перевіряти `sha256sum --check` до `tar`; краще - signature/provenance verification; зафіксувати exact artifact bytes і оновлювати digest у review |
| F-03 | **LOW/MEDIUM** | Floating major tags у GitHub Actions | `ci.yml:23,28`; `fpc-build.yml:58`; `fpc-wasi-build.yml:38,164`; аналогічно `ui-core.yml`, `bazar.yml`, `agent-audit.yml`, `narinfo-fpc-selftest.yml`, `fpc-package.yml`; переважно `actions/*@v7`, legacy `@v4` | Tag owner/admin change або compromised upstream tag змінює код, який виконується в CI; ризик особливо важливий для release/package workflows | **High** | Pin third-party actions до повних commit SHA; зберігати human-readable version comment; регулярно оновлювати pin окремим review |
| F-04 | **LOW/MEDIUM** | Kernel heap API не перевіряє arbitrary/foreign pointers і init boundaries | `kernel/src/wsm.kheap.pas:50-58` - немає явної перевірки `Arena=nil`, overflow `Arena+Bytes`, мінімального розміру або вирівняної межі; `:67-70` - `BlockOf(P)` лише віднімає header; `:97-102` - dereference mark/shift без range/arena check; `:104-115` - індексація `FreeList[B^.Shift]` | Bad pointer, stale pointer або corrupted header може спричинити page fault, out-of-bounds access, free-list corruption або crash kernel/RTL. Це не доводить remote exploit без attacker-controlled kernel input, але порушує заявлений API contract "чужого ... 0" | **High** для code-level gap; **Low/Medium** для exploitability | Зберігати `ArenaStart`, aligned `ArenaEnd`, перевіряти `P` на alignment/range, header address і block end; валідовувати `Shift in [MinShift..MaxShift]`, mark, block alignment і whole block bounds; у `KHeapInit` reject nil/overflow/too-small; додати negative self-tests |
| F-05 | **LOW/MEDIUM** | Kernel heap self-test не покриває malformed-pointer boundaries | `kernel/tests/wsm_kheap_selftest.lpr:45-113` перевіряє random allocation, reuse, double-free, oversized request, nil, exhaustion; відсутні foreign pointer, unaligned pointer, pointer-before/after arena, forged header, zero/overflow init | Регресія в security boundary може залишитися зеленою; документація API обіцяє відмову на чужому pointer, але test suite це не доводить | **High** | Додати host-safe tests для `KMemSize`/`KFreeMem` з pointer outside arena, `P+1`, header with invalid Shift/Mark; додати `KHeapInit(nil,...)`, zero, overflow і too-small cases; очікувати 0/nil без crash |
| F-06 | **LOW/MEDIUM** | Scheme compatibility profile не є лише недосяжним dead code | `Makefile:115-128` документує окремі `check-compatibility-eval` і `build-compatibility-system`; `tests/test_system_profiles.py`, `tests/test_compatibility_nvidia_overrides.py`, `tests/guix/compatibility-license-evaluation.scm` прямо читають/перевіряють profile | Ризик F-01 реально досяжний для contributor/operator, який запускає opt-in target; одночасно profile не входить у standard free path, що знижує поточну reachability | **High** | Явно класифікувати profile як unsafe demo fixture або видалити default credential; CI має вимагати locked password для всіх образів, включно з opt-in |
| F-07 | **LOW / hardening** | Потенційна TOCTOU поверхня у file-tree operations Bazar | `tools/pascal/bazar_nar.pas:420` створює regular file через `TFileStream.Create(Path, fmCreate)` після name/path checks; `bazar_manager.pas:593-603,667-682` використовує private staging і atomic rename, але не kernel-level openat/O_NOFOLLOW | Для звичайного trusted local store staging design суттєво зменшує ризик. За hostile concurrent writer із правом змінювати staging/parent можливі race між перевіркою та open/create; practical exploitability залежить від ownership/permissions | **Medium** для race surface; **Low** у типовому ownership model | На Unix відкрити файли через `openat` з directory FD, `O_NOFOLLOW|O_CREAT|O_EXCL`, перевіряти `fstat`; зробити staging directory приватним (`0700`) атомарно; чітко документувати trusted-local-store boundary |

### Що НЕ є finding

- `wsm_install/executor.py:157-199` не запускає команди - це **навмисний preview-only control**, не missing security check.
- `wsm_install/cli.py:285-297,508-521` відхиляє `--execute` і вимагає `--preflight --dry-run` - це відповідає `docs/EXECUTOR.md:5-19,44-52`.
- Bazar має сильні позитивні перевірки: NAR depth/node/token limits, portable name grammar, NUL rejection у symlink, deterministic order, full archive/tree hash, staging directories, atomic publication, package ID validation, dependency checks і explicit trusted key directory для Guix signature.
- Відсутність USB, physical disk, network, audio, GPU та real install - документовані pre-alpha limitations у README/roadmap, а не прихований security defect.

## 4. Архітектура та фактична функціональність

Проєкт має кілька шарів із різним ступенем зрілості:

1. **Kernel/boot:** freestanding UEFI kernel на FPC, memory map, IRQ, PS/2 input, PCI/framebuffer і UI integration. Bootloader source fetch pin-нутий до immutable commit, а `kernel/fetch-bootloader.sh` перевіряє Git blob IDs; image build додатково порівнює embedded config і контролює розмір секції.
2. **UI:** "Вишня" має shared host/kernel abstraction і golden-frame/self-test напрям. Це сильна база для deterministic UI, але kernel-side hardware breadth ще обмежена.
3. **Bazar:** NAR pack/unpack, SHA-256, package cards, dependency metadata, hardware variants і trust receipts. Code явно розрізняє hash/size validation та cryptographic signature verification; це хороша модель, бо narinfo hash сам по собі не є автентифікацією.
4. **Installer:** Python planner/observer/report validation генерує typed-ish plan і immutable dry-run handoff. Деструктивний APPLY навмисно відсутній.
5. **Guix/legacy:** у дереві залишаються live/desktop/compatibility Scheme profiles, Guix channel locks і старі напрями. Документація розділяє active FPC/Bazar transition та compatibility path, але великий dual-stack підвищує drift risk.
6. **WASI:** окремий workflow збирає Pascal modules під `wasm32-wasip1` і запускає byte-exact witness. Це хороший conformance gate, але саме його toolchain provenance має F-02.

Фактична функціональність на момент аудиту - **QEMU/host validation, read-only hardware observation, deterministic plan generation, package archive/verification operations і CI self-tests**. Це не готовий desktop OS installer.

## 5. Інсталятор і privilege separation

Перевірений execution flow виглядає коректно fail-closed:

- `cli.py:291-297` відхиляє `args.execute` до frontend selection/report processing.
- `executor.py:157-172` приймає лише буквальне `dry_run is True`; будь-який інший режим дає `execute.apply-disabled`.
- `executor.py:173-199` створює лише `StepResult(status="not-run")`, друкує команду й purpose; subprocess/runner відсутній.
- `docs/EXECUTOR.md:12-19` прямо фіксує відсутність `subprocess`, runner та verifier.
- CLI перевіряє absolute device path, target partition grammar, trusted executable allowlist, device references та відмовляє `--execute` навіть із matching acknowledgement.
- `write-plan` захищено від device nodes, symlinks, `/dev`, `/proc`, `/sys` і aliasing report/schema; write робиться через same-directory temporary + fsync + atomic replace.

Ризик полягає не в тому, що installer зараз небезпечно пише диск, а навпаки - у тому, щоб майбутній APPLY не був доданий як простий прапорець. `docs/EXECUTOR.md:54-75` правильно вимагає target identity, repeated boundary checks, digest-bound consent, closure proof, postconditions, recovery journal і disposable-QEMU acceptance.

## 6. Package manager і NAR security

Bazar має добрий захисний baseline:

- `bazar_nar.pas:17-20` встановлює ліміти depth/nodes/token size.
- `:358-362` відхиляє порожні, `.`, `..`, slash, backslash і NUL у names.
- `:449-452` відхиляє NUL у symlink target.
- `bazar_manager.pas:78-126` відхиляє symlink components у store root.
- `:154-159` lstat-перевіряє, що input archive є regular file, а не FIFO/device/symlink.
- `:593-623` розпаковує у reserved staging directory, перевіряє full tree hash і публікує через rename.
- `:575-617` обробляє collision/race на destination, перевіряючи existing package hash і dependencies.
- `bazar_guix_signature.pas` вимагає explicit trusted key directory; embedded signature field не вважається самодостатньою довірою.

Залишкова F-07 - hardening проти hostile concurrent local writers, не доказ обходу NAR path traversal. У типовій моделі trusted package-store owner поточний staging/atomic-rename design є суттєвим захистом.

## 7. Тести, CI/CD і якість коду

Сильні сторони:

- Python CI має unit/policy tests, schema validation, docs/Scheme/channel/profile checks.
- FPC workflow намагається компілювати всі Pascal programs, окремо перевіряє `WSM_WASI` branch, запускає SHA-256, NAR, partition, dependencies, classification, hardware, preflight, PS/2 і heap self-tests.
- Executor/CLI tests перевіряють `--execute` refusal, device mismatch, malformed argv, absolute allowlist, regular preview output і write-plan protections.
- Kernel heap test перевіряє random load, no cross-object corruption у nominal scenario, reuse, double free, oversized request і exhaustion.
- QEMU runner перевіряє serial markers та UI input/window behavior.

Обмеження:

- Жоден переглянутий тест не доводить повну фізичну hardware compatibility.
- Heap tests не покривають arbitrary pointer/forged header/init overflow (F-05).
- CI action tags floating (F-03).
- WASI workflow приймає compiler/runtime bytes без digest/signature (F-02).
- Channel lock files і Guix introductions є корисним pinning, але `channels/check_channel_auth.py` прямо документує, що криптографічний bootstrap/authentication ще не повністю доведений.
- Розмір і наявність legacy/active paths створюють drift risk: документація має чітко позначати, що саме release-eligible, а що лише opt-in recipe.

## 8. Supply chain, licensing і privacy

### Supply chain

Позитивно: embedded FPC у `fpc-build.yml:182-203` завантажується з release URL разом із explicit SHA-256; local composite FPC action використовує repo-pinned manifest і installer validation; bootloader fetch перевіряє immutable source commit/blob IDs.

Негативно: F-02 і F-03 послаблюють WASI та GitHub Actions trust boundary. Для release-grade CI слід перейти від version/tag semantics до byte-level digest/signature/provenance semantics.

### Licensing

У файлах є SPDX-позначки, окремі license checks і compatibility license evaluation. За цим статичним аудитом не робився повний юридичний license compatibility review всіх upstream/Nonguix компонентів; це окрема задача.

### Privacy

`wsm_hwcheck` за описом read-only: не запускає зовнішні команди, не ходить у мережу й не пише на диск. Однак hardware report може містити serial/board/device identifiers та іншу апаратну ідентифікацію. Перед публікацією fixture, CI artifact або report потрібно мати redaction policy: серійні номери, MAC, UUID, DMI strings і точні storage identifiers мають бути або salted-hash/редаговані, або явно погоджені.

## 9. Пріоритетний план remediation

### P0 - до будь-якого розповсюдження Compatibility image

1. Видалити відомий пароль `wsm` і auto-login із `systems/live-compat.scm`; account lock або ephemeral secret injection.
2. Перевірити git history на інші default credentials, private keys, tokens і password-equivalent hashes.
3. Додати repository-wide CI guard: жоден system profile не може мати відомий/default password або auto-login privileged account без explicit test fixture marker.

### P1 - до довіри CI artifacts

1. Додати digest manifest для Wasmtime і FPC WASI snapshot; перевіряти SHA-256 до розпакування.
2. Pin GitHub Actions до full commit SHA, включно з `checkout`, `setup-python`, `upload-artifact`, `download-artifact`.
3. Для release artifacts додати signature/provenance verification, а не лише version output.
4. Зафіксувати policy, хто і як оновлює digest/action pins.

### P1 - до розширення kernel runtime

1. Посилити `KHeapInit`: nil, overflow, minimum arena, aligned start/end.
2. Посилити `KMemSize`/`KFreeMem`: arena range, alignment, header range, mark, shift range, block end.
3. Додати negative self-tests і перевірити поведінку без crash.
4. Визначити, чи allocator API може бути викликаний із untrusted kernel input; якщо так, підняти severity і додати defensive quarantine/canary strategy.

### P2 - hardening і maintainability

1. Для Bazar Unix file creation перейти на dirfd/openat-style no-follow/exclusive operations, якщо store може бути змінений hostile concurrent process.
2. Розділити active/release/legacy directories або machine-readable manifest їх reachability.
3. Додати release checklist: exact commit, generated artifact hashes, hardware support status, known unsafe profiles.
4. Додати privacy-redaction tests для hardware reports.
5. Поступово прибирати дубльовані legacy paths після того, як replacement має parity та migration notes.

## 10. Фінальний висновок

На перевіреному commit немає підстав називати проєкт готовою до production desktop ОС чи безпечним фізичним інсталятором. Але це **не через прихований destructive installer bug**: installer навмисно і коректно зупиняється на preview, а його privilege-separation design є однією з найсильніших частин репозиторію.

Найважливіше фактичне виправлення - прибрати відомі credentials із compatibility live profile. Другий пріоритет - закрити незахищені toolchain downloads і floating action refs у CI. Третій - формалізувати allocator pointer/bounds contract і додати негативні тести.

Після цих виправлень проєкт матиме значно кращий security baseline для подальшого pre-alpha розвитку. До того часу коректне позиціонування таке: **QEMU/CI-validated pre-alpha system prototype with read-only installer planning and experimental package/kernel components; not for installation on physical computers or exposure as a trusted live image.**

---

## Appendix: ключові evidence locations

- Installer refusal: `wsm_install/cli.py:285-297,508-521`
- Preview-only executor: `wsm_install/executor.py:157-199`
- Executor contract: `docs/EXECUTOR.md:5-19,44-75`
- Default credential/auto-login: `systems/live-compat.scm:278-309`
- Compatibility reachability: `Makefile:115-128`, `tests/test_system_profiles.py`, `tests/test_compatibility_nvidia_overrides.py`
- Unverified WASI downloads: `.github/workflows/fpc-wasi-build.yml:46-69`
- Floating action tags: `.github/workflows/ci.yml:23,28`, `.github/workflows/fpc-build.yml:58`, `.github/workflows/fpc-wasi-build.yml:38,164`
- Allocator init/header access: `kernel/src/wsm.kheap.pas:50-70,97-115`
- Allocator nominal self-test: `kernel/tests/wsm_kheap_selftest.lpr:45-113`
- NAR limits/name/symlink checks: `tools/pascal/bazar_nar.pas:15-20,358-362,373-379,449-452`
- Bazar staging/hash/rename: `tools/pascal/bazar_manager.pas:593-623,654-687`
- Pinned embedded FPC checksum: `.github/workflows/fpc-build.yml:182-203`
