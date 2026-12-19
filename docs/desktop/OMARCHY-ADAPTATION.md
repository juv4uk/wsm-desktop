# Адаптац╕я практик Omarchy для WSM Desktop

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

- Статус: досл╕дження завершено на р╕вн╕ upstream/source audit; runtime/build validation не виконано.
- Issue: [#530](https://github.com/juv4uk/wsm-desktop/issues/530).
- Дата перев╕рки: 2026-11-27.
- Omarchy source snapshot: [`omacom/omarchy` commit `c56cbe9235d9eea93d4963283effca5b980e40ef`](https://github.com/omacom/omarchy/commit/c56cbe9235d9eea93d4963283effca5b980e40ef).
- Guix source snapshot: [`guix-mirror/guix` commit `4e5195be20d9b124df8a8bb69213412236e4668e`](https://github.com/guix-mirror/guix/commit/4e5195be20d9b124df8a8bb69213412236e4668e), той самий commit, що заф╕ксований у `channels.lock.scm`.

## 1. Висновок

**Не переносити Omarchy як desktop stack. Перенести ╖╖ продуктов╕ принципи та вибран╕ UX-практики на вже обраний KDE Plasma 6.**

Omarchy реал╕зу╓ ╕нтегрований desktop shell на одному довгоживучому процес╕ Quickshell: панель, меню, панел╕ швидких д╕й, overlays, спов╕щення, OSD, lock screen та plugins. Це ц╕л╕сний продукт, але його арх╕тектура не ╓ автоматично кращою за KDE ╕ не повинна ставати другим shell у WSM.

У pinned Guix source вже ╓ KDE Plasma 6.5.5, KWin 6.5.5, KScreen 6.5.5, Breeze 6.5.5, System Settings 6.5.5, KRunner Frameworks 6.24.0 та Guix service `plasma-desktop-service-type`. Тому найкоротший ╕ найменш ризиковий шлях - використати Plasma як базову оболонку, а WSM-компоненти додавати лише для ч╕тко доведених прогалин.

Цей висновок узгоджу╓ться з #169/#170: перший desktop target - KDE Plasma 6, backend - GNU Guix, ╕нсталятор - власний WSM frontend. Документ не зм╕ню╓ ц╕ р╕шення.

## 2. Меж╕ доказ╕в

| Р╕вень | Що п╕дтверджено | Чого це НЕ доводить |
| --- | --- | --- |
| Omarchy source | Код ╕ документац╕я з конкретного commit; описан╕ shell, plugins, themes та migrations | Що кожна функц╕я безпомилкова або потр╕бна WSM |
| KDE documentation | Наявн╕ модул╕ й описан╕ користувацьк╕ можливост╕ Plasma | Повед╕нку конкретного WSM build чи Guix package closure |
| Guix pinned source | Пакети та service type оголошен╕ у точн╕й рев╕з╕╖ з WSM lock | Усп╕шний evaluation/build, розм╕р closure, boot або роботу сес╕╖ |
| Runtime / QEMU | Не виконано в межах цього досл╕дження | Не можна заявляти про працездатний desktop ISO |
| Ф╕зичн╕ мон╕тори та H170 | Не тестувалися | Не можна заявляти про п╕дтверджену багатомон╕торн╕сть чи H170 acceptance |

В╕дсутн╕сть runtime evidence познача╓ться як **не перев╕рено**, а не як усп╕х чи несум╕сн╕сть.

## 3. Матриця адаптац╕╖

| Можлив╕сть Omarchy | Що вже ╓ в KDE Plasma | Р╕шення WSM |
| --- | --- | --- |
| ╢дина тема для оболонки та програм | Global Theme, Plasma Style, Application Style, Colors, Fonts, Icons, Cursors; Breeze ╕ Breeze GTK | **Налаштувати upstream.** Визначити один WSM appearance profile, не створювати власний theme engine |
| Панель, системне меню, launcher | Plasma panels/widgets, Application Launcher, KRunner | **Повторно використати.** Не переносити Quickshell bar/menu |
| Швидкий пошук ╕ клав╕атурний запуск | KRunner: запуск програм, пошук, обчислення, desktop actions, plugin runners | **Повторно використати.** Перев╕рити й налаштувати keyboard-first workflow |
| Робоч╕ простори | KWin Virtual Desktops, Activities, Desktop Grid, window rules | **Налаштувати й перев╕рити.** Не ототожнювати Activities з незалежними per-monitor workspaces |
| Незалежн╕ простори на кожному мон╕тор╕ | Plasma/KWin мають virtual desktops ╕ screen-aware window management; повна семантика Omarchy не доведена як екв╕валент | **Runtime spike п╕сля першого ISO.** Перев╕рити KWin на двох/трьох дисплеях; не писати власний compositor |
| Тайловий / floating / scrolling layout на робочий прост╕р | KWin ма╓ window rules, scripts та к╕лька режим╕в керування в╕кнами; точний parity з Omarchy не встановлений | **В╕дкласти.** Спершу оц╕нити KWin scripts та upstream extensions; не додавати Hyprland |
| Спов╕щення, ╕стор╕я, Do Not Disturb | Plasma notifications: history, per-app policy, DND, автоматичне DND п╕д час screen sharing/fullscreen/mirroring, critical notifications | **Повторно використати.** Додаткове групування/snooze оц╕нити окремо за повед╕нковими тестами |
| Control Center | KDE System Settings уже ма╓ Appearance, Workspace, Personalization, Network, Hardware та System Administration modules | **Не дублювати.** WSM дода╓ т╕льки hardware evidence view ╕ нав╕гац╕ю до в╕дпов╕дних KDE modules |
| Панел╕ ауд╕о/мереж╕/Bluetooth/живлення/диспле╖в | Plasma applets та System Settings modules, NetworkManager/PipeWire integration | **Повторно використати.** Власн╕ контролери не створювати без доведено╖ прогалини |
| AI/agent status у панел╕ | Omarchy ма╓ agents widget/panel та ╕нтеграц╕ю з локальними моделями; це UI/╕нтеграц╕я, не доказ безпечного sandbox | **В╕дкласти окремим напрямом.** WSM Agent Hub не повинен бути Quickshell plugin або root-capable shell wrapper |
| Plugin ecosystem | Omarchy ма╓ manifest-based QML plugins у сп╕льному Quickshell process | **Не переносити runtime.** Capability facade не ╓ процесною ╕золяц╕╓ю; WSM extensions мають мати явний trust model |
| М╕грац╕╖ user config | Omarchy ма╓ per-user idempotent migrations ╕з completion state у user state directory | **Перенести принцип.** Не переносити shell scripts; у WSM м╕грувати т╕льки WSM-owned versioned user data, з backup ╕ tests |
| Event-driven updates | Omarchy рекоменду╓ native signals/IPC/file watch зам╕сть polling per widget | **Перенести принцип.** Нов╕ WSM status surfaces мають сп╕льний event source; polling - лише об╜рунтований fallback |
| ╤нсталятор та образи | Omarchy ма╓ власн╕ Arch package/install assumptions | **Не переносити механ╕зм.** Залишити Guix live image та WSM installer contracts #13/#169/#170 |
| Проф╕л╕ програм | Omarchy defaults/menus ╕ Arch packages | **Guix-native проф╕л╕ вже мають власника #149.** Не створювати другий package manager |

## 4. Що саме Omarchy робить добре

### 4.1 Ц╕л╕сн╕сть оформлення

Omarchy theme вплива╓ не лише на шпалеру: upstream опису╓ сп╕льний вигляд desktop, terminal, Neovim, activity screen, Chromium та shell surfaces - bar, menu, notifications, OSD ╕ lock screen. У shell ╓ семантичн╕ токени кольору, типограф╕ки, spacing, control states та motion.

Це сильний продуктовий принцип: користувач обира╓ тему, а не налаштову╓ десяток несум╕сних компонент╕в вручну.

**Адаптац╕я WSM:** один верс╕онований appearance profile, який налаштову╓ штатн╕ механ╕зми Plasma/Qt/GTK та п╕дтримуван╕ application themes. Не гарантувати, що кожна стороння програма автоматично прийме тему. Проф╕ль повинен мати безпечний fallback на Breeze, не переписувати дов╕льн╕ user configs ╕ не встановлювати сторонн╕ теми/плаг╕ни автоматично.

### 4.2 Launcher ╕ клав╕атурна нав╕гац╕я

KRunner уже викону╓ роль ун╕версального keyboard-first entry point: запуск програм, пошук, обчислення, web/bookmark search, desktop actions та розширення через runners. Це значною м╕рою закрива╓ потребу в окремому Omarchy-style launcher.

**Адаптац╕я WSM:** заф╕ксувати рекомендован╕ гаряч╕ клав╕ш╕, налаштувати KRunner runners ╕ перев╕рити укра╖нський вв╕д, focus behavior та доступн╕сть. Власний launcher не створювати, доки тестами не доведено конкретну UX-прогалину.

### 4.3 Робоч╕ простори та диспле╖

Omarchy опису╓ окрем╕ набори workspaces на кожному мон╕тор╕, перемикання в контекст╕ активного дисплея та запам'ятовування набор╕в п╕сля повторного п╕дключення мон╕тора. KDE ма╓ KWin virtual desktops, Activities, screen-aware task switching ╕ KScreen.

Це не означа╓, що модел╕ ╕дентичн╕. Plasma Activities групують desktop containments/widgets, тод╕ як virtual desktops орган╕зують в╕кна. Не можна називати Activities екв╕валентом per-monitor workspace sets.

**Адаптац╕я WSM:** не писати compositor чи window manager. П╕сля #170 зробити вузький runtime spike:
- один мон╕тор, два мон╕тори, три мон╕тори;
- р╕зн╕ розд╕льност╕, scaling та orientation;
- unplug/replug ╕ зм╕на primary display;
- перем╕щення в╕кна м╕ж дисплеями;
- в╕дновлення virtual desktop п╕сля logout/login;
- keyboard-only navigation;
- Wayland session, а X11 - лише якщо в╕н реально входить у п╕дтримуваний проф╕ль.

Поки ц╕ сценар╕╖ не перев╕рен╕, per-monitor behavior ма╓ статус unknown.

### 4.4 Спов╕щення

Plasma вже ма╓ DND, ╕стор╕ю, налаштування per-app/per-service, critical notifications ╕ автоматичне вмикання DND для screen mirroring, screen sharing та fullscreen applications. Omarchy демонстру╓ ц╕кав╕ UX-практики: групування за sender, snooze, history та inline actions.

**Адаптац╕я WSM:** залишити Plasma Notification Manager. На точному Guix build перев╕рити:
- чи групуються повторюван╕ пов╕домлення передбачувано;
- чи можна без втрати зм╕сту в╕дкласти/прибрати пов╕домлення;
- чи збер╕га╓ться ╕стор╕я п╕сля logout/reboot у межах оч╕кувано╖ пол╕тики;
- чи доступн╕ keyboard actions ╕ screen-reader labels;
- чи critical notifications не губляться в DND.

Не зам╕нювати notification daemon лише заради в╕зуально╖ схожост╕. Upstream Omarchy мала публ╕чне пов╕домлення про регрес╕ю групування п╕сля зам╕ни notification backend; це аргумент за regression tests, а не доказ, що ╖╖ реал╕зац╕я загалом непридатна.

### 4.5 Control Center та hardware evidence

KDE System Settings уже розд╕ля╓ appearance, workspace, personalization, network, hardware та system administration. У WSM нема╓ сенсу повторно реал╕зовувати керування мон╕торами, мережею, ауд╕о, Bluetooth, клав╕атурою чи живленням.

**Адаптац╕я WSM:** окремий read-only Hardware Overview (#532) показу╓:
- пристр╕й ╕ його точний identity;
- джерело та час спостереження;
- driver candidate / module availability / actual binding як р╕зн╕ факти;
- firmware presence/load/error як окрем╕ факти;
- функц╕ональн╕ тести й ╖хн╕й scope;
- unknown/not-tested та в╕дом╕ обмеження.

Зм╕ни конф╕гурац╕╖ залишаються в upstream KDE settings або в╕дпов╕дному Guix-owned workflow. Hardware Overview не ста╓ другим system settings backend ╕ не показу╓ один глобальний "compatibility score".

### 4.6 Agent UI та plugins: важливий security boundary

Omarchy ма╓ agent panel та plugin registry з manifest/schema. Однак upstream прямо попереджа╓: third-party QML plugins виконуються в тому самому процес╕ Quickshell; capability-scoped facades - це API boundaries, а не справжня same-process sandbox. Код плаг╕на ма╓ user-level доступ до файл╕в ╕ процес╕в користувача.

Це принципово важливо для WSM. **Не переносити Quickshell plugin runtime ╕ не вважати manifest або capability facade межею безпеки.**

Для майбутнього WSM Agent Hub рекомендована модель:
1. UI - окремий неприв╕лейований кл╕╓нт.
2. Агент - окремий процес/╕зольоване середовище з м╕н╕мальними дозволами.
3. Системн╕ д╕╖ - лише через тип╕зований, allow-listed API.
4. Кожна мутац╕я ма╓ preview, явне п╕дтвердження, журнал та можлив╕сть в╕дмови.
5. Root/system backend не переда╓ агенту дов╕льний shell.
6. Плаг╕ни UI за замовчуванням не отримують доступ до файлово╖ системи, секрет╕в або authentication objects.

У межах #530 це threat-model recommendation; реал╕зац╕я Agent Hub не входить у scope.

### 4.7 М╕грац╕╖ та стан користувача

Omarchy окремо реал╕зу╓ per-user migrations: кожна ма╓ бути idempotent, стан виконання збер╕га╓ться для кожного користувача, а machine-wide repairs не повинн╕ повторно ламати систему. Це корисно, бо пакетне оновлення саме по соб╕ не м╕гру╓ формати user data.

Guix generations керують системними покол╕ннями, але не зам╕нюють м╕грац╕ю файл╕в ╕ формат╕в у HOME.

**Адаптац╕я WSM:** зараз не створювати migration runner. Коли з'явиться перший WSM-owned user config format:
- versioned schema;
- явна migration chain;
- per-user completion state;
- backup перед зм╕ною;
- idempotency та interrupted-run tests;
- нев╕дома верс╕я - fail safely, не переписувати файл;
- жодних shell migrations ╕з конкатенац╕╓ю command strings.

### 4.8 Event-driven UI зам╕сть пост╕йного polling

Omarchy shell guide рекоменду╓ використовувати native service signals, IPC events, file watches та push refresh. Таймер у кожному в╕джет╕ множить процеси й навантаження на к╕льк╕сть мон╕тор╕в; polling лиша╓ться останн╕м засобом.

**Адаптац╕я WSM:** якщо з'являться власн╕ hardware/status indicators, вони мають п╕дписуватися на сп╕льний event source або читати актуальний snapshot. Не запускати privileged probe на кожному tick. Для polling потр╕бн╕ вим╕ряний ╕нтервал, один shared worker, bounded timeout ╕ пояснення, чому нема╓ event source.

## 5. Guix: що перев╕рено на точному lock

У `channels.lock.scm` заф╕ксовано Guix commit:

`4e5195be20d9b124df8a8bb69213412236e4668e`

На ц╕й рев╕з╕╖ у вих╕дному код╕ Guix знайдено так╕ package definitions:

| Пакет / service | Верс╕я в pinned source | Висновок |
| --- | --- | --- |
| `plasma` meta-package | 6.5.5 (верс╕я походить в╕д Breeze) | Aggregate package; м╕стить значний наб╕р Plasma components |
| `plasma-desktop` | 6.5.5 | ╢ definition |
| `plasma-workspace` | 6.5.5 | ╢ definition |
| `kwin` | 6.5.5 | ╢ definition |
| `kscreen` | 6.5.5 | ╢ definition |
| `breeze`, `breeze-gtk` | 6.5.5 | ╢ definitions |
| `system-settings` | 6.5.5 | ╢ definition |
| `plasma-systemmonitor` | 6.5.5 | ╢ definition |
| `krunner` | KDE Frameworks 6.24.0 | ╢ definition |
| `plasma-desktop-service-type` | Guix service | ╢ у `gnu/services/desktop.scm` |

Посилання на точн╕ джерела:
- [Guix KDE Plasma packages at pinned commit](https://github.com/guix-mirror/guix/blob/4e5195be20d9b124df8a8bb69213412236e4668e/gnu/packages/kde-plasma.scm)
- [Guix KDE Frameworks packages at pinned commit](https://github.com/guix-mirror/guix/blob/4e5195be20d9b124df8a8bb69213412236e4668e/gnu/packages/kde-frameworks.scm)
- [Guix desktop services at pinned commit](https://github.com/guix-mirror/guix/blob/4e5195be20d9b124df8a8bb69213412236e4668e/gnu/services/desktop.scm)

У визначенн╕ `plasma-desktop-service-type` видно ╕нтеграц╕ю з polkit, system D-Bus, PAM, udev та system profile. Meta-package `plasma` оголошений як пакет, який використову╓ цей service type; отже, перевага - застосувати штатний Guix service, а не вручну збирати частини desktop ╕з випадкового списку.

**Що не перев╕рено:** Guix evaluation, package closure, усп╕шний build, SDDM/login, Wayland session, hardware acceleration, audio/network applets, system settings runtime та ISO boot. Package definition означа╓ лише наявн╕сть рецепта у pinned source.

М╕н╕мальна наступна перев╕рка ма╓ в╕дбуватися в робот╕ #170 на disposable QEMU image ╕з `guix time-machine -C channels.lock.scm`. Не створювати окремий Guix channel або substitute trust для Omarchy.

## 6. Рекомендована конф╕гурац╕я WSM

### Перший ISO - не розширювати scope

- Дотримуватися #170 та ╕снуючого Guix Plasma service path.
- Використати pinned `plasma` meta-package/service та лише додатков╕ компоненти, необх╕дн╕ для перев╕реного live workflow.
- Перев╕рити SDDM, Wayland session, terminal, file manager, System Settings, network/audio basics та укра╖нську локаль.
- Стартувати з upstream Breeze/стандартного Plasma look; не додавати Quickshell, сторонн╕ теми чи новий plugin runtime.
- Installer лиша╓ться WSM-owned frontend за #13; його system actions не обходять Guix backend.
- Closure size, boot/login evidence та список ф╕зичних тест╕в заф╕ксувати у #170.

### П╕сля першого ISO

1. Appearance profile (#531): узгоджений WSM вигляд на баз╕ Plasma settings.
2. Hardware Overview (#532): read-only evidence surface поверх чинно╖ schema/collector.
3. Multi-monitor UX spike: перев╕рка KWin/KScreen, без власного compositor.
4. Notification behavior tests: перев╕рити фактичну повед╕нку pinned Plasma.
5. Agent Hub design: окрема задача лише п╕сля визначення process isolation, permission model та API contracts.
6. User-data migrations: в╕дкласти до появи реального versioned WSM user artifact.

## 7. Ризики та запоб╕жники

| Ризик | Запоб╕жник |
| --- | --- |
| Дублювання Plasma функц╕й власним shell | Будь-який власний UI ма╓ довести upstream gap |
| QML plugin викону╓ дов╕льний код у довгоживучому процес╕ | Не вважати same-process facade sandbox; не переносити plugin runtime |
| Memory leak або notification regression у custom shell | Не додавати custom shell; behavior tests для вибраних Plasma функц╕й |
| Theme/plugin ╕з нев╕домого git repo | Не встановлювати автоматично; provenance, license, code review |
| Перезапис user settings | Не зм╕нювати файли, як╕ належать користувачу; декларативний проф╕ль з opt-in та fallback |
| Помилков╕ claims про per-monitor workspaces | QEMU multi-head ╕ ф╕зичн╕ display tests окремо |
| Package recipe прийма╓ться за готовий desktop | Не заявляти build/boot без exact-head runtime evidence |
| Agent отриму╓ надм╕рн╕ права | Окремий процес, м╕н╕мальн╕ дозволи, typed API, preview/consent/audit |

## 8. Наступн╕ д╕╖ та власники

| Пр╕оритет | Д╕я | Канон╕чний власник |
| --- | --- | --- |
| P0 | Завершити bootable Plasma live ISO ╕ перев╕рити login/session | #169, #170 |
| P1 | Реал╕зувати власний installer frontend, не зм╕нюючи backend ownership | #13 |
| P1 | Декларативний WSM appearance profile | #531 |
| P1 | Read-only WSM Hardware Overview | #532 |
| P2 | Multi-monitor behavior spike ╕ тестова матриця | Запропонувати вузький issue п╕сля runtime в #170 |
| P2 | Agent Hub threat model/API/process isolation | Створити окрему задачу п╕сля визначення owner-а |
| P2 | User config migration framework | В╕дкласти до появи versioned user artifact |
| Existing | Guix Desktop/Developer/Creator profiles | #149 |
| Existing | Performance baseline | #151 |
| Existing | Hardware evidence/certification semantics | #5, #6, #456 |

## 9. Джерела

### Omarchy - заф╕ксований upstream snapshot

- [Omarchy source commit](https://github.com/omacom/omarchy/commit/c56cbe9235d9eea93d4963283effca5b980e40ef)
- [Omarchy shell architecture, plugins, IPC and trust boundary](https://github.com/omacom/omarchy/blob/c56cbe9235d9eea93d4963283effca5b980e40ef/docs/omarchy-shell.md)
- [Omarchy first-party plugin catalogue](https://github.com/omacom/omarchy/blob/c56cbe9235d9eea93d4963283effca5b980e40ef/shell/plugins/README.md)
- [Omarchy file layout and migration model](https://github.com/omacom/omarchy/blob/c56cbe9235d9eea93d4963283effca5b980e40ef/docs/file-layout.md)
- [Omarchy top bar and panel UX](https://github.com/omacom/omarchy/blob/c56cbe9235d9eea93d4963283effca5b980e40ef/manual/05-the-top-bar.md)
- [Omarchy themes manual](https://omarchy.org/manual/themes/)
- [Omarchy Quickshell development guidance](https://github.com/omacom/omarchy/blob/c56cbe9235d9eea93d4963283effca5b980e40ef/agents/skills/shell-dev.md)
- [Quickshell OOM report #9897](https://github.com/omacom/omarchy/issues/9897) - individual issue report, not proof of universal failure.
- [Notification grouping regression report #10145](https://github.com/omacom/omarchy/issues/10145) - individual regression report, useful as test motivation.

### KDE upstream documentation

- [System Settings modules](https://docs.kde.org/trunk_kf6/en/systemsettings/systemsettings/general.html)
- [KRunner](https://docs.kde.org/stable_kf6/uk/plasma-desktop/plasma-desktop/krunner.html)
- [System Notification Settings](https://docs.kde.org/stable_kf6/en/plasma-workspace/kcontrol/notifications/notifications.pdf)
- [KWin Virtual Desktops](https://docs.kde.org/stable_kf6/en/kwin/kcontrol/desktop/index.html)
- [Plasma Activities](https://docs.kde.org/stable_kf6/en/plasma-desktop/plasma-desktop/activities-interface.html)
- [KWin task switcher and screen filtering](https://docs.kde.org/stable_kf6/en/kwin/kcontrol/kwintabbox/kwintabbox.pdf)

---

**П╕дсумкове р╕шення:** Omarchy - референс UX та ╕нженерних практик, не база WSM Desktop. Перший продукт буду╓мо на Guix + KDE Plasma 6. WSM дода╓ лише власну апаратну доказов╕сть, ╕нтеграц╕ю, безпечн╕ системн╕ контракти та ц╕л╕сний досв╕д; не перепису╓ функц╕╖, як╕ вже п╕дтриму╓ upstream.
