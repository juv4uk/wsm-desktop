# Посл╕довн╕сть встановлення

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **АРХ╤В / LEGACY - стан 2026-12-17.** Цей документ опису╓ попередню Guix System/Linux-libre, Python та/або Calamares/CLI/TUI л╕н╕ю. Ц╕ backend-и, runtime й frontend-и не ╓ активним продуктом, build path, package manager або required CI. Увесь текст нижче, включно з╕ статусами, командами, тестами й вимогами, збережено для ╕стор╕╖ та provenance; в╕н не ╓ чинною специф╕кац╕╓ю й не повинен виконуватися чи в╕дновлюватися.
>
> **Актуальна межа:** user-facing ╕нсталятор - в╕кна FPC ~Вишн╕~; нин╕ це read-only preview без повного production lifecycle та без destructive APPLY на ф╕зичн╕ диски. Див. [INSTALLER-UI.md](INSTALLER-UI.md) та наступн╕ кроки [#1651-#1655](https://github.com/juv4uk/wsm-desktop/issues/1651). Не плутати ц╕ ╕сторичн╕ вимоги з чинною реал╕зац╕╓ю.


- Арх╕вний статус: **Python/Guix планувальник видалено; наведен╕ кроки не виконуються**
- ╤сторичне джерело (вилучено 2026-12-16): `wsm_install/install_steps.py`.
- Тести: `tests/test_install_steps.py` (19)

## Що це

М╕ж ~диск розбито~ ╕ ~Guix пише систему~ ╓ кроки, кожен з яких може з╕псувати
встановлення тихо. Модуль буду╓ ╖хн╕й список як дан╕ - з поясненням нав╕що ╕ з
позначкою, як╕ з них знищують дан╕.

```
partprobe /dev/nvme0n1          # safe
udevadm settle                  # safe
mkfs.ext4 -F /dev/nvme0n1p2     # DESTRUCTIVE
mkfs.fat -F 32 /dev/nvme0n1p1   # DESTRUCTIVE
mount /dev/nvme0n1p2 /mnt       # safe
mkdir -p /mnt/boot/efi          # safe
mount /dev/nvme0n1p1 /mnt/boot/efi
guix system init systems/desktop.scm /mnt
```

## Три помилки, як╕ цей порядок виключа╓

**Форматування застар╕лого вузла.** Ядро не завжди пом╕ча╓ нов╕ розд╕ли. Без
`partprobe` перед `mkfs` можна в╕дформатувати те, чого вже нема╓, або не те.

**Завантажувач на live-систем╕.** ESP треба монтувати **всередину** ц╕л╕
(`/mnt/boot/efi`), а не поруч. ╤накше GRUB ставиться в ESP живо╖ системи, ╕
встановлення ~усп╕шне~, але завантажитись нема з чого.

**Неправильне ╕м'я розд╕лу.** `/dev/sda` + 1 = `/dev/sda1`, але
`/dev/nvme0n1` + 1 = `/dev/nvme0n1p1`. Помилка тут формату╓ **диск** зам╕сть
розд╕лу. ╤м'я обчислю╓ться в одному м╕сц╕ й покрите тестами.

## Чому перший Guix target прийма╓ лише ext4

`systems/desktop.scm` ф╕ксу╓ root filesystem як ext4. Тому перший preview
прийма╓ лише ext4 ╕ в╕дхиля╓ btrfs/xfs: ╕накше планувальник м╕г би
в╕дформатувати root одним типом, тод╕ як Guix target монтував би його як ╕нший.
Це не твердження, що btrfs або xfs техн╕чно непридатн╕. Вони повернуться до
вибору п╕сля реал╕зац╕╖ та перев╕рки versioned Guix system-config generator,
який узгоджу╓ formatter argv, root declaration, package closure та QEMU
acceptance в одному typed contract.

## Чого ще нема╓

- **Виконання.** Модуль не запуска╓ н╕чого; списком команд розпоряджа╓ться
  викликач.
- **Перев╕рки п╕сля кожного кроку.** План не чита╓, що вийшло: чи створився
  розд╕л, чи змонтувався кор╕нь.
- **Перев╕рки, що `guix system init` узагал╕ ╕сну╓ в ц╕й верс╕╖ Guix.** Команда
  в╕дпов╕да╓ документац╕╖, але жодного разу не виконувалась.
- **UUID зам╕сть ╕мен.** `/dev/nvme0n1p2` може стати `/dev/nvme0n2p2` п╕сля
  перезавантаження; для `fstab` ╕ завантажувача потр╕бн╕ UUID, ╕ це окрема
  робота.
- **В╕дкату.** Якщо `guix system init` упав посередин╕ - план в╕дновлення не
  описаний.
