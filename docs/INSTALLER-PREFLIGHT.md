# Нативний FPC preflight інсталятора

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **Статус:** FPC read-only preflight; APPLY не реалізовано.

## Запуск і джерело

- Код: tools/pascal/wsm_preflight.pas
- CLI: wsm-preflight
- Самотест: make -C tools/pascal wsm-preflight-selftest

Вхід — рядки key/value на stdin. Native і WASI builds мають окремі
конфігурації; WASI не читає host environment або filesystem permissions,
якщо відповідна capability не входить до його контракту.

## Verdict

Критерії повертають pass, fail або not-run. Incomplete не є pass. Відсутній
hardware report — це відсутність доказу, а не доказ несправності обладнання.
Невідомі значення не підвищуються до успіху.

Preflight читає доступні host facts і не виконує запису на диск. Він не
встановлює пакети, не створює файлові системи та не запускає bootloader.

```sh
make -C tools/pascal wsm-preflight-selftest
```

English translation: [INSTALLER-PREFLIGHT.en.md](INSTALLER-PREFLIGHT.en.md).