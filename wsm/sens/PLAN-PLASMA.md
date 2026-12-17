# Кандидатний порядок пакунків Plasma 6.5.5 — NOT_VERIFIED

**Джерело каталогу:** `gnu/packages/kde-plasma.scm` на pinned коміті
`4e5195be20d9b124df8a8bb69213412236e4668e`.

**Статус:** наведений порядок є історичним довідковим результатом окремої
Python-моделі. Цей Python-файл видалено: він не виконував SENS і не є
доказом семантики SENS. До запуску `paketnyi-menedzher.lisp` власним
SENS-рантаймом усі числа й порядок нижче мають статус `NOT_VERIFIED`.

**Історичний знімок:** каталог — 65 пакетів і 147 ребер; кандидатний план для
`plasma-workspace` — 20 пакетів, 0 циклів. Це не доказ виконання SENS або
успішної збірки Guix.

## Історичний кандидатний порядок

Залежності раніше за залежних (post-order DFS); порядок не підтверджений
виконанням SENS:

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

## Статус доказу

- Pinned source reference вказує на реальний Guix каталог, але цей файл не
  доводить, що SENS прочитав або обчислив його.
- Python reference, який колись генерував наведений порядок, видалено як
  окрему реалізацію семантики іншою мовою.
- SENS runtime відсутній; виконання `.lisp`, топологічний порядок і відсутність
  циклів лишаються `NOT_VERIFIED`.
- `guix build` не запускався. Цей документ не є доказом BUILD або RELEASE.
