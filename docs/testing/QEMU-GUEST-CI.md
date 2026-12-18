# Ручн╕ QEMU runtime-перев╕рки

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

- Статус: **ручне acceptance; не запуска╓ться в hosted CI**
- Hosted checks: `.github/workflows/native-runner-guard.yml` перев╕ря╓ межу FPC/Bash на кожен PR та push; FPC/Bazar/WASI/UI workflows виконують в╕дпов╕дн╕ комп╕ляц╕йн╕ перев╕рки.
- Ручна команда: `make qemu-acceptance-manual`
- Сум╕жний контракт: [INSTALLER-QEMU-HARNESS.md](../INSTALLER-QEMU-HARNESS.md)

## Межа швидкого CI

Hosted checks розд╕лен╕ за призначенням: native-runner-guard перев╕ря╓ вс╕ workflow та shell-helper-и на заборонен╕ runtime-команди, а також запуска╓ Bash-перев╕рки каналу й source-budget; FPC build перев╕ря╓ Pascal-програми й системн╕ шари, Bazar ма╓ власне пакувальне самоприймання, WASI та UI - окрем╕ комп╕ляц╕йн╕ перев╕рки. Hosted runner-и не встановлюють ╕ не запускають Python/AWK. Вони не встановлюють QEMU, не збирають ISO й не запускають гостьов╕ системи; runtime acceptance залиша╓ться окремим ручним кроком.

## Ручне QEMU acceptance

Запускати окремо на Linux host ╕з QEMU, BusyBox, cpio, modprobe та Python-залежн╕стю `jsonschema[format]==4.26.0`:

```sh
make qemu-acceptance-manual
```

Ц╕ль посл╕довно запуска╓:

1. `scripts/ci_qemu_guest_smoke.sh` - generic Linux guest boot п╕д QEMU TCG без диска й мереж╕; оч╕куваний маркер `WSM_QEMU_GUEST_INIT_OK`.
2. `scripts/ci_qemu_hwcheck_guest.py` - реальний `wsm-hwcheck` усередин╕ disposable guest; runtime CPython завантажу╓ться за заф╕ксованим SHA-256, зв╕т переда╓ться через serial ╕ перев╕ря╓ться на host.
3. `scripts/ci_cxl_qemu_guest.py --timeout 90` - read-only CXL Type 3 enumeration у гостьовому ядр╕; host-модул╕ не завантажуються й host sysfs не зм╕ню╓ться.

Команди можна запускати окремо для локал╕зац╕╖ проблеми. В╕дсутн╕ ╕нструменти, модул╕ або права мають завершуватися явною помилкою, а не пропуском ╕з PASS.

## Ручна перев╕рка конкретного ISO

Для перев╕рки вже з╕браного ISO використовуйте project harness:

```sh
python scripts/qemu_boot_smoke.py --help
python scripts/qemu_boot_smoke.py --iso /absolute/path/to/image.iso
```

Harness створю╓ одноразовий qcow2 у тимчасовому каталоз╕, працю╓ через TCG без мереж╕ й не п╕дключа╓ host block devices, USB/GPU passthrough, shared folders або EFI variable store. Це перев╕ря╓ лише запуск вибраного ISO в межах заданого сценар╕ю; результат не ╓ доказом ф╕зично╖ сум╕сност╕.

## ╤нш╕ пов╕льн╕ перев╕рки

Guix evaluation також запуска╓ться лише за явною командою:

```sh
make check-guix-eval
```

Локальн╕ unit-тести аргумент╕в ╕ harness залишаються у швидкому набор╕ тест╕в; вони не запускають QEMU guest. Повне runtime acceptance навмисно в╕докремлене в╕д `make check` ╕ hosted CI.
