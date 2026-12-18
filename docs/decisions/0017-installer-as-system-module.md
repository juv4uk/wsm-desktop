# ADR 0017: ╕нсталятор як модуль ц╕л╕сно╖ системи "Вишня"

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

- **Статус:** запропоновано (proposed); потребу╓ р╕шення власника.
- **Дата:** 2026-12-14.
- **Канон╕чне завдання:** [#912 - ╕нсталятор як модуль системи](https://github.com/juv4uk/wsm-desktop/issues/912).
- **Системний напрям:** [#948 - ╓дина UI-система WSM](https://github.com/juv4uk/wsm-desktop/issues/948).
- **╤нш╕ frontend-и:** [#10 - CLI, TUI, Calamares](https://github.com/juv4uk/wsm-desktop/issues/10).
- **Документи:** [INSTALLER-UI.md](../INSTALLER-UI.md), [INSTALLER-HANDOFF.md](../INSTALLER-HANDOFF.md), [UI-SYSTEM.md](../UI-SYSTEM.md), [UI-SHORTCUTS.md](../UI-SHORTCUTS.md), [UI-LISA-NOTES.md](../UI-LISA-NOTES.md).
- **Пов'язан╕ ADR:** [0011 - ╓дина UI-система](0011-unified-ui-system.md), [0012 - FPC IDE п╕д глобальним меню](0012-fpc-ide-under-global-menu.md), [0013 - ╓диний стандарт скорочень](0013-single-shortcut-standard.md), [0014 - ц╕л╕сна система](0014-integral-system.md), [0015 - система керу╓ться через UI](0015-no-terminal-gui-managed-system.md), [0016 - програми Вишн╕ як WASM-модул╕](0016-programs-as-wasm-modules.md), [0018 - екран ╕ масштаб](0018-screen-canvas-and-scale.md).

## 1. Контекст

WSM Installer працю╓ у межах hardware-first контракту: report обладнання -> перев╕рений hardware profile -> target identity -> typed partition plan -> окрема згода -> системний backend -> read-only перев╕рка постумов. Цей ADR опису╓ **вбудований native FPC модуль Вишн╕**, а не новий backend ╕ не зам╕ну трьох frontend-╕в з #10.

Власник визначив Вишню як ц╕л╕сну систему у стил╕ першого Macintosh/Toolbox: один системний window manager, одна глобальна стр╕чка меню, один наб╕р controls, один event loop та внутр╕шн╕ виклики модул╕в. Програма не ста╓ кл╕╓нтом window server ╕ не створю╓ власну систему введення чи малювання.

У базов╕й г╕лц╕ FPC UI уже ╓:

- vy_wm - системн╕ в╕кна, глобальне меню, app-owned меню та черга app-команд;
- vy_ctrl - системн╕ д╕алоги, кнопки, поля, списки, фокус, клав╕атура та миша;
- vy_events / vy_core - ╓дина черга под╕й ╕ диспетчеризац╕я;
- vy_cmd - системн╕ команди та глобальна пол╕тика скорочень;
- vy_frame / vy_text / vy_out - кадр, текст ╕ системний вив╕д.

Отже, ╕нсталятор може використовувати наявн╕ системн╕ API напряму; йому не потр╕бн╕ окрем╕ в╕кна, renderer, event loop, adapter, driver, IPC, pty або ncurses.

## 2. Р╕шення, яке пропону╓ться

╤нсталятор под╕ля╓ться на ш╕сть внутр╕шн╕х одиниць:

1. **vy_install.pas** - чиста модель крок╕в ╕ normalized evidence state; не чита╓ JSON, не в╕дкрива╓ пристро╖, не хешу╓ план ╕ не запуска╓ backend.
2. **vy_install_hw.pas** - типи THwSnapshot/THwDisk ╕ абстрактний THwProvider; TStaticHwProvider використову╓ться лише для синтетичних тест╕в. Production provider належить system host-у й поверта╓ вже нормал╕зован╕ дан╕.
3. **vy_install_dlg.pas** - InstallerBuildStep заповню╓ TDialog на кожному кроц╕; показу╓ source/reason, стор╕нки диск╕в ╕ гейт точно обрано╖ ц╕л╕.
4. **vy_install_shell.pas** - п╕д'╓дну╓ д╕алог до vy_wm, глобального меню й черги app-команд; нада╓ системному host-у read-only ╕ндекс вибору диска.
5. **vy_install_view.pas** - додаткове evidence-view для перев╕рки повного перел╕ку доказ╕в, фокусу й часткового малювання; не створю╓ власного renderer.
6. **vy_install_selftest.lpr** - об'╓днаний selftest ╕ replay synthetic fixtures; не ╓ production entrypoint Вишн╕ та не створю╓ власного event loop.

Системна оболонка лиша╓ться власником lifecycle ╕ event loop. System host перед Attach переда╓ власний THwProvider через InstallerShellSetHardwareFromProvider; модуль зчиту╓ один THwSnapshot ╕ не волод╕╓ provider-ом. Shell entrypoints - Attach, Refresh, SetEvidence, UpdateHardware, SetHardwareFromProvider, SelectedDiskIndex, DispatchAppCommand, ConsumeDialogResult, Detach - викликаються системним host-ом. Сам факт ╕снування entrypoints ще не доводить, що lifecycle ╕нтегрований у кожен production app launch; це окремий пункт приймання та питання власнику в розд╕л╕ 9.

## 3. Глобальне меню та скорочення

╤нсталятор оголошу╓ п'ять семантичних команд:

| Command ID | Назва | Доступн╕сть |
| --- | --- | --- |
| installer.back | Назад | якщо ╕сну╓ попередн╕й крок |
| installer.next | Дал╕ | якщо виконан╕ передумови поточного кроку |
| installer.cancel | Скасувати | до завершення сеансу |
| installer.preview | Попередн╕й перегляд | коли наявний report для показу |
| installer.journal | Журнал | коли backend пов╕домив про наявн╕сть журналу |

App-owned command IDs розм╕щуються у вид╕леному д╕апазон╕ CmdAppBase + 24 + Ord(Command), пунктами меню керу╓ WmAppReplaceMenu, а обрана команда доставля╓ться через WmPostAppCmd / WmTakeAppCmd ╕ InstallerShellDispatchAppCommand. Кнопки системного д╕алогу повертають той самий command ID.

В╕дпов╕дно до ADR 0013 **програма заявля╓ команду, а не клав╕шу**. Цей модуль не признача╓ Alt+B/N/C/P/J, не дода╓ власний key parser ╕ не перехоплю╓ глобальн╕ shortcuts. П╕дказки та системн╕ скорочення належать Вишн╕. Недоступн╕ пункти меню мають значення MiDisabled; коротка причина переда╓ться в Hint (до 31 байта), повна причина показу╓ться в д╕алоз╕; кнопки недоступно╖ д╕╖ не додаються до д╕алогу.

Клав╕атура/миша належать vy_ctrl: Tab/Shift+Tab перем╕щу╓ фокус, Enter активу╓ сфокусовану кнопку, Esc виклика╓ ту саму команду Cancel, що й глобальне меню, миша використову╓ системний DlgClick.

## 4. Hardware-first evidence gate

Ус╕ стани надходять до FPC як уже нормал╕зований TInstallerEvidence. Паскаль не чита╓ evidence.json чи JSON Schema та не дублю╓ вал╕датори.

| Gate | Джерело | Умова |
| --- | --- | --- |
| Report present/fresh | wsm_hwcheck / preflight | report наявний ╕ позначений придатним/св╕жим |
| Evidence bundle | wsm_install.profile | wsm-profile-evidence/2 вал╕дований; source/artifact digests перев╕рено |
| Strict profile match | wsm_install.profile_match | один strict match у matched, без ambiguous/skipped альтернатив |
| Target identity | THwSnapshot + wsm_install.disk_identity | обраний ╕ндекс указу╓ на незн╕мний диск ╕з IdentityEvaluated=True та IdentityMatched=True; backend п╕дтвердив цю саму ц╕ль |
| Plan preview | wsm_install.partition / plan | typed plan доступний як дан╕ |
| Consent metadata | wsm_install.plan_digest / consent | plan_digest, step_index, step_digest ╕ purpose вже сформован╕ backend-ом |

В╕дсутн╕й/застар╕лий report блоку╓ перех╕д до проф╕лю. В╕дсутн╕й проф╕ль, в╕дсутн╕ докази, невал╕дний bundle, unmatched або ambiguous match вимикають "Дал╕" на кроц╕ проф╕лю; користувач бачить причину й може окремо в╕дкрити read-only preview. Вал╕дн╕сть evidence bundle сама по соб╕ **не доводить** в╕дпов╕дн╕сть поточн╕й машин╕.

У THwSnapshot нема╓ значення за замовчуванням "pass": SelectedDiskIndex = -1 означа╓, що ц╕ль не обрано; IdentityEvaluated=False означа╓ "не оц╕нено"; лише окрем╕ true для Evaluated ╕ Matched допускають точну ц╕ль. Вибраний ╕ндекс отриму╓ться системним host-ом через InstallerShellSelectedDiskIndex, перев╕ря╓ться disk_identity.py, а пот╕м поверта╓ться через InstallerShellUpdateHardware ╕ InstallerShellSetEvidence. Shell повторно застосову╓ hardware gate п╕д час dispatch "Дал╕", тому пряме пов╕домлення з системно╖ черги не може об╕йти блокування д╕алогу.

На вс╕х екранах окремо в╕дображаються:
- п╕дтверджен╕ функц╕╖;
- в╕дом╕ обмеження;
- не оц╕нювалося.

Ц╕ категор╕╖ не зводяться до одного compatibility score. Inventory discovery, PCI/USB ID або driver binding не трактуються як функц╕ональний pass.

## 5. Read-only plan ╕ consent metadata

FPC view показу╓ точн╕ значення, передан╕ backend-ом:

- report ID ╕ schema version;
- profile slug, vendor/model, source digest ╕ strict match details;
- в╕дбиток плану;
- ╕ндекс кроку згоди, його призначення та в╕дбиток.

Паскаль не обчислю╓ SHA-256, не створю╓ ConsentGrant, не зм╕ню╓ план ╕ не прийма╓ р╕шення про згоду. Канон╕чна перев╕рка згоди залиша╓ться у wsm_install.consent: plan_digest, step_index ╕ step_digest прив'язують п╕дтвердження до конкретного кроку.

Replay runner ма╓ чотири вбудован╕ синтетичн╕ сценар╕╖ (`no-profile`, `verified-profile`, `no-report`, `disk-mismatch`) ╕ тимчасовий список под╕й у пам'ят╕. В╕н не чита╓ fixture-файл╕в, пристро╖в ╕ не запису╓ append-only backend journal. Справжн╕й journal - т╕льки wsm_install/journal.py ╕з O_APPEND та fsync.

## 6. Backend ╕ безпека

FPC ╓ UI-модулем, не арб╕тром безпеки. В╕н не дублю╓ й не послаблю╓:

- partition.py - план розбиття як дан╕;
- install_steps.py - абсолютн╕ ╕нструменти з TRUSTED_TOOLS;
- executor.py - поточний preview-only executor; dry_run=False в╕дхиля╓ться;
- disk_identity.py - повторна ╕дентиф╕кац╕я ц╕л╕ перед майбутньою руйн╕вною фазою;
- consent.py - згода на крок ╕з точними digest;
- journal.py - append-only журнал з fsync;
- verify.py - read-only перев╕рка постумов, unknown лиша╓ться unverified.

У модел╕ нема╓ APPLY-команди; PreviewOnly завжди True. Нав╕ть exact evidence/profile match ╕ вал╕дний plan не в╕дкривають шлях до APPLY, доки чинний backend preview-only. Цей PR не викону╓ repartition, formatting, guix system init ╕ не торка╓ться ф╕зичних диск╕в.

## 7. FPC та ╕нструментальна межа

FPC trunk 3.3.1 закр╕плений пакетом wsm/packages/fpc-trunk.scm. Наявне середовище оболонки в ╕нших сценар╕ях використову╓ FPC 3.2.2; цей ADR не зм╕ню╓ системний compiler package, Guix workflow, substitutes або package archives.

У ui/Makefile ╓ звичайний selftest для системного FPC та окремий target installer-selftest-331. В╕н вимага╓ точну верс╕ю FPC 3.3.1, комп╕лю╓ в ╕зольований PPU-каталог UI core (vyshnia_m0.lpr), installer runner ╕ self-tests, а пот╕м запуска╓ ╖х та чотири вбудован╕ replay-сценар╕╖. UI-core workflow буду╓ FPC з pinned Guix-рецепта wsm/packages/fpc-trunk.scm через locked channels.lock.scm; цей job ╓ окремим в╕д звичайного FPC 3.2.2 build ╕ не зм╕ню╓ системний Guix package. Його усп╕х ма╓ бути п╕дтверджений exact-head CI run.

## 8. В╕дношення до ADR 0016 та трьох frontend-╕в

ADR 0016 пропону╓ програми Вишн╕ як WASM-модул╕ з Toolbox imports; поточний ╕нсталятор реал╕зований як native FPC unit, що безпосередньо виклика╓ внутр╕шн╕ модул╕. Чи ╓ в╕н затвердженим built-in/native system module exception, чи ма╓ бути узгоджений ╕з майбутн╕м WASM runtime - р╕шення власника. Цей ADR не винаходить ABI, bridge, transport чи adapter для узгодження.

Цей модуль не скасову╓ й не зам╕ню╓ CLI, TUI та Calamares, визначен╕ #10. Чи ╓ модуль Вишн╕ додатковим desktop-шляхом, чи частиною одного з трьох frontend-╕в, залиша╓ться окремим р╕шенням власника.

## 9. Насл╕дки, р╕вень доказу та питання власнику

**Написано:** модель крок╕в/evidence, provider boundary, кроковий TDialog builder через vy_ctrl, системна оболонка через vy_wm, app-menu commands ╕з причинами disabled state, виб╕р ц╕л╕ з backend revalidation, selftest ╕ вбудован╕ replay сценар╕╖ без файлового I/O.

**Перев╕рено:** лише т╕ р╕вн╕, як╕ п╕дтверджен╕ фактичним CI/log чи локальним запуском. Наявн╕сть коду не доводить комп╕ляц╕ю. QEMU TCG/KVM, Guix evaluation ╕ ф╕зичне обладнання - окрем╕ р╕вн╕ доказу.

**Питання власнику:**

1. Який системний host/lifecycle у production session волод╕╓ THwProvider, переда╓ зн╕мки/перев╕рен╕ результати, виклика╓ InstallerShellAttach/Refresh/DispatchAppCommand/ConsumeDialogResult ╕ забира╓ preview/journal requests?
2. Чи затверджу╓ться native FPC installer як built-in module exception до ADR 0016 про WASM app modules?
3. Чи достатн╕й current report freshness gate для майбутньо╖ ф╕зично╖ ╕нсталяц╕╖, чи потр╕бна live-session envelope?
4. Як╕ реальн╕ vendor/model evidence bundles першими проходять native Linux functional acceptance?
5. Яке QEMU disposable-image acceptance ма╓ бути обов'язковим до майбутнього дозволу на APPLY?
6. Чи ма╓ модуль Вишн╕ бути додатковим desktop-потоком чи ╕нтегруватися в один ╕з CLI/TUI/Calamares шлях╕в #10?

