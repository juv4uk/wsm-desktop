# План залежностей Plasma 6.5.5 - перев╕рено еталонною моделлю FPC

**Джерело каталогу:** `gnu/packages/kde-plasma.scm` на pinned ком╕т╕
`4e5195be20d9b124df8a8bb69213412236e4668e`.

**Каталог:** 65 пакет╕в, 147 ребер.
**План для `plasma-workspace`:** 20 пакет╕в, цикл╕в: 0.

## Порядок встановлення

Залежност╕ ран╕ше за залежних (post-order DFS):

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

## Чого цей план НЕ покрива╓

1. **Qt, KF6, системн╕ б╕бл╕отеки.** Вони визначен╕ в ╕нших модулях Guix.
   Ребра до них не включен╕, бо ц╕льового визначення нема╓ в цьому файл╕.
2. **`%base-packages` ╕ `plasma-desktop-service-type`.** ╥хн╕й склад -
   окремо, у `gnu/services/desktop.scm`.
3. **Зб╕рку.** `guix build` не запускався: Guix у середовищ╕ нема╓
   (`command -v guix` -> порожньо, сервери Guix не в allowlist).

## Меж╕ доказу

Порядок вище отримано незалежною еталонною моделлю на FPC 3.3.1 для
витягнутого графа з pinned Guix. Це перев╕ря╓ алгоритм тополог╕чного обходу
на цих вх╕дних даних, але **не доводить виконання `paketnyi-menedzher.lisp`
у SENS runtime**. SENS runtime не запускався; синтаксис ╕ семантика ц╕╓╖
про╓кц╕╖ залишаються `NOT_VERIFIED`. Реальна зб╕рка Guix також не запускалася.
