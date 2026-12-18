# Детальний статичний аудит `juv4uk/wsm-desktop`

Дата аудиту: 2026-12-16
Перев╕рений commit: `e2ddfe8` - `fix(ui): повний перел╕к залежностей для packages-selftest (#1605)`
Репозитор╕й: https://github.com/juv4uk/wsm-desktop

## 1. Executive summary

`wsm-desktop` - великий pre-alpha про╓кт власно╖ Linux-под╕бно╖ системи, який одночасно м╕стить freestanding UEFI/FPC kernel, UI "Вишня", пакетний менеджер Bazar/NAR, Python-планувальник ╕нсталяц╕╖ та Guix/legacy compatibility layer. Арх╕тектурно це вже не просто прототип UI: у репозитор╕╖ ╓ значний обсяг коду й тест╕в, формал╕зован╕ контракти preview-only ╕нсталятора, перев╕рки NAR-ц╕л╕сност╕, dependency graph, trust receipts, hardware evidence ╕ QEMU acceptance harness.

Головний практичний висновок: **поточний репозитор╕й не повинен розглядатися як готова ОС або ╕нсталятор для ф╕зичного ПК**. README ╕ roadmap чесно ф╕ксують pre-alpha стан: ядро перев╕рене в QEMU, а USB, диски, мережа, звук, GPU-драйвери та реальне встановлення ще не реал╕зован╕. Це документован╕ обмеження, а не прихован╕ дефекти.

Водночас виявлено три сутт╓в╕ техн╕чн╕ ризики:

1. **MEDIUM/HIGH operational: статичн╕ в╕дом╕ обл╕ков╕ дан╕ в legacy compatibility live-проф╕л╕.** `systems/live-compat.scm` м╕стить SHA-512 crypt для користувача `wsm`, причому коментар прямо вказу╓ пароль `wsm`; користувач ма╓ `wheel`, а SDDM налаштований на auto-login. Проф╕ль не ╓ основним free/release шляхом, але його можна з╕брати через документований `make check-compatibility-eval` / `make build-compatibility-system`. Якщо такий образ реально завантажити в недов╕рен╕й мереж╕, це да╓ в╕домий локальний login ╕з потенц╕йним sudo/root-доступом.
2. **MEDIUM: CI supply-chain gap у WASI workflow.** Wasmtime та FPC WASI snapshot завантажуються через HTTPS `curl`, але у workflow не видно SHA-256, п╕дпису або ╕ншого pin-to-bytes контролю. Перев╕рка верс╕╖ Wasmtime п╕дтверджу╓ назву/верс╕ю, але не автентичн╕сть байт╕в.
3. **LOW/MEDIUM: allocator contract/robustness gap.** `KMemSize`/`KFreeMem` перетворюють дов╕льний pointer на header ╕ читають `Mark`/`Shift` без перев╕рки належност╕ pointer арен╕, вир╕внювання, д╕апазону `Shift` або вал╕дност╕ меж. Self-test добре перев╕ря╓ normal use, exhaustion ╕ double-free, але не чуж╕ pointers, forged headers, malformed init чи overflow.

Позитивний висновок: **найнебезпечн╕ша частина - ╕нсталятор - зараз безпечно не викону╓ destructive д╕╖.** CLI в╕дхиля╓ `--execute` ще до обробки зв╕ту, executor прийма╓ лише буквальний `dry_run=True`, не м╕стить subprocess/runner, а вс╕ кроки повертаються як `not-run`. Це security control, а не функц╕ональна неповнота, ╕ його не сл╕д "виправляти" шляхом простого ув╕мкнення виконання.

## 2. Scope ╕ методолог╕я

Аудит був статичним ╕ проводився за локальним shallow clone репозитор╕ю на commit `e2ddfe8`. Переглянуто README, AGENTS як про╓ктний матер╕ал, арх╕тектурну документац╕ю, roadmap, security/threat-model документи, Makefile, GitHub Actions, Python installer, FPC/Pascal kernel ╕ Bazar/NAR implementation, Scheme profiles та tests/self-tests.

Масштаб дерева на момент аудиту: приблизно 654 файли, 126 Pascal, 166 Python, 26 Scheme, 15 shell; близько 48 292 рядк╕в Pascal, 35 451 Python, 1 871 Scheme, 938 shell, 1 594 YAML ╕ 15 521 Markdown.

Не виконувалися про╓ктн╕ скрипти, тести, Guix, FPC, kernel, QEMU чи ╕нсталятор. Не проводилися hardware tests, fuzzing, race testing, network interception, binary reproducibility check або penetration test. Тому severity стосу╓ться статично п╕дтверджено╖ повед╕нки/ризику, а не повного runtime exploitability.

## 3. Findings

| ID | Severity | Finding | Evidence | Impact | Confidence | Remediation |
|---|---|---|---|---|---|---|
| F-01 | **MEDIUM** у поточному репозитор╕╖; **HIGH operational**, якщо образ з╕брано й завантажено | В╕домий пароль ╕ auto-login у compatibility live profile | `systems/live-compat.scm:278-286` - user `wsm`, коментар `пароль wsm`, SHA-512 crypt, group `wheel`; `:305-309` - SDDM `auto-login-user "wsm"` | Будь-хто, хто зна╓ проф╕ль ╕ ма╓ доступ до завантаженого live image/консол╕, отриму╓ локальну сес╕ю; `wheel` п╕двищу╓ насл╕дки до sudo/root залежно в╕д policy | **High** для наявност╕ credential; **Medium** для reachability, бо profile opt-in/legacy | Видалити password hash з git history або зам╕нити на locked account; вимкнути auto-login або генерувати одноразовий пароль поза репозитор╕╓м; прибрати `wheel` для live user; додати CI policy, яка блоку╓ plaintext-equivalent/default credentials у вс╕х system profiles |
| F-02 | **MEDIUM** | Незаутентиф╕кован╕ зовн╕шн╕ toolchain downloads у WASI CI | `.github/workflows/fpc-wasi-build.yml:46-49` - Wasmtime через `curl`, лише version-prefix check на `:53-57`; `:60-69` - FPC WASI tarball через `curl` без видимого digest/signature check | Compromised mirror, CDN, release asset або MITM через runner/network може п╕дм╕нити compiler/runtime; CI тод╕ викону╓ attacker-controlled toolchain ╕ створю╓ недов╕рен╕ artifacts/logs | **High** | Додати SHA-256 у versioned manifest, перев╕ряти `sha256sum --check` до `tar`; краще - signature/provenance verification; заф╕ксувати exact artifact bytes ╕ оновлювати digest у review |
| F-03 | **LOW/MEDIUM** | Floating major tags у GitHub Actions | `ci.yml:23,28`; `fpc-build.yml:58`; `fpc-wasi-build.yml:38,164`; аналог╕чно `ui-core.yml`, `bazar.yml`, `agent-audit.yml`, `narinfo-fpc-selftest.yml`, `fpc-package.yml`; переважно `actions/*@v7`, legacy `@v4` | Tag owner/admin change або compromised upstream tag зм╕ню╓ код, який викону╓ться в CI; ризик особливо важливий для release/package workflows | **High** | Pin third-party actions до повних commit SHA; збер╕гати human-readable version comment; регулярно оновлювати pin окремим review |
| F-04 | **LOW/MEDIUM** | Kernel heap API не перев╕ря╓ arbitrary/foreign pointers ╕ init boundaries | `kernel/src/wsm.kheap.pas:50-58` - нема╓ явно╖ перев╕рки `Arena=nil`, overflow `Arena+Bytes`, м╕н╕мального розм╕ру або вир╕вняно╖ меж╕; `:67-70` - `BlockOf(P)` лише в╕дн╕ма╓ header; `:97-102` - dereference mark/shift без range/arena check; `:104-115` - ╕ндексац╕я `FreeList[B^.Shift]` | Bad pointer, stale pointer або corrupted header може спричинити page fault, out-of-bounds access, free-list corruption або crash kernel/RTL. Це не доводить remote exploit без attacker-controlled kernel input, але порушу╓ заявлений API contract "чужого ... 0" | **High** для code-level gap; **Low/Medium** для exploitability | Збер╕гати `ArenaStart`, aligned `ArenaEnd`, перев╕ряти `P` на alignment/range, header address ╕ block end; вал╕довувати `Shift in [MinShift..MaxShift]`, mark, block alignment ╕ whole block bounds; у `KHeapInit` reject nil/overflow/too-small; додати negative self-tests |
| F-05 | **LOW/MEDIUM** | Kernel heap self-test не покрива╓ malformed-pointer boundaries | `kernel/tests/wsm_kheap_selftest.lpr:45-113` перев╕ря╓ random allocation, reuse, double-free, oversized request, nil, exhaustion; в╕дсутн╕ foreign pointer, unaligned pointer, pointer-before/after arena, forged header, zero/overflow init | Регрес╕я в security boundary може залишитися зеленою; документац╕я API об╕ця╓ в╕дмову на чужому pointer, але test suite це не доводить | **High** | Додати host-safe tests для `KMemSize`/`KFreeMem` з pointer outside arena, `P+1`, header with invalid Shift/Mark; додати `KHeapInit(nil,...)`, zero, overflow ╕ too-small cases; оч╕кувати 0/nil без crash |
| F-06 | **LOW/MEDIUM** | Scheme compatibility profile не ╓ лише недосяжним dead code | `Makefile:115-128` документу╓ окрем╕ `check-compatibility-eval` ╕ `build-compatibility-system`; `tests/test_system_profiles.py`, `tests/test_compatibility_nvidia_overrides.py`, `tests/guix/compatibility-license-evaluation.scm` прямо читають/перев╕ряють profile | Ризик F-01 реально досяжний для contributor/operator, який запуска╓ opt-in target; одночасно profile не входить у standard free path, що знижу╓ поточну reachability | **High** | Явно класиф╕кувати profile як unsafe demo fixture або видалити default credential; CI ма╓ вимагати locked password для вс╕х образ╕в, включно з opt-in |
| F-07 | **LOW / hardening** | Потенц╕йна TOCTOU поверхня у file-tree operations Bazar | `tools/pascal/bazar_nar.pas:420` створю╓ regular file через `TFileStream.Create(Path, fmCreate)` п╕сля name/path checks; `bazar_manager.pas:593-603,667-682` використову╓ private staging ╕ atomic rename, але не kernel-level openat/O_NOFOLLOW | Для звичайного trusted local store staging design сутт╓во зменшу╓ ризик. За hostile concurrent writer ╕з правом зм╕нювати staging/parent можлив╕ race м╕ж перев╕ркою та open/create; practical exploitability залежить в╕д ownership/permissions | **Medium** для race surface; **Low** у типовому ownership model | На Unix в╕дкрити файли через `openat` з directory FD, `O_NOFOLLOW|O_CREAT|O_EXCL`, перев╕ряти `fstat`; зробити staging directory приватним (`0700`) атомарно; ч╕тко документувати trusted-local-store boundary |

### Що НЕ ╓ finding

- `wsm_install/executor.py:157-199` не запуска╓ команди - це **навмисний preview-only control**, не missing security check.
- `wsm_install/cli.py:285-297,508-521` в╕дхиля╓ `--execute` ╕ вимага╓ `--preflight --dry-run` - це в╕дпов╕да╓ `docs/EXECUTOR.md:5-19,44-52`.
- Bazar ма╓ сильн╕ позитивн╕ перев╕рки: NAR depth/node/token limits, portable name grammar, NUL rejection у symlink, deterministic order, full archive/tree hash, staging directories, atomic publication, package ID validation, dependency checks ╕ explicit trusted key directory для Guix signature.
- В╕дсутн╕сть USB, physical disk, network, audio, GPU та real install - документован╕ pre-alpha limitations у README/roadmap, а не прихований security defect.

## 4. Арх╕тектура та фактична функц╕ональн╕сть

Про╓кт ма╓ к╕лька шар╕в ╕з р╕зним ступенем зр╕лост╕:

1. **Kernel/boot:** freestanding UEFI kernel на FPC, memory map, IRQ, PS/2 input, PCI/framebuffer ╕ UI integration. Bootloader source fetch pin-нутий до immutable commit, а `kernel/fetch-bootloader.sh` перев╕ря╓ Git blob IDs; image build додатково пор╕вню╓ embedded config ╕ контролю╓ розм╕р секц╕╖.
2. **UI:** "Вишня" ма╓ shared host/kernel abstraction ╕ golden-frame/self-test напрям. Це сильна база для deterministic UI, але kernel-side hardware breadth ще обмежена.
3. **Bazar:** NAR pack/unpack, SHA-256, package cards, dependency metadata, hardware variants ╕ trust receipts. Code явно розр╕зня╓ hash/size validation та cryptographic signature verification; це хороша модель, бо narinfo hash сам по соб╕ не ╓ автентиф╕кац╕╓ю.
4. **Installer:** Python planner/observer/report validation генеру╓ typed-ish plan ╕ immutable dry-run handoff. Деструктивний APPLY навмисно в╕дсутн╕й.
5. **Guix/legacy:** у дерев╕ залишаються live/desktop/compatibility Scheme profiles, Guix channel locks ╕ стар╕ напрями. Документац╕я розд╕ля╓ active FPC/Bazar transition та compatibility path, але великий dual-stack п╕двищу╓ drift risk.
6. **WASI:** окремий workflow збира╓ Pascal modules п╕д `wasm32-wasip1` ╕ запуска╓ byte-exact witness. Це хороший conformance gate, але саме його toolchain provenance ма╓ F-02.

Фактична функц╕ональн╕сть на момент аудиту - **QEMU/host validation, read-only hardware observation, deterministic plan generation, package archive/verification operations ╕ CI self-tests**. Це не готовий desktop OS installer.

## 5. ╤нсталятор ╕ privilege separation

Перев╕рений execution flow вигляда╓ коректно fail-closed:

- `cli.py:291-297` в╕дхиля╓ `args.execute` до frontend selection/report processing.
- `executor.py:157-172` прийма╓ лише буквальне `dry_run is True`; будь-який ╕нший режим да╓ `execute.apply-disabled`.
- `executor.py:173-199` створю╓ лише `StepResult(status="not-run")`, друку╓ команду й purpose; subprocess/runner в╕дсутн╕й.
- `docs/EXECUTOR.md:12-19` прямо ф╕ксу╓ в╕дсутн╕сть `subprocess`, runner та verifier.
- CLI перев╕ря╓ absolute device path, target partition grammar, trusted executable allowlist, device references та в╕дмовля╓ `--execute` нав╕ть ╕з matching acknowledgement.
- `write-plan` захищено в╕д device nodes, symlinks, `/dev`, `/proc`, `/sys` ╕ aliasing report/schema; write робиться через same-directory temporary + fsync + atomic replace.

Ризик поляга╓ не в тому, що installer зараз небезпечно пише диск, а навпаки - у тому, щоб майбутн╕й APPLY не був доданий як простий прапорець. `docs/EXECUTOR.md:54-75` правильно вимага╓ target identity, repeated boundary checks, digest-bound consent, closure proof, postconditions, recovery journal ╕ disposable-QEMU acceptance.

## 6. Package manager ╕ NAR security

Bazar ма╓ добрий захисний baseline:

- `bazar_nar.pas:17-20` встановлю╓ л╕м╕ти depth/nodes/token size.
- `:358-362` в╕дхиля╓ порожн╕, `.`, `..`, slash, backslash ╕ NUL у names.
- `:449-452` в╕дхиля╓ NUL у symlink target.
- `bazar_manager.pas:78-126` в╕дхиля╓ symlink components у store root.
- `:154-159` lstat-перев╕ря╓, що input archive ╓ regular file, а не FIFO/device/symlink.
- `:593-623` розпакову╓ у reserved staging directory, перев╕ря╓ full tree hash ╕ публ╕ку╓ через rename.
- `:575-617` обробля╓ collision/race на destination, перев╕ряючи existing package hash ╕ dependencies.
- `bazar_guix_signature.pas` вимага╓ explicit trusted key directory; embedded signature field не вважа╓ться самодостатньою дов╕рою.

Залишкова F-07 - hardening проти hostile concurrent local writers, не доказ обходу NAR path traversal. У типов╕й модел╕ trusted package-store owner поточний staging/atomic-rename design ╓ сутт╓вим захистом.

## 7. Тести, CI/CD ╕ як╕сть коду

Сильн╕ сторони:

- Python CI ма╓ unit/policy tests, schema validation, docs/Scheme/channel/profile checks.
- FPC workflow намага╓ться комп╕лювати вс╕ Pascal programs, окремо перев╕ря╓ `WSM_WASI` branch, запуска╓ SHA-256, NAR, partition, dependencies, classification, hardware, preflight, PS/2 ╕ heap self-tests.
- Executor/CLI tests перев╕ряють `--execute` refusal, device mismatch, malformed argv, absolute allowlist, regular preview output ╕ write-plan protections.
- Kernel heap test перев╕ря╓ random load, no cross-object corruption у nominal scenario, reuse, double free, oversized request ╕ exhaustion.
- QEMU runner перев╕ря╓ serial markers та UI input/window behavior.

Обмеження:

- Жоден переглянутий тест не доводить повну ф╕зичну hardware compatibility.
- Heap tests не покривають arbitrary pointer/forged header/init overflow (F-05).
- CI action tags floating (F-03).
- WASI workflow прийма╓ compiler/runtime bytes без digest/signature (F-02).
- Channel lock files ╕ Guix introductions ╓ корисним pinning, але `channels/check_channel_auth.py` прямо документу╓, що криптограф╕чний bootstrap/authentication ще не повн╕стю доведений.
- Розм╕р ╕ наявн╕сть legacy/active paths створюють drift risk: документац╕я ма╓ ч╕тко позначати, що саме release-eligible, а що лише opt-in recipe.

## 8. Supply chain, licensing ╕ privacy

### Supply chain

Позитивно: embedded FPC у `fpc-build.yml:182-203` завантажу╓ться з release URL разом ╕з explicit SHA-256; local composite FPC action використову╓ repo-pinned manifest ╕ installer validation; bootloader fetch перев╕ря╓ immutable source commit/blob IDs.

Негативно: F-02 ╕ F-03 послаблюють WASI та GitHub Actions trust boundary. Для release-grade CI сл╕д перейти в╕д version/tag semantics до byte-level digest/signature/provenance semantics.

### Licensing

У файлах ╓ SPDX-позначки, окрем╕ license checks ╕ compatibility license evaluation. За цим статичним аудитом не робився повний юридичний license compatibility review вс╕х upstream/Nonguix компонент╕в; це окрема задача.

### Privacy

`wsm_hwcheck` за описом read-only: не запуска╓ зовн╕шн╕ команди, не ходить у мережу й не пише на диск. Однак hardware report може м╕стити serial/board/device identifiers та ╕ншу апаратну ╕дентиф╕кац╕ю. Перед публ╕кац╕╓ю fixture, CI artifact або report потр╕бно мати redaction policy: сер╕йн╕ номери, MAC, UUID, DMI strings ╕ точн╕ storage identifiers мають бути або salted-hash/редагован╕, або явно погоджен╕.

## 9. Пр╕оритетний план remediation

### P0 - до будь-якого розповсюдження Compatibility image

1. Видалити в╕домий пароль `wsm` ╕ auto-login ╕з `systems/live-compat.scm`; account lock або ephemeral secret injection.
2. Перев╕рити git history на ╕нш╕ default credentials, private keys, tokens ╕ password-equivalent hashes.
3. Додати repository-wide CI guard: жоден system profile не може мати в╕домий/default password або auto-login privileged account без explicit test fixture marker.

### P1 - до дов╕ри CI artifacts

1. Додати digest manifest для Wasmtime ╕ FPC WASI snapshot; перев╕ряти SHA-256 до розпакування.
2. Pin GitHub Actions до full commit SHA, включно з `checkout`, `setup-python`, `upload-artifact`, `download-artifact`.
3. Для release artifacts додати signature/provenance verification, а не лише version output.
4. Заф╕ксувати policy, хто ╕ як оновлю╓ digest/action pins.

### P1 - до розширення kernel runtime

1. Посилити `KHeapInit`: nil, overflow, minimum arena, aligned start/end.
2. Посилити `KMemSize`/`KFreeMem`: arena range, alignment, header range, mark, shift range, block end.
3. Додати negative self-tests ╕ перев╕рити повед╕нку без crash.
4. Визначити, чи allocator API може бути викликаний ╕з untrusted kernel input; якщо так, п╕дняти severity ╕ додати defensive quarantine/canary strategy.

### P2 - hardening ╕ maintainability

1. Для Bazar Unix file creation перейти на dirfd/openat-style no-follow/exclusive operations, якщо store може бути зм╕нений hostile concurrent process.
2. Розд╕лити active/release/legacy directories або machine-readable manifest ╖х reachability.
3. Додати release checklist: exact commit, generated artifact hashes, hardware support status, known unsafe profiles.
4. Додати privacy-redaction tests для hardware reports.
5. Поступово прибирати дубльован╕ legacy paths п╕сля того, як replacement ма╓ parity та migration notes.

## 10. Ф╕нальний висновок

На перев╕реному commit нема╓ п╕дстав називати про╓кт готовою до production desktop ОС чи безпечним ф╕зичним ╕нсталятором. Але це **не через прихований destructive installer bug**: installer навмисно ╕ коректно зупиня╓ться на preview, а його privilege-separation design ╓ одн╕╓ю з найсильн╕ших частин репозитор╕ю.

Найважлив╕ше фактичне виправлення - прибрати в╕дом╕ credentials ╕з compatibility live profile. Другий пр╕оритет - закрити незахищен╕ toolchain downloads ╕ floating action refs у CI. Трет╕й - формал╕зувати allocator pointer/bounds contract ╕ додати негативн╕ тести.

П╕сля цих виправлень про╓кт матиме значно кращий security baseline для подальшого pre-alpha розвитку. До того часу коректне позиц╕онування таке: **QEMU/CI-validated pre-alpha system prototype with read-only installer planning and experimental package/kernel components; not for installation on physical computers or exposure as a trusted live image.**

---

## Appendix: ключов╕ evidence locations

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
