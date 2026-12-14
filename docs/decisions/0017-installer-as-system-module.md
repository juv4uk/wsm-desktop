# ADR 0017: інсталятор як модуль цілісної системи «Вишня»

<!-- SPDX-License-Identifier: LicenseRef-Volnist -->

- **Статус:** запропоновано (proposed); потребує рішення власника.
- **Дата:** 2026-12-14.
- **Канонічне завдання:** [#912 — інсталятор як модуль системи](https://github.com/juv4uk/wsm-desktop/issues/912).
- **Системний напрям:** [#948 — єдина UI-система WSM](https://github.com/juv4uk/wsm-desktop/issues/948).
- **Інші frontend-и:** [#10 — CLI, TUI, Calamares](https://github.com/juv4uk/wsm-desktop/issues/10).
- **Документи:** [INSTALLER-UI.md](../INSTALLER-UI.md), [INSTALLER-HANDOFF.md](../INSTALLER-HANDOFF.md), [UI-SYSTEM.md](../UI-SYSTEM.md), [UI-SHORTCUTS.md](../UI-SHORTCUTS.md), [UI-LISA-NOTES.md](../UI-LISA-NOTES.md).
- **Пов'язані ADR:** [0011 — єдина UI-система](0011-unified-ui-system.md), [0012 — FPC IDE під глобальним меню](0012-fpc-ide-under-global-menu.md), [0013 — єдиний стандарт скорочень](0013-single-shortcut-standard.md), [0014 — цілісна система](0014-integral-system.md), [0015 — система керується через UI](0015-no-terminal-gui-managed-system.md), [0016 — програми Вишні як WASM-модулі](0016-programs-as-wasm-modules.md).

## 1. Контекст

WSM Installer працює у межах hardware-first контракту: report обладнання → перевірений hardware profile → target identity → typed partition plan → окрема згода → системний backend → read-only перевірка постумов. Цей ADR описує **вбудований native FPC модуль Вишні**, а не новий backend і не заміну трьох frontend-ів з #10.

Власник визначив Вишню як цілісну систему у стилі першого Macintosh/Toolbox: один системний window manager, одна глобальна стрічка меню, один набір controls, один event loop та внутрішні виклики модулів. Програма не стає клієнтом window server і не створює власну систему введення чи малювання.

У базовій гілці FPC UI уже є:

- vy_wm — системні вікна, глобальне меню, app-owned меню та черга app-команд;
- vy_ctrl — системні діалоги, кнопки, поля, списки, фокус, клавіатура та миша;
- vy_events / vy_core — єдина черга подій і диспетчеризація;
- vy_cmd — системні команди та глобальна політика скорочень;
- vy_frame / vy_text / vy_out — кадр, текст і системний вивід.

Отже, інсталятор може використовувати наявні системні API напряму; йому не потрібні окремі вікна, renderer, event loop, adapter, driver, IPC, pty або ncurses.

## 2. Рішення, яке пропонується

Інсталятор поділяється на чотири внутрішні одиниці:

1. **vy_install.pas** — чиста модель кроків і normalized evidence state; не читає JSON, не відкриває пристрої, не хешує план і не запускає backend.
2. **vy_install_view.pas** — побудова системного TDialog через vy_ctrl; показ report/profile/evidence, причин disabled state та точних plan/consent digest-ів.
3. **vy_install_shell.pas** — додає діалог через vy_wm, оголошує пункти глобального меню активної програми й маршрутизує app-scoped command IDs до моделі.
4. **vy_install_selftest.lpr** — selftest і replay synthetic fixtures; не є production entrypoint Вишні та не створює власного event loop.

Системна оболонка лишається власником lifecycle і event loop. Shell entrypoints — Attach, Refresh, SetEvidence, DispatchAppCommand, ConsumeDialogResult, Detach — викликаються системним host-ом. Сам факт існування entrypoints ще не доводить, що lifecycle інтегрований у кожен production app launch; це окремий пункт приймання та питання власнику в розділі 9.

## 3. Глобальне меню та скорочення

Інсталятор оголошує п'ять семантичних команд:

| Command ID | Назва | Доступність |
| --- | --- | --- |
| installer.back | Назад | якщо існує попередній крок |
| installer.next | Далі | якщо виконані передумови поточного кроку |
| installer.cancel | Скасувати | до завершення сеансу |
| installer.preview | Попередній перегляд | коли наявний report для показу |
| installer.journal | Журнал | коли backend повідомив про наявність журналу |

App-owned command IDs розміщуються у виділеному діапазоні CmdAppBase + 24 + Ord(Command), пунктами меню керує WmAppReplaceMenu, а обрана команда доставляється через WmPostAppCmd / WmTakeAppCmd і InstallerShellDispatchAppCommand. Кнопки системного діалогу повертають той самий command ID.

Відповідно до ADR 0013 **програма заявляє команду, а не клавішу**. Цей модуль не призначає Alt+B/N/C/P/J, не додає власний key parser і не перехоплює глобальні shortcuts. Підказки та системні скорочення належать Вишні. Недоступні пункти меню мають значення MiDisabled; кнопки недоступної дії не додаються до діалогу.

Клавіатура/миша належать vy_ctrl: Tab/Shift+Tab переміщує фокус, Enter активує сфокусовану кнопку, Esc викликає ту саму команду Cancel, що й глобальне меню, миша використовує системний DlgClick.

## 4. Hardware-first evidence gate

Усі стани надходять до FPC як уже нормалізований TInstallerEvidence. Паскаль не читає evidence.json чи JSON Schema та не дублює валідатори.

| Gate | Джерело | Умова |
| --- | --- | --- |
| Report present/fresh | wsm_hwcheck / preflight | report наявний і позначений придатним/свіжим |
| Evidence bundle | wsm_install.profile | wsm-profile-evidence/2 валідований; source/artifact digests перевірено |
| Strict profile match | wsm_install.profile_match | один strict match у matched, без ambiguous/skipped альтернатив |
| Target identity | wsm_install.disk_identity | read-only identity отримана для явно вибраної цілі |
| Plan preview | wsm_install.partition / plan | typed plan доступний як дані |
| Consent metadata | wsm_install.plan_digest / consent | plan_digest, step_index, step_digest і purpose вже сформовані backend-ом |

Відсутній/застарілий report блокує перехід до профілю. Відсутній профіль, без evidence, невалідний bundle, unmatched або ambiguous match переводять profile step лише до діагностичного summary. Валідність evidence bundle сама по собі **не доводить** відповідність поточній машині.

На всіх екранах окремо відображаються:
- підтверджені функції;
- відомі обмеження;
- не оцінювалося.

Ці категорії не зводяться до одного compatibility score. Inventory discovery, PCI/USB ID або driver binding не трактуються як функціональний pass.

## 5. Read-only plan і consent metadata

FPC view показує точні значення, передані backend-ом:

- report ID і schema version;
- profile slug, vendor/model, source digest і strict match details;
- plan digest;
- consent step index, purpose та step digest.

Паскаль не обчислює SHA-256, не створює ConsentGrant, не змінює план і не приймає рішення про згоду. Канонічна перевірка згоди залишається у wsm_install.consent: plan_digest, step_index і step_digest прив'язують підтвердження до конкретного кроку.

Replay runner має власний тимчасовий список подій у пам'яті. Він не читає та не записує append-only backend journal. Справжній journal — тільки wsm_install/journal.py із O_APPEND та fsync.

## 6. Backend і безпека

FPC є UI-модулем, не арбітром безпеки. Він не дублює й не послаблює:

- partition.py — план розбиття як дані;
- install_steps.py — абсолютні інструменти з TRUSTED_TOOLS;
- executor.py — поточний preview-only executor; dry_run=False відхиляється;
- disk_identity.py — повторна ідентифікація цілі перед майбутньою руйнівною фазою;
- consent.py — згода на крок із точними digest;
- journal.py — append-only журнал з fsync;
- verify.py — read-only перевірка постумов, unknown лишається unverified.

У моделі немає APPLY-команди; PreviewOnly завжди True. Навіть exact evidence/profile match і валідний plan не відкривають шлях до APPLY, доки чинний backend preview-only. Цей PR не виконує repartition, formatting, guix system init і не торкається фізичних дисків.

## 7. FPC та інструментальна межа

FPC trunk 3.3.1 закріплений пакетом wsm/packages/fpc-trunk.scm. Наявне середовище оболонки в інших сценаріях використовує FPC 3.2.2; цей ADR не змінює системний compiler package, Guix workflow, substitutes або package archives.

У ui/Makefile є звичайний selftest для наявного FPC і окремий target installer-selftest-331, який вимагає точну версію FPC 3.3.1 та відмовляється використовувати інший компілятор.

## 8. Відношення до ADR 0016 та трьох frontend-ів

ADR 0016 пропонує програми Вишні як WASM-модулі з Toolbox imports; поточний інсталятор реалізований як native FPC unit, що безпосередньо викликає внутрішні модулі. Чи є він затвердженим built-in/native system module exception, чи має бути узгоджений із майбутнім WASM runtime — рішення власника. Цей ADR не винаходить ABI, bridge, transport чи adapter для узгодження.

Цей модуль не скасовує й не замінює CLI, TUI та Calamares, визначені #10. Чи є модуль Вишні додатковим desktop-шляхом, чи частиною одного з трьох frontend-ів, залишається окремим рішенням власника.

## 9. Наслідки, рівень доказу та питання власнику

**Написано:** модель кроків/evidence, системний view через vy_ctrl, shell через vy_wm, global app-menu commands, command dispatch entrypoints, selftest і synthetic replay.

**Перевірено:** лише ті рівні, які підтверджені фактичним CI/log чи локальним запуском. Наявність коду не доводить компіляцію. QEMU TCG/KVM, Guix evaluation і фізичне обладнання — окремі рівні доказу.

**Питання власнику:**

1. Який системний host/lifecycle викликає InstallerShellAttach, Refresh, DispatchAppCommand та ConsumeDialogResult у production session?
2. Чи затверджується native FPC installer як built-in module exception до ADR 0016 про WASM app modules?
3. Чи достатній current report freshness gate для майбутньої фізичної інсталяції, чи потрібна live-session envelope?
4. Які реальні vendor/model evidence bundles першими проходять native Linux functional acceptance?
5. Яке QEMU disposable-image acceptance має бути обов'язковим до майбутнього дозволу на APPLY?
6. Чи має модуль Вишні бути додатковим desktop-потоком чи інтегруватися в один із CLI/TUI/Calamares шляхів #10?

