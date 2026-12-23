# Дорожня карта

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

Позначка стоїть лише за тим, що перевірено. QEMU не доводить фізичне залізо. Перший фізичний запуск Вишні підтверджено власником 20.12.2026; це окрема віха й не означає повного апаратного приймання. Деталі: [звіт про перший фізичний запуск](hardware/PHYSICAL-BOOT-2026-12-20.md).

## Ядро

- [x] K0: UEFI, кадр "Вишні" на екрані (QEMU)
- [x] K1: IDT, таймер, клавіатура й миша PS/2 (QEMU)
- [x] Одна віконна система в ядрі: фокус, перетягування, закриття
- [x] Меню, значки й клавіатурні скорочення (QEMU): [#1484](https://github.com/juv4uk/wsm-desktop/issues/1484)
- [ ] K2: фізична пам'ять і сторінки: [#1325](https://github.com/juv4uk/wsm-desktop/issues/1325)
- [ ] K4: WASM і WASI в ядрі: [#1327](https://github.com/juv4uk/wsm-desktop/issues/1327)
- [ ] K5: диски, власна файлова система й Bazar store (у QEMU вже є «Комора» на VirtIO й SATA, налаштування переживають перезапуск; монтування `/bazar` і запис на фізичний диск ще нема): [#1328](https://github.com/juv4uk/wsm-desktop/issues/1328); вибір ФС для `/bazar`: [дослідження й пропозиція](BAZAR-STORE-FS.md)
- [ ] K6: драйвери virtio, далі залізо власника (USB, диски, мережа); у QEMU є VirtIO-blk, SATA (читання й запис у власний том), NVMe (читання): [#1329](https://github.com/juv4uk/wsm-desktop/issues/1329)
- [x] Перший запуск Вишні на фізичній машині підтверджено власником 20.12.2026; повне апаратне приймання ще не пройдено.
- [ ] Виправити й перевірити зміну роздільної здатності на фізичному обладнанні (дефект першого запуску).

## Система

- [x] Налаштування, вимкнення й перезавантаження з вікон «Вишні» (QEMU)
- [x] Складність усіх наших програм у [таблиці](complexity/packages.md)
- [ ] Редактор Pascal вікном: [#1473](https://github.com/juv4uk/wsm-desktop/issues/1473), [#1474](https://github.com/juv4uk/wsm-desktop/issues/1474)
- [ ] Вікно "Пакети": [#1520](https://github.com/juv4uk/wsm-desktop/issues/1520)
- [ ] Шрифти, значки й вигляд, які міняються в системі: [#1445](https://github.com/juv4uk/wsm-desktop/issues/1445)-[#1451](https://github.com/juv4uk/wsm-desktop/issues/1451)
- [ ] Самозбирання компілятором FPC: [#1468](https://github.com/juv4uk/wsm-desktop/issues/1468)
- [ ] Без Python в active product/build/CI: [#1335](https://github.com/juv4uk/wsm-desktop/issues/1335)-[#1339](https://github.com/juv4uk/wsm-desktop/issues/1339) (міграція має власні задачі; історичні згадки зберігаються)

## Інсталятор

Єдиний user-facing шлях встановлення - віконний модуль "Вишні" на FPC; окремі CLI, TUI й Calamares не є продуктовими frontend-ами. Поточна реалізація - read-only preview, не завершений production installer: немає повного циклу запису образу/перезавантаження/відновлення, а destructive APPLY на фізичні диски вимкнений. Канонічні межі: [INSTALLER-UI.md](INSTALLER-UI.md). Наступні технічні кроки Bazar/плану/образу/QEMU описані в [#1651](https://github.com/juv4uk/wsm-desktop/issues/1651)-[#1655](https://github.com/juv4uk/wsm-desktop/issues/1655); не вважати їх завершеними лише за наявності старих preview-документів.

## Спадок Guix

Попередня лінія: дистрибутив на GNU Guix System поверх linux-libre, KDE Plasma, Shepherd і окремого Python/Calamares/CLI/TUI інсталятора. Це історичний продукт і джерело provenance, а не риштування активної збірки, runtime, package manager або required CI. Нових змін туди не плануємо; файли нижче збережені для історії, не для виконання команд.

- [Інсталятор](INSTALLER.md)
- [Канал Guix](GUIX-CHANNEL.md)
- [Профілі](PROFILES.md)
- [Перевірка релізу](RELEASE-TESTING.md)
- [Upstream-проєкти](UPSTREAMS.md)

## Довідкові документи

- [Примітки до релізу](../RELEASE-NOTES.md)
- [DeepStyle: історія українського Linux](HISTORY-DEEPSTYLE.md)
- [PCIe, CXL і RAS](hardware/PCIE-DOE-SPDM-CXL-RAS.md)
- [Топологія пристроїв](hardware/TOPOLOGY-RELATIONSHIPS.md)
- [Аудит upstream-інструментів](hardware/UPSTREAM-TOOLING.md)
- [Доповнення до аудиту](hardware/UPSTREAM-TOOLING-ADDENDUM-2026-11-25.md)
- [Оптимізація під процесор](performance/CPU-OPTIMIZATION-POLICY.md)
- [Апаратний колектор](hardware/HWCHECK.md)
- [Формат звіту](hardware/REPORT-FORMAT.md)
