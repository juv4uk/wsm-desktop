# Ручний QEMU harness для WSM installer

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **АРХ╤В / LEGACY - стан 2026-12-17.** Цей документ опису╓ попередню Guix System/Linux-libre та Python/Calamares ╕нсталяц╕йну л╕н╕ю. Вона не ╓ активною ОС, build backend, package manager, runtime або required CI. Наведен╕ команди, конф╕гурац╕╖ та acceptance-критер╕╖ збережен╕ лише як ╕сторичн╕ докази й provenance; не виконувати ╖х як поточн╕ ╕нструкц╕╖ та не в╕дновлювати старий шлях.
>
> **Поточна реальн╕сть:** активна система - FPC UEFI kernel + UI ~Вишня~ + Bazar + WASM/WASI. ╤нсталятор доступний лише як FPC GUI preview без повного production lifecycle ╕ без ф╕зичного APPLY. Див. [INSTALLER-UI.md](INSTALLER-UI.md), [FPC-ONLY-BUILD.md](FPC-ONLY-BUILD.md) та [ROADMAP.md](ROADMAP.md).

- Арх╕вний статус: **ручний Python harness для попереднього live ISO; не ╓ required acceptance активного FPC kernel build**
- Реал╕зац╕я: `scripts/qemu_boot_smoke.py`
- Ручн╕ guest checks: [testing/QEMU-GUEST-CI.md](testing/QEMU-GUEST-CI.md)

## Що робить harness

Project harness прийма╓ наявний ISO-файл, перев╕ря╓ обмеження диска/RAM/CPU/часу, створю╓ новий qcow2 у тимчасовому каталоз╕ й запуска╓ QEMU з TCG та вимкненою мережею. За потреби можна вимагати точний boot marker.

Serial stdout ╕ QEMU stderr читаються паралельно в буфери обмеженого розм╕ру. JSON-зв╕т м╕стить хв╕ст виводу, к╕льк╕сть побачених байт╕в ╕ прапорц╕ обр╕зання. Marker шука╓ться в усьому serial stream, нав╕ть якщо його байти вже не входять у збережений хв╕ст. П╕сля timeout процес QEMU завершу╓ться, а потоки закриваються.

Блоков╕ пристро╖ передаються через структурован╕ QEMU `-blockdev` arguments. Host block devices не п╕дключаються. Нема╓ USB/GPU passthrough, shared folders або EFI variable store.

## Ручний запуск

```sh
python scripts/qemu_boot_smoke.py --help
python scripts/qemu_boot_smoke.py --iso /absolute/path/to/image.iso
```

Для повного набору disposable guest checks:

```sh
make qemu-acceptance-manual
```

Ц╕ перев╕рки не запускаються автоматично в GitHub Actions. Hosted CI обмежений швидкими unit/policy tests, документац╕╓ю та структурними channel checks.

## Що означа╓ усп╕х

Усп╕шний generic guest boot доводить, що конкретне ядро та init-процес запустилися п╕д QEMU TCG. Запуск конкретного ISO доводить лише, що harness зм╕г стартувати цей ISO та заф╕ксувати потр╕бний marker у вибраному сценар╕╖.

Це не доводить:

- що ISO ╓ Guix-generated WSM image;
- що WSM installer виконав встановлення;
- що система завантажу╓ться на ф╕зичному ПК;
- що GPU, Wi-Fi, audio, display, storage або firmware ф╕зичного хоста сум╕сн╕.

Не використовуйте generic guest marker як hardware compatibility evidence або як заяву про готовн╕сть ╕нсталятора.

## ╤золяц╕я

- QEMU працю╓ через TCG; KVM ╕ host CPU passthrough не потр╕бн╕.
- Guest networking вимкнено.
- Writable qcow2 та тимчасов╕ файли створюються у приватному тимчасовому каталоз╕ й видаляються п╕сля запуску.
- Нема╓ host disks, host block devices, USB/GPU passthrough, shared host folders або EFI variable store.
- Harness не запуска╓ Guix/Nix deployment, firmware updater чи installer APPLY.

Документи harness-у: [QEMU-GUEST-CI.md](testing/QEMU-GUEST-CI.md) - CI-джоби й обов'язковий acceptance; [QEMU-HARNESS-INTEGRATION.md](testing/QEMU-HARNESS-INTEGRATION.md) - ╕нтеграц╕йний експеримент; [HWCHECK-QEMU-GUEST.md](testing/HWCHECK-QEMU-GUEST.md) - прог╕н колектора в гостьов╕й систем╕.
