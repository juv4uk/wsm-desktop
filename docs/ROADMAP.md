# Дорожня карта

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

Позначка стоїть лише за тим, що перевірено. QEMU не доводить фізичне залізо.

## Ядро

- [x] K0: UEFI, кадр «Вишні» на екрані (QEMU)
- [x] K1: IDT, таймер, клавіатура й миша PS/2 (QEMU)
- [x] Одна віконна система в ядрі: фокус, перетягування, закриття
- [x] Меню, значки й клавіатурні скорочення (QEMU): [#1484](https://github.com/juv4uk/wsm-desktop/issues/1484)
- [ ] K2: фізична пам'ять і сторінки: [#1325](https://github.com/juv4uk/wsm-desktop/issues/1325)
- [ ] K4: WASM і WASI в ядрі: [#1327](https://github.com/juv4uk/wsm-desktop/issues/1327)
- [ ] K5: диски, власна файлова система й Bazar store: [#1328](https://github.com/juv4uk/wsm-desktop/issues/1328)
- [ ] K6: драйвери virtio, далі залізо власника (USB, диски, мережа): [#1329](https://github.com/juv4uk/wsm-desktop/issues/1329)
- [ ] Завантаження на фізичній машині (лише власником)

## Система

- [ ] Редактор Pascal вікном: [#1473](https://github.com/juv4uk/wsm-desktop/issues/1473), [#1474](https://github.com/juv4uk/wsm-desktop/issues/1474)
- [ ] Вікно «Пакети»: [#1520](https://github.com/juv4uk/wsm-desktop/issues/1520)
- [ ] Шрифти, значки й вигляд, які міняються в системі: [#1445](https://github.com/juv4uk/wsm-desktop/issues/1445)–[#1451](https://github.com/juv4uk/wsm-desktop/issues/1451)
- [ ] Самозбирання компілятором FPC: [#1468](https://github.com/juv4uk/wsm-desktop/issues/1468)
- [ ] Без Python: [#1335](https://github.com/juv4uk/wsm-desktop/issues/1335)

## Системний шар Guix

GNU Guix залишається системним пакувальником і каналом для профілів ОС, linux-libre/H170 та substitute/release артефактів. Власне ядро й Pascal userland розвиваються на FPC; Bazar доповнює системний шар менеджером пакетів застосунків і NAR-форматом, а не замінює Guix.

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
