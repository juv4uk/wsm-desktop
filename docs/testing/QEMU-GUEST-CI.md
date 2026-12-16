# Ручні QEMU runtime-перевірки

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

- Статус: **ручне acceptance; не запускається в hosted CI**
- Hosted checks: `.github/workflows/native-runner-guard.yml` перевіряє межу FPC/Bash на кожен PR та push; FPC/Bazar/WASI/UI workflows виконують відповідні компіляційні перевірки.
- Ручна команда: `make qemu-acceptance-manual`
- Суміжний контракт: [INSTALLER-QEMU-HARNESS.md](../INSTALLER-QEMU-HARNESS.md)

## Межа швидкого CI

Hosted checks розділені за призначенням: native-runner-guard перевіряє всі workflow та shell-helper-и на заборонені runtime-команди, а також запускає Bash-перевірки каналу й source-budget; FPC build перевіряє Pascal-програми й системні шари, Bazar має власне пакувальне самоприймання, WASI та UI — окремі компіляційні перевірки. Hosted runner-и не встановлюють і не запускають Python/AWK. Вони не встановлюють QEMU, не збирають ISO й не запускають гостьові системи; runtime acceptance залишається окремим ручним кроком.

## Ручне QEMU acceptance

Запускати окремо на Linux host із QEMU, BusyBox, cpio, modprobe та Python-залежністю `jsonschema[format]==4.26.0`:

```sh
make qemu-acceptance-manual
```

Ціль послідовно запускає:

1. `scripts/ci_qemu_guest_smoke.sh` — generic Linux guest boot під QEMU TCG без диска й мережі; очікуваний маркер `WSM_QEMU_GUEST_INIT_OK`.
2. `scripts/ci_qemu_hwcheck_guest.py` — реальний `wsm-hwcheck` усередині disposable guest; runtime CPython завантажується за зафіксованим SHA-256, звіт передається через serial і перевіряється на host.
3. `scripts/ci_cxl_qemu_guest.py --timeout 90` — read-only CXL Type 3 enumeration у гостьовому ядрі; host-модулі не завантажуються й host sysfs не змінюється.

Команди можна запускати окремо для локалізації проблеми. Відсутні інструменти, модулі або права мають завершуватися явною помилкою, а не пропуском із PASS.

## Ручна перевірка конкретного ISO

Для перевірки вже зібраного ISO використовуйте project harness:

```sh
python scripts/qemu_boot_smoke.py --help
python scripts/qemu_boot_smoke.py --iso /absolute/path/to/image.iso
```

Harness створює одноразовий qcow2 у тимчасовому каталозі, працює через TCG без мережі й не підключає host block devices, USB/GPU passthrough, shared folders або EFI variable store. Це перевіряє лише запуск вибраного ISO в межах заданого сценарію; результат не є доказом фізичної сумісності.

## Інші повільні перевірки

Guix evaluation також запускається лише за явною командою:

```sh
make check-guix-eval
```

Локальні unit-тести аргументів і harness залишаються у швидкому наборі тестів; вони не запускають QEMU guest. Повне runtime acceptance навмисно відокремлене від `make check` і hosted CI.
