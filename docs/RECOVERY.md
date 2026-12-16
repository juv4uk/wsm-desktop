# Журнал і відновлення

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **АРХІВ — legacy installer contract (2026-12-16).** Python-модулі `wsm_install/`, runtime launchers і старі frontend-и вилучені. Текст нижче зберігає історичні вимоги, але не описує активний код. Поточний FPC/UI стан: [INSTALLER-UI.md](INSTALLER-UI.md). Не відновлювати старі шляхи або команди.


- Статус: **реалізовано, на реальному диску не запускалось**
- Код: `wsm_install/journal.py` (retired; no native recovery journal exists yet)
- Тести: `tests/test_journal.py` (8)

## Проблема

Виконавець зупиняється на першому збої — це правильно. Але зупинитись не означає
знати: після невдалого `mkfs` диск у стані, який ніхто не записав, і наступна
людина мусить здогадуватись.

## Що робить журнал

Кожен крок записується **двічі** — перед запуском і після — у
`/var/log/wsm-install.jsonl`, з `fsync` після кожного рядка.

Це важливо саме через друге: якщо процес упав між кроками, у файлі лишиться
рядок `step-starting` без `step-finished`. Тобто видно не лише «щось зламалось»,
а **на чому саме**.

Обірваний останній рядок (запис посеред збою) ігнорується при читанні: краще
втратити піврядка, ніж увесь журнал.

## Звіт про відновлення

```sh
wsm-install-agent --recover --plan /var/log/wsm-install.jsonl
```

```
Installation did not complete.

Steps that completed:
  1. /usr/sbin/partprobe /dev/nvme0n1
  2. /usr/bin/udevadm settle

Steps that failed:
  3. /usr/sbin/mkfs.ext4 -F /dev/nvme0n1p2
     reason: disk on fire

Installer stopped: /usr/sbin/mkfs.ext4 ...: disk on fire

What to do next:
  1. Do not rerun the installer on this disk yet.
  2. Inspect it: lsblk, blkid, and check for mounted filesystems.
  3. Filesystems that were formatted hold no data; there is nothing to recover from them.
  4. Once the state is understood, rerun from a known starting point.
```

## Чому журнал, а не відкат

**Відкат напівзаписаного диска загалом неможливий.** Вдавати, що це не так,
гірше, ніж сказати «ось що саме сталося».

Честна дія після невдалого встановлення: знати, що виконалось, перевірити диск і
почати з відомого стану. Журнал — це ще й матеріал для звіту про помилку, з яким
можна щось зробити.

## Чого звіт не робить

**Не каже, що дані врятовані.** Відформатована файлова система не містить даних,
і звіт це прямо пише.

**Не знає про кроки, які не почались.** Якщо журнал обірвався до першого запису,
звіт каже «не припускайте, що диск недоторканий».

## Чого ще немає

- **Запуску на реальному диску.**
- **Перевірки, що журнал справді записався** — якщо `/var/log` недоступний,
  встановлення не зупиняється, а лише втрачає слід.
- **Обертання журналу**: кілька спроб встановлення дописуються в той самий файл.
