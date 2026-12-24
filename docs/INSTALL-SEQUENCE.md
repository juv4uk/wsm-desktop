# Послідовність встановлення

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **АРХІВ / LEGACY - стан 2026-12-17.** Цей документ описує попередню Guix System/Linux-libre, Python та/або Calamares/CLI/TUI лінію. Ці backend-и, runtime й frontend-и не є активним продуктом, build path, package manager або required CI. Увесь текст нижче, включно зі статусами, командами, тестами й вимогами, збережено для історії та provenance; він не є чинною специфікацією й не повинен виконуватися чи відновлюватися.
>
> **Актуальна межа:** user-facing інсталятор - вікна FPC "Вишні"; нині це read-only preview без повного production lifecycle та без destructive APPLY на фізичні диски. Див. [INSTALLER-UI.md](INSTALLER-UI.md) та наступні кроки [#1651-#1655](https://github.com/juv4uk/wsm-desktop/issues/1651). Не плутати ці історичні вимоги з чинною реалізацією.


- Архівний статус: **Python/Guix планувальник видалено; наведені кроки не виконуються**
- Історичне джерело (вилучено 2026-12-16): `wsm_install/install_steps.py`.
- Тести: `tests/test_install_steps.py` (19)

## Що це

Між "диск розбито" і "Guix пише систему" є кроки, кожен з яких може зіпсувати
встановлення тихо. Модуль будує їхній список як дані - з поясненням навіщо і з
позначкою, які з них знищують дані.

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

## Три помилки, які цей порядок виключає

**Форматування застарілого вузла.** Ядро не завжди помічає нові розділи. Без
`partprobe` перед `mkfs` можна відформатувати те, чого вже немає, або не те.

**Завантажувач на live-системі.** ESP треба монтувати **всередину** цілі
(`/mnt/boot/efi`), а не поруч. Інакше GRUB ставиться в ESP живої системи, і
встановлення "успішне", але завантажитись нема з чого.

**Неправильне ім'я розділу.** `/dev/sda` + 1 = `/dev/sda1`, але
`/dev/nvme0n1` + 1 = `/dev/nvme0n1p1`. Помилка тут форматує **диск** замість
розділу. Ім'я обчислюється в одному місці й покрите тестами.

## Чому перший Guix target приймає лише ext4

`systems/desktop.scm` фіксує root filesystem як ext4. Тому перший preview
приймає лише ext4 і відхиляє btrfs/xfs: інакше планувальник міг би
відформатувати root одним типом, тоді як Guix target монтував би його як інший.
Це не твердження, що btrfs або xfs технічно непридатні. Вони повернуться до
вибору після реалізації та перевірки versioned Guix system-config generator,
який узгоджує formatter argv, root declaration, package closure та QEMU
acceptance в одному typed contract.

## Чого ще немає

- **Виконання.** Модуль не запускає нічого; списком команд розпоряджається
  викликач.
- **Перевірки після кожного кроку.** План не читає, що вийшло: чи створився
  розділ, чи змонтувався корінь.
- **Перевірки, що `guix system init` узагалі існує в цій версії Guix.** Команда
  відповідає документації, але жодного разу не виконувалась.
- **UUID замість імен.** `/dev/nvme0n1p2` може стати `/dev/nvme0n2p2` після
  перезавантаження; для `fstab` і завантажувача потрібні UUID, і це окрема
  робота.
- **Відкату.** Якщо `guix system init` упав посередині - план відновлення не
  описаний.
