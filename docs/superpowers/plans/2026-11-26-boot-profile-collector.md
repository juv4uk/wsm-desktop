# План: read-only boot milestones та service critical path

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

- Дата: 2026-11-26
- Канон╕чна задача: [#151 - вим╕рюваний baseline boot, services ╕ desktop workloads](https://github.com/juv4uk/wsm-desktop/issues/151)
- Базовий `main` на момент повторного review: `2ab21c7c86429cc2a2c1fc98a96f565ac9a7d143`

## Мета

Додати явну ручну команду, яка збира╓ boot/service-manager evidence з поточного boot для systemd або GNU Shepherd. Не запускати ╖╖ в hardware preflight, ╕нсталятор╕, фон╕ або звичайному CI.

## Реал╕зац╕я

1. Визначати manager за `/proc/1/comm`; для systemd використовувати read-only `systemd-analyze time`, `blame`, `critical-chain`, для GNU Shepherd - `herd status`, `herd log`, `herd graph`. Не реконструювати час ╕з непрямих timestamps.
2. Для systemd збирати default target ╕ `graphical.target` окремо; для Shepherd збер╕гати snapshot статус╕в, event log та dependency graph. Збер╕гати сирий stdout/stderr, exit code, argv, duration, timeout та truncation.
3. Кожна команда - fixed argv allowlist без shell; локаль `C`, stdin закритий, timeout обмежений, output у JSON bounded. Для system scope binary lookup використову╓ лише дов╕рен╕ системн╕ каталоги, а не inherited user `PATH`; user Shepherd лиша╓ться в неприв╕лейованому user PATH.
4. Записати boot identity як короткий SHA-256 digest boot ID (без raw UUID), uptime, kernel/machine ╕ virtualization evidence в╕д canonical read-only collector.
5. Нев╕домий PID 1 не отриму╓ fallback. Недоступний executable/socket, timeout, nonzero exit або неповний chain/log - `unknown/partial`, не нуль ╕ не pass. User Shepherd не видавати за system boot; не виконувати `sudo` автоматично.
6. Документувати обмеження: `time` завершу╓ться на spawn services, а не на повн╕й готовност╕ desktop; `blame` не врахову╓ parallelism; critical-chain показу╓ один шлях ╕ ма╓ caveats щодо socket activation, device units та jobs/timeouts.
7. Один проф╕ль опису╓ один boot; статистику м╕ж boots агрегувати окремо, не називати п'ять повтор╕в усередин╕ одного boot незалежними samples.
8. Ч╕тко в╕докремити boot observation в╕д shutdown/unmount acceptance: `herd status/log/graph` не доводять завершення stop handlers або unmount ц╕льових файлових систем. Точний Free Guix source commit уже визнача╓ Shepherd 1.0.9 (`docs/UPSTREAMS.md`), але це не доводить, що конкретний образ з╕браний ╕з цим package або що саме ця верс╕я працю╓ в runtime; для цього потр╕бн╕ Guix closure/build та runtime boot evidence.

## Перев╕рки

- Unit-тести fixed argv/no shell, missing binary, timeout, nonzero exit, bounded output, boot ID privacy та unavailable procfs.
- Повний `make check` у GitHub Actions на exact PR HEAD.
- Ручне виконання на реальному Linux host ╕з systemd або GNU Shepherd не заявляти до запуску команди на ц╕льов╕й систем╕.

Без зм╕н unit-файл╕в, systemd-конф╕гурац╕╖, bootloader, BIOS/UEFI, EFI variables, governor, power controls або диск╕в.
