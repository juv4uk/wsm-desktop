# ADR 0008: Calamares як frontend, WSM як jobmodule

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **SUPERSEDED.** This proposal is historical and is not an active installer frontend. ADR 0017 and the current FPC/Vyshnia implementation supersede this Calamares direction. Do not restore the Calamares job module or Python installer runtime.


- Статус: **скасовано** (р╕шення власника 2026-12-15: Calamares не потр╕бен; ран╕ше proposed)
- Дата: 2026-11-26
- Перегляда╓: [ADR 0006](0006-hardware-first-installer-frontend.md) (власний frontend за формою archinstall)
- Поверта╓ до розгляду: [ADR 0002](0002-calamares-as-installer.md)

## Контекст

ADR 0006 пропонував власний hardware-first frontend, аргументуючи це тим, що
Calamares т╕сно пов'язаний з╕ сво╖м payload ╕ bootloader-ом, а archinstall да╓
найпридатн╕шу форму вза╓мод╕╖.

Цей аргумент виглядав переконливо, доки не з'явився контрприклад.

## Контрприклад: NixOS

NixOS - найближчий родич Guix: та сама декларативна модель, т╕ сам╕ покол╕ння
й в╕дкат, та сама в╕дсутн╕сть класичного пакетного менеджера. ╤ NixOS
**постача╓ граф╕чний ╕нсталятор на Calamares**:

- `nixos/modules/installer/cd-dvd/installation-cd-graphical-calamares.nix`
  п╕дключа╓ `calamares-nixos`, `calamares-nixos-extensions` ╕ autostart;
- Calamares виклика╓ `nixos-generate-config` ╕ збира╓ систему в ц╕льовий диск;
- екран "Partitioning" показу╓, чи ╕нсталятор завантажився в BIOS чи UEFI -
  р╕вно та перев╕рка, яку ми описали в прийманн╕ образу.

Тобто "Calamares прив'язаний до payload" - хибне узагальнення. В╕н прив'язаний
до **модул╕в**, а модул╕ пише той, хто ставить систему. NixOS написав сво╖ й
працю╓.

## Р╕шення

Використовувати Calamares як frontend, а WSM - як jobmodule.

Що це означа╓ конкретно:

| Шар | Хто робить |
| --- | --- |
| Мова, локац╕я, клав╕атура, користувач | Calamares, з коробки |
| Розбиття диска | Calamares (kpmcore), з нашим п╕дтвердженням ц╕л╕ |
| Перев╕рка зал╕за й докази | **WSM**: `wsm-hwcheck`, gate доказ╕в, матчер проф╕лю |
| Виб╕р проф╕лю | **WSM**: Desktop / Compatibility |
| Запис системи | **WSM**: `guix system init` ╕з нашими кроками |

Наш╕ напрацювання - розбиття, посл╕довн╕сть крок╕в, gate доказ╕в, матчер
проф╕лю - стають **бекендом модуля**, а не власним UI. Це не втрата роботи: це
та сама робота, але без написання тисяч рядк╕в Qt.

## Насл╕дки

**Позитивн╕:**

- не пишемо UI, локал╕зац╕ю, екран розбиття й обробку помилок з нуля;
- отриму╓мо перев╕рен╕ сценар╕╖ (erase disk, LUKS, BIOS/UEFI) безкоштовно;
- зб╕г ╕з тим, як це робить ╓диний про╓кт з такою ж арх╕тектурою.

**Негативн╕:**

- залежн╕сть в╕д Qt/KDE-стеку в live-образ╕ (у нас Plasma все одно ╓);
- Calamares - C++/Qt, ╕ його jobmodules - Python: наш код ма╓ пройти через ╖хн╕й
  ╕нтерфейс;
- оновлення Calamares може зламати модуль; потр╕бна перев╕рка на кожн╕й
  ф╕ксован╕й рев╕з╕╖.

## Що це не вир╕шу╓

- **Не ратиф╕ку╓ р╕шення.** Це пропозиц╕я; р╕шення в #10.
- **Не скасову╓ наш╕ модул╕.** `partition.py` та `install_steps.py` лишаються:
  вони ╕ ╓ те, що виклика╓ jobmodule.
- **Не вир╕шу╓ Secure Boot.** NixOS вимага╓ вимкнути його для завантаження
  ╕нсталятора; у нас та сама ситуац╕я, ╕ це окреме завдання.

## Альтернативи, як╕ розглянуто

| Вар╕ант | Чому н╕ |
| --- | --- |
| Власний frontend за формою archinstall (ADR 0006) | UI, локал╕зац╕я, розбиття й обробка помилок - м╕сяц╕ роботи, яку NixOS уже зробив ╕накше |
| Anaconda (Fedora) | прив'язаний до RPM ╕ сво╖х модул╕в, важчий за Calamares |
| YaST / libhd (openSUSE) | найсильн╕ше виявлення зал╕за, але т╕сно пов'язаний з╕ сво╖м payload |
| Т╕льки CLI (`wsm-install`) | залиша╓ться як шлях для досв╕дчених; не може бути ╓диним входом для десктопа |
