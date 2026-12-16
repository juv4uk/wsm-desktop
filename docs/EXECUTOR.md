# Виконання інсталяційного плану

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **Статус:** системного APPLY executor-а немає. Старий Python executor і
> Calamares deployment module вилучені разом із legacy installer stack.

Поточний FPC wsm-install — read-only orchestrator перевірок і плану. Він
може запускати окремі Pascal readers, фіксувати їхні результати та виводити
поля плану. Він не виконує команди з plan JSON, не записує диск, не монтує
файлові системи й не встановлює bootloader.

FPC partition planner повертає команди як дані й ставить executed=false.
Це не shell script і не дозвіл на запуск цих команд.

## Умови для майбутнього executor-а

До реалізації потрібні окремо reviewed typed plan, digest-bound consent,
повторне читання target identity перед кожною destructive boundary, єдиний
writer, перевірка postconditions, append-only journal, recovery semantics
та QEMU fault-injection tests. Без цих доказів APPLY залишається вимкненим.

Поточні реалізації: [інтерфейс Вишні](INSTALLER-UI.md),
[послідовність](INSTALL-SEQUENCE.md), [межі привілеїв](PRIVILEGE-SEPARATION.md).