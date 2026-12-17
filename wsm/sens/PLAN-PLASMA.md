# План залежностей Plasma 6.5.5 — обчислено FPC-еталоном моделі

**Джерело каталогу:** `gnu/packages/kde-plasma.scm` на pinned коміті
`4e5195be20d9b124df8a8bb69213412236e4668e`.

**Каталог:** 65 пакетів, 147 ребер.
**План для `plasma-workspace`:** 20 пакетів, циклів: 0.

## Порядок встановлення

Залежності раніше за залежних (post-order DFS):

1. `kdecoration`
2. `breeze`
3. `kglobalacceld`
4. `knighttime`
5. `kpipewire`
6. `layer-shell-qt`
7. `libkscreen`
8. `plasma-activities`
9. `libplasma`
10. `kscreen`
11. `kscreenlocker`
12. `aurorae`
13. `kwin`
14. `libksysguard`
15. `plasma-activities-stats`
16. `plasma-nm`
17. `plasma-pa`
18. `plasma-workspace-wallpapers`
19. `plasma5support`
20. `plasma-workspace`

## Чого цей план НЕ покриває

1. **Qt, KF6, системні бібліотеки.** Вони визначені в інших модулях Guix.
   Ребра до них не включені, бо цільового визначення немає в цьому файлі.
2. **`%base-packages` і `plasma-desktop-service-type`.** Їхній склад —
   окремо, у `gnu/services/desktop.scm`.
3. **Збірку.** `guix build` не запускався: Guix у середовищі немає
   (`command -v guix` → порожньо, сервери Guix не в allowlist).

## Що це доводить

FPC 3.3.1 reference implementation обробляє **внутрішній граф Plasma**,
витягнутий із pinned Guix, і дає порядок без циклів у межах 65 визначень
та 147 ребер цього файлу. Це не доводить виконання `wsm/sens/kataloh-plasma.lisp`
у SENS і не є збіркою Plasma. Це рівень SOURCE + FPC reference execution,
не SENS runtime і не BUILD.
