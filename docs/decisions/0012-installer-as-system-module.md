# ADR 0012: інсталятор як модуль цілісної системи «Вишня»

<!-- SPDX-License-Identifier: LicenseRef-Volnist -->

- Статус: **proposed** — потребує рішення власника.
- Дата: 2026-12-14
- Пов'язане: ADR 0011, UI-SYSTEM.md, INSTALLER-HANDOFF.md, INSTALLER-UI.md, UI issue #948.

## Контекст

Інсталятор WSM має бути не самостійним застосунком, а модулем цілісної системи «Вишня». Система володіє єдиною стрічкою меню, вікнами, подіями, командами, контролами, діалогами та фокусом. Інсталятор не створює власне вікно, меню, цикл подій, input backend або транспорт.

Це однопроцесна Toolbox-модель: модуль напряму викликає системні бібліотеки. Питання окремих клієнтів, адаптерів і способу підключення програм залишається відкладеним власником згідно з ADR 0011. Принципи Macintosh/Lisa вивчаються й описуються власними словами; код, назви процедур, шрифти й ресурси Apple не копіюються.

## Пропозиція

1. **Інсталятор — in-process модуль «Вишні».** Він надає системі модель кроків, команди та дані; не має власного application loop, меню, вікна чи малювання у framebuffer.
2. **Глобальне меню належить системі.** «Назад», «Далі», «Скасувати», «Попередній перегляд», «Журнал» мають стати stable IDs команд активного модуля. Система відповідає за реєстрацію, гарячі клавіші, диспетчеризацію handler-а та enabled/disabled state. У цьому PR IDs є лише даними моделі, не працездатними app-командами.
3. **Disabled state пояснюється.** Недоступний пункт має бути видимим і вимкненим із причиною, а не прихованим або мовчки проігнорованим.
4. **Клавіатура й миша — системні.** Tab/Shift+Tab переміщують фокус, Enter активує, Esc виконує погоджену дію; миша викликає ті самі системні дії. Інсталятор не дублює input/focus logic.
5. **Кожен крок має повний апаратний контекст.** Показується report ID/schema/source, профіль, стан evidence bundle й observations із джерелом. «Підтверджено», «відоме обмеження» й «не оцінювалося» не змішуються; inventory observation не стає functional pass.
6. **Профіль не є дозволом на запис.** Без профілю/evidence доступний лише preview. Навіть валідний профіль не вмикає APPLY у FPC моделі.
7. **Безпека лишається у Python wsm_install.** FPC не копіює partitioning, trusted tools, disk identity, consent, journal, executor чи postcondition verifier. Він лише відображає їхні типізовані результати, коли системний handoff буде визначено.
8. **Поточний executor не виконує APPLY.** wsm_install/executor.py відхиляє dry_run=False; цей ADR не змінює і не послаблює цю межу.

## Фактичні прогалини Вишні

Огляд Pascal джерел показує:
- vy_cmd може зберегти custom ID, але custom item отримує Action=-1; vy_core.RunAction не викликає handler активного модуля.
- vy_wm має модель menu item і MiDisabled, але не має контракту власника/життєвого циклу команд активного модуля.
- vy_ctrl.pas відсутній; кнопок, полів, списків, діалогів і системної focus-моделі немає.
- kTab, kEnter, kEsc є в vy_events; vy_core не має Tab traversal для controls.
- docs/UI-SHORTCUTS.md, ADR 0013 та ADR 0014 у дереві репозиторію не знайдено. Їхні положення й bindings не домислювати.
- Узгодженого in-process typed call із FPC до Python wsm_install немає.

### Системні API, які потребують окремого рішення

Це пропозиції для ядра Вишні, не оголошення готових процедур:

1. In-process lifecycle активного модуля з owner ID.
2. Реєстр app-команд із owner ID, stable ID, label, enabled state, disabled reason і handler, який диспетчеризується в системній черзі подій.
3. Системний API активного меню, який оновлює пункти та їх disabled state і прибирає їх при деактивації модуля.
4. vy_ctrl: controls, dialogs і системна focus navigation.
5. Typed in-process handoff до Python wsm_install; конкретний механізм не визначений. Не замінювати його socket, vy_proto, PTY, ncurses, shell subprocess чи клієнтським bridge.

Не створювати ці системні API усередині інсталятора. Потрібні окремі системні зміни, їхні ADR та тести.

## FPC-модель цього PR

ui/src/wsm_install_steps.pas — чиста модель п'яти кроків із report/profile/target/layout state, evidence observations та proposed command IDs. Вона не малює, не реєструє команди, не читає пристрої, не викликає backend і не має mode full. Її ModeFor завжди повертає preview-only, а CanApply завжди повертає False.

Self-test перевіряє, що валідний profile/evidence не вмикає APPLY; report, target і layout gates працюють; evidence categories не підвищуються; відсутня команда installer.apply. Це перевірка моделі, не інтегрованого UI.

Запит власника визначає FPC trunk 3.3.1, тоді як наявний Guix UI package/README описує 3.2.2. Цей PR не змінює toolchain або package/workflow і не заявляє перевірений trunk 3.3.1 build.

## Безпека та наслідки

- Жодного APPLY, форматування, repartition, mount чи guix system init не запускається.
- schemas/, wsm_install/, release workflows, substitutes та package archives не змінюються.
- Фізичне обладнання не тестувалося; QEMU acceptance повного UI не виконувався, бо UI API ще відсутні.
- Цей PR дає модель стану та контракт майбутнього системного модуля, не завершений інтерактивний інсталятор.

## Питання до власника

1. Чи підтверджуєте vy_ctrl як системний шар controls, dialogs і focus traversal?
2. Де канонічні тексти ADR 0013 «єдині скорочення» й ADR 0014 «цілісна система»? Чи треба створити їх у цьому репозиторії окремо?
3. Які точні гарячі клавіші належать «Назад», «Далі», «Скасувати», «Попередній перегляд» і «Журнал»?
4. Який in-process API має передавати типізований hardware/profile context та викликати Python wsm_install з FPC?
5. Чи має FPC trunk 3.3.1 стати обов'язковою версією Guix/CI toolchain замість нинішнього 3.2.2?
6. Яке issue є канонічним власником ADR 0012 — #10, #112 чи окреме завдання?
