<!-- SPDX-License-Identifier: LicenseRef-Volnist -->

# ADR 0029: межі глобального меню для GTK4

- Статус: **запропоновано** (`proposed`). Потребує рішення власника.
- Дата: 2026-12-15
- Канонічне завдання: [#968](https://github.com/juv4uk/wsm-desktop/issues/968)
- Пов'язане: [ADR 0011](0011-unified-ui-system.md), [ADR 0012](0012-fpc-ide-under-global-menu.md), перехідні AppMenu-задачі [#919–#923](https://github.com/juv4uk/wsm-desktop/issues/919).

## Контекст

Початкове формулювання #968 було надто широким: GTK4 не позбавив застосунки всіх можливостей глобального меню. GTK4 зберігає модель меню `GMenuModel` і API `GtkApplication.set_menubar()`; середовище робочого столу може показати цю модель у власній панелі. Водночас це **не означає**, що кожне GTK4-вікно автоматично має меню або що будь-який GTK4-віджет експортується до Plasma.

Потрібно відокремити три шари:

1. меню, яке сам застосунок надає через GTK API;
2. транспорт GTK/GIO (`org.gtk.Menus` та `org.gtk.Actions`);
3. інтерфейс, який розуміє глобальне меню Plasma (`com.canonical.AppMenu.Registrar` та `com.canonical.dbusmenu`, а на Wayland — відповідний протокол поверхні).

## Підтверджені технічні факти

### 1. GTK4 може надати меню

- `GtkApplication.set_menubar()` приймає `GMenuModel`; документація GTK прямо каже, що меню може відображатися у вікні або вгорі екрана — це вирішує робоче середовище.
- GTK/GIO експортує меню та дії через `org.gtk.Menus` і `org.gtk.Actions`.
- GTK4 має `GtkPopoverMenuBar`, побудований на `GMenuModel`. Якщо застосунок не надає application menubar / відповідну модель меню, міст не може вигадати її за нього.

Джерела: [GtkApplication.set_menubar](https://docs.gtk.org/gtk4/method.Application.set_menubar.html), [GApplication D-Bus API](https://wiki.gnome.org/Projects/GLib/GApplication/DBusAPI), [GtkApplicationWindow](https://docs.gtk.org/gtk4/class.ApplicationWindow.html).

### 2. Plasma 6.5.5 уже має GTK → DBusMenu міст для X11

У KDE `plasma-workspace@v6.5.5` є `gmenu-dbusmenu-proxy`:

- кореневий CMake додає його лише за `WITH_X11`; опція за замовчуванням увімкнена;
- proxy читає GTK-властивості X11-вікон, зокрема `_GTK_UNIQUE_BUS_NAME`, `_GTK_APPLICATION_OBJECT_PATH`, `_GTK_WINDOW_OBJECT_PATH` та шляхи до меню;
- proxy звертається до `org.gtk.Menus` і `org.gtk.Actions`, а KDE-сторона реєструє меню через `com.canonical.AppMenu.Registrar` та `com.canonical.dbusmenu`;
- executable примусово задає `QT_QPA_PLATFORM=xcb` і завершується помилкою, якщо платформа не X11.

Отже, на рівні upstream source GTK application menubar може бути перетворений у формат Plasma **через X11/XCB**. Це не універсальний перехоплювач будь-якого GTK4-віджета.

**Рівень доказу:** source/CMake. Успішна Guix-збірка Plasma 6.5.5 у [PR #925](https://github.com/juv4uk/wsm-desktop/pull/925) перевірила applet metadata, панельний plugin і KDED registrar, але її перевірка вихідних файлів не засвідчила наявність установленого executable `gmenudbusmenuproxy`. Установлення proxy у pinned store та робота у живій сесії тут лишаються `NOT_VERIFIED`.

Джерела: [CMake Plasma 6.5.5](https://github.com/KDE/plasma-workspace/blob/v6.5.5/CMakeLists.txt), [gmenu-dbusmenu-proxy CMake](https://github.com/KDE/plasma-workspace/blob/v6.5.5/gmenu-dbusmenu-proxy/CMakeLists.txt), [main.cpp](https://github.com/KDE/plasma-workspace/blob/v6.5.5/gmenu-dbusmenu-proxy/main.cpp), [MenuProxy](https://github.com/KDE/plasma-workspace/blob/v6.5.5/gmenu-dbusmenu-proxy/menuproxy.cpp).

### 3. Стан GTK4 bridge у pinned Guix та upstream

Pinned Guix channel: `4e5195be20d9b124df8a8bb69213412236e4668e`.

- Пакет `appmenu-gtk-module` у цьому lock — **0.7.6**. Його upstream-дерево містить backend-и `gtk-2.0` та `gtk-3.0`, але не `gtk-4.0`. Саме цей пакет не забезпечує GTK4-модуль.
- GTK4 у тому самому Guix lock — **4.22.1**. Це задовольняє мінімум GTK `>=4.22.0`, оголошений новішим upstream GTK4 backend; отже, версія GTK сама по собі не є перешкодою.
- Upstream `vala-panel-appmenu` має новий GTK4 код у поточній гілці `master`: окремий loader, перехоплення `GtkPopoverMenuBar`, GTK4 backend та KWin Wayland backend, який прив'язує адресу DBusMenu до Wayland surface через `org_kde_kwin_appmenu`.
- Цей код з'явився в комітах 2026-12-14/15 після тегу **26.11.1** (2026-11-22). У тегу 26.11.1 каталогу `src/gtk-4.0` ще немає. Поточний `master` — це кандидат для інтеграції, а не підтверджений release, який постачає pinned Guix.
- GTK4 backend у master вимагає GTK `>=4.22.0`, Wayland client та `appmenu-glib-translator >=26.12`; translator міститься як upstream subproject. Проте жодної успішної збірки цього exact master у Guix або runtime-прийняття в Plasma тут не підтверджено. Стан CI upstream не вдалося верифікувати через відмову GitLab API.

**Висновок:** готовий до вживання в поточному pinned WSM package set GTK4-модуль ще не доведений. Реальний GTK4/KWin Wayland код існує в upstream master, тому стверджувати, що придатного кандидата взагалі немає, також неправильно.

Джерела: [Guix GTK package](https://github.com/guix-mirror/guix/blob/4e5195be20d9b124df8a8bb69213412236e4668e/gnu/packages/gtk.scm), [Guix appmenu package](https://github.com/guix-mirror/guix/blob/4e5195be20d9b124df8a8bb69213412236e4668e/gnu/packages/gtk.scm), [vala-panel-appmenu 0.7.6](https://gitlab.com/vala-panel-project/vala-panel-appmenu/-/tree/0.7.6/subprojects/appmenu-gtk-module/src), [GTK4 master module](https://gitlab.com/vala-panel-project/vala-panel-appmenu/-/tree/master/subprojects/appmenu-gtk-module/src/gtk-4.0), [GTK4 KWin backend](https://gitlab.com/vala-panel-project/vala-panel-appmenu/-/blob/master/subprojects/appmenu-gtk-module/src/platform-kwin.c), [master GTK4 install commit](https://gitlab.com/vala-panel-project/vala-panel-appmenu/-/commit/fb2280c42034e8492d5dda1dbd0190d5dee20820).

## Які програми WSM зачіпає межа

Наявні декларації пакетів не підтверджують, що в базовому робочому столі обов'язково є GTK4-застосунок:

| Склад | Заявлений вміст | Статус щодо GTK4/global menu |
| --- | --- | --- |
| Базовий `desktop` | Plasma, SDDM, мережа, звук і шрифти; окремих GTK4 GUI-застосунків у списку немає | Обов'язкового GTK4-застосунку, який зараз випадає з глобального меню, не встановлено |
| Необов'язковий `creator` | GIMP 3.2.8, Inkscape 1.4.4, Blender 4.5.10, OBS 32.2.2, FFmpeg | Це пропозиція профілю, не встановлений/зібраний набір. У pinned Guix GIMP та Inkscape мають GTK3 inputs; OBS — Qt inputs; Blender має власний UI. Немає підстав називати ці пакети GTK4-застосунками |
| Home | `pavucontrol`, `xdg-utils`, `xdg-desktop-portal`, `xdg-desktop-portal-gtk` | `pavucontrol` — GTK3; portal backend — системний сервіс інтеграції, а не типовий застосунок із глобальним application menu |

`systems/profiles.json` прямо позначає профілі як **proposal — not built, not measured**. Тому цей перелік описує заявлений задум, а не підтверджений runtime package closure. Новий GTK4-застосунок, доданий користувачем або в майбутній профіль, слід оцінювати окремо: чи експортує він application menubar, який display backend використовує і який bridge реально встановлено.

Джерела: [профілі WSM](../../systems/profiles.json), [desktop system](../../systems/desktop.scm), [home profile](../../systems/home.scm), [GIMP Guix recipe](https://github.com/guix-mirror/guix/blob/4e5195be20d9b124df8a8bb69213412236e4668e/gnu/packages/gimp.scm), [Inkscape Guix recipe](https://github.com/guix-mirror/guix/blob/4e5195be20d9b124df8a8bb69213412236e4668e/gnu/packages/inkscape.scm), [OBS Guix recipe](https://github.com/guix-mirror/guix/blob/4e5195be20d9b124df8a8bb69213412236e4668e/gnu/packages/video.scm).

## Рішення (пропозиція)

1. **Не писати власний GTK4 bridge і не змінювати Guix pins у межах #968.** Потреба в обов'язковому GTK4-застосунку для базового Desktop не встановлена.
2. **Не заявляти універсальну підтримку GTK4 Global Menu.** GTK4-застосунок має сам надати GMenuModel/application menubar; це окрема умова від наявності мосту.
3. **X11/XCB:** Plasma 6.5.5 має відповідний upstream proxy для GTK `org.gtk.Menus`; у WSM позначати його роботу як потенційно підтримувану на рівні source, доки package-output і live-session не перевірені.
4. **Wayland:** GTK4/KWin backend у поточному upstream master є реальним кандидатом, але він ще не входить до pinned 0.7.6 і не має тут build/runtime acceptance. Для поточного WSM Wayland GTK4 global menu має статус `NOT_VERIFIED`, а не PASS і не «неможливо».
5. **Зберігати меню всередині вікна як fallback.** Програма не повинна втрачати доступ до команд лише тому, що глобальна панель не отримала її меню.
6. Повернутися до інтеграції кандидата лише після появи відтворюваного release/commit, підтвердженої Guix-збірки, перевірки action activation та оновлення меню, а також окремих runtime-тестів X11 і Wayland щонайменше на двох реальних GTK4-застосунках.

## Межі цього ADR

Це source/package audit, не GUI acceptance. Не виконувалися: збірка upstream master GTK4-модуля, інсталяція його у WSM, QEMU/live Plasma сеанс, перевірка X11/Wayland action lifecycle або physical desktop session. Ці твердження залишаються `NOT_VERIFIED`. Статус ADR — `proposed`; власник затверджує напрям та може змінити його.
