# Діагностика KDE Plasma: рамки вікон і панель завдань

<!-- SPDX-License-Identifier: LicenseRef-Volnist -->

- Канонічний профіль системи: [systems/desktop.scm](../../systems/desktop.scm)
- Пов'язана задача appearance profile: [#531](https://github.com/juv4uk/wsm-desktop/issues/531)
- Пов'язана задача live desktop: [#170](https://github.com/juv4uk/wsm-desktop/issues/170)
- Стан: read-only діагностичний інструмент; runtime-виправлення ще не підтверджене.

## Симптоми — два незалежні підсистемні контракти

1. **Немає заголовка та кнопок вікна.** За це відповідають KWin і plugin оформлення вікон (типово Breeze). Стан треба перевіряти в активній сесії, у `kwinrc` та серед доступних decoration plugins.
2. **Немає відкритих програм на нижній панелі.** За це відповідає Plasma Shell і віджет Task Manager на панелі. Наявність самого `plasma-workspace` ще не доводить, що `plasmashell` запущений і що layout містить Task Manager.

Ці симптоми можуть мати спільну причину — наприклад, неправильний тип сесії або неповний запуск Plasma — але це не можна припускати без runtime evidence. Не лікувати їх лише перевстановленням теми.

## Що перевіряє інструмент

`scripts/diagnose_kde_session.py` читає:

- тип графічної сесії та змінні середовища;
- наявність процесів `plasmashell`, `kwin_wayland` і `kwin_x11` через procfs;
- версії команд KDE, якщо вони доступні;
- вибраний KWin decoration plugin і явні значення кнопок у `kwinrc`;
- наявність panel containment та Task Manager applet у `plasma-org.kde.plasma.desktop-appletsrc`;
- наявність upstream default panel layout template у `XDG_DATA_DIRS`.

Інструмент не змінює конфігурацію, не перезапускає процеси, не викликає root-команди та не виконує вміст Plasma layout scripts.

## Запуск

Із кореня checkout:

```sh
python3 scripts/diagnose_kde_session.py > kde-session-diagnostics.json
```

Файл звіту може містити локальні шляхи та аргументи процесів. Не комітьте його в репозиторій і перед публікацією приберіть приватні шляхи/дані. Достатньо передати відредагований JSON у приватному повідомленні для аналізу.

## Як читати результат

| Ознака | Що це означає | Наступна перевірка |
| --- | --- | --- |
| Немає `kwin_wayland` і `kwin_x11` | У сесії не видно KWin | Перевірити обраний session entry, SDDM і журнали запуску KWin |
| Немає `plasmashell` | Plasma Shell не працює | Перевірити старт Plasma session та помилки QML/plugin loading |
| `NoPlugin=true` у `kwinrc` | Явно вимкнено KWin decoration plugin | Повернути upstream Breeze через System Settings або декларативний default |
| Plugin заданий, але рамок немає | Наявність запису в конфігу не доводить, що plugin завантажився | Перевірити KWin journal і фактичний plugin path/ABI |
| Є panel, але немає Task Manager applet | Layout не містить віджета відкритих вікон | Перевірити default panel template та користувацький applet layout |
| Немає layout-файлу | Можливо, Plasma ще не створила його або використовує default template | Перевірити, чи працює `plasmashell` і чи доступний upstream template |

## Очікувана поведінка WSM

Перш ніж називати KDE профіль готовим, на чистому користувачі в disposable QEMU потрібно перевірити:

- звичайне вікно має заголовок і кнопки Close, Minimize та Maximize/Restore;
- заголовок можна перетягувати, вікно можна змінювати за розміром;
- нижня панель відображає запущені програми та дозволяє перемикатися між ними;
- закриття/згортання/розгортання працює, а повторний вхід не прибирає ці елементи;
- той самий сценарій перевірено окремо для кожного підтримуваного типу сесії.

Це acceptance criteria, а не твердження про вже пройдений runtime test. Не перезаписувати існуючий HOME користувача задля застосування appearance profile: системні defaults мають діяти для нового профілю, а явні user overrides — зберігатися.

## Upstream джерела

- [KDE: Window Decorations](https://docs.kde.org/stable_kf6/en/kwin/kcontrol/kwindecoration/index.html) — plugin, межі та titlebar buttons.
- [KDE: Window Behavior](https://docs.kde.org/stable_kf6/en/kwin/kcontrol/windowbehaviour/index.html) — дії заголовка залежать від нативного KWin.
- [KDE Developer: Plasma templates](https://develop.kde.org/docs/plasma/scripting/templates/) — upstream default panel template `org.kde.plasma.desktop.defaultPanel`.
- [KDE Developer: Plasma themes and plugins](https://develop.kde.org/docs/plasma/) — Breeze реалізує KDecoration2; widgets живуть у Plasma Shell.
- [Guix pinned Plasma package definitions](https://github.com/guix-mirror/guix/blob/4e5195be20d9b124df8a8bb69213412236e4668e/gnu/packages/kde-plasma.scm) — source-level package closure, не доказ runtime.

## Межа висновків

У pinned Guix source `plasma` агрегує Breeze, KWin і Plasma Workspace. Тому перед додаванням випадкових пакетів спершу треба довести, який саме процес або plugin відсутній у runtime. Успішне source evaluation чи наявність пакета не доводить, що KWin/Plasma Shell запустилися або що користувач бачить панель.
