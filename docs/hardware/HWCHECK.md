# Нативний збирач апаратного звіту WSM

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **Статус:** native FPC reader/collector з read-only контрактом. Дані
> інвентаризації не дорівнюють функціональній сертифікації обладнання.

## Запуск

- Код: tools/pascal/wsm_hwcheck.pas
- Збірка: make -C tools/pascal wsm-hwcheck
- Самотест: make -C tools/pascal wsm-hwcheck-selftest

Інструмент збирає доступні локальні факти з host і повертає JSON report.
Він не читає приватні serials, MAC addresses, UUIDs чи WWNs, не записує
диск і не виконує команд встановлення.

## Інтерпретація

PCI/USB ID, sysfs binding або наявність драйвера — це інвентаризаційний
доказ, не перевірка фактичного прискорення, відтворення звуку, Wi-Fi
roaming чи suspend/resume. Для цих тверджень потрібні окремі функціональні
тести з визначеним scope і результатом. Якщо тест не виконаний, стан
залишається not-assessed/unknown.

Формат звіту: [REPORT-FORMAT.md](REPORT-FORMAT.md).