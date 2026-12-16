# Апаратний звіт WSM (FPC)

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

- **Статус:** PCI-only; усі інші hardware та functional capabilities залишаються `NOT_VERIFIED`.
- [English translation](HWCHECK.en.md).

- **Активний код:** `tools/pascal/wsm_hwcheck.pas`.
- **Scope:** read-only PCI identity з Linux sysfs; це не повна інвентаризація
  всього обладнання і не сертифікація сумісності.
- **Збірка:** `make -C tools/pascal wsm-hwcheck`.
- **Самотест:** `make -C tools/pascal wsm-hwcheck-selftest`.

## Запуск

Із кореня репозиторію:

```sh
make -C tools/pascal wsm-hwcheck
./tools/pascal/wsm-hwcheck > hw.json
```

Програма друкує JSON у stdout і не приймає Python CLI options. Вона читає
`/sys/bus/pci/devices`, PCI identity та доступну прив'язку драйвера. Якщо PCI
bus недоступний або жоден пристрій не прочитано, команда завершується помилкою;
порожній звіт не стає успішним результатом.

## Чого поточний FPC collector не збирає

- CPU flags / x86-64 ISA levels;
- USB topology, memory inventory, block-device/filesystem topology;
- GPU connector/EDID graph або функціональні rendering/display tests;
- network connectivity, audio, Bluetooth, camera, suspend/resume;
- доведення firmware acceptance на пристрої.

Тому звіт PCI identity не можна використовувати як повний hardware profile.
Відсутність device record не доводить, що пристрою фізично немає; binding
драйвера не доводить, що функція працює.

## Історія

Попередній Python collector `wsm_hwcheck/` та його shell/Python wrappers
видалені 2026-12-16. Його широкі поля й runtime diagnostics не слід приписувати
нинішній FPC програмі. Історичні release-звіти лишаються provenance, а не
контрактом активного collector-а.
