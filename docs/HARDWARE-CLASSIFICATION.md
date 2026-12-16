# Консервативна класифікація обладнання

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **Статус:** нативний FPC classifier існує; фізичне функціональне
> підтвердження пристроїв не випливає з класифікації.

## Реалізація

- Код: tools/pascal/wsm_classify.pas
- Збірка: make -C tools/pascal wsm-classify
- Самотест: make -C tools/pascal wsm-classify-selftest
- Схема вхідного звіту: schemas/hardware-report.schema.json

Classifier групує відомості за підсистемами та консервативними рівнями.
Він не присвоює CERTIFIED і не підвищує driver-bound або candidate-only
до supported-tested лише через наявність запису про пристрій.

## Інтерпретація

Відомий PCI ID, наявний kernel module або bound driver — це не функціональний
тест графіки, мережі, аудіо, suspend чи камери. Невідоме залишається unknown;
невиконаний тест не перетворюється на pass.

Цей classifier є аналітичним шаром над report/evidence, а не інсталятором
і не дозволяє виконання destructive операцій.