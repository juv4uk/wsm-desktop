# Дорожня карта

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

Позначка сто╖ть лише за тим, що перев╕рено. QEMU не доводить ф╕зичне зал╕зо.

## Ядро

- [x] K0: UEFI, кадр ~Вишн╕~ на екран╕ (QEMU)
- [x] K1: IDT, таймер, клав╕атура й миша PS/2 (QEMU)
- [x] Одна в╕конна система в ядр╕: фокус, перетягування, закриття
- [x] Меню, значки й клав╕атурн╕ скорочення (QEMU): [#1484](https://github.com/juv4uk/wsm-desktop/issues/1484)
- [ ] K2: ф╕зична пам'ять ╕ стор╕нки: [#1325](https://github.com/juv4uk/wsm-desktop/issues/1325)
- [ ] K4: WASM ╕ WASI в ядр╕: [#1327](https://github.com/juv4uk/wsm-desktop/issues/1327)
- [ ] K5: диски, власна файлова система й Bazar store: [#1328](https://github.com/juv4uk/wsm-desktop/issues/1328); виб╕р ФС для `/bazar`: [досл╕дження й пропозиц╕я](BAZAR-STORE-FS.md)
- [ ] K6: драйвери virtio, дал╕ зал╕зо власника (USB, диски, мережа): [#1329](https://github.com/juv4uk/wsm-desktop/issues/1329)
- [ ] Завантаження на ф╕зичн╕й машин╕ (лише власником)

## Система

- [ ] Редактор Pascal в╕кном: [#1473](https://github.com/juv4uk/wsm-desktop/issues/1473), [#1474](https://github.com/juv4uk/wsm-desktop/issues/1474)
- [ ] В╕кно ~Пакети~: [#1520](https://github.com/juv4uk/wsm-desktop/issues/1520)
- [ ] Шрифти, значки й вигляд, як╕ м╕няються в систем╕: [#1445](https://github.com/juv4uk/wsm-desktop/issues/1445)-[#1451](https://github.com/juv4uk/wsm-desktop/issues/1451)
- [ ] Самозбирання комп╕лятором FPC: [#1468](https://github.com/juv4uk/wsm-desktop/issues/1468)
- [ ] Без Python в active product/build/CI: [#1335](https://github.com/juv4uk/wsm-desktop/issues/1335)-[#1339](https://github.com/juv4uk/wsm-desktop/issues/1339) (м╕грац╕я ма╓ власн╕ задач╕; ╕сторичн╕ згадки збер╕гаються)

## ╤нсталятор

╢диний user-facing шлях встановлення - в╕конний модуль ~Вишн╕~ на FPC; окрем╕ CLI, TUI й Calamares не ╓ продуктовими frontend-ами. Поточна реал╕зац╕я - read-only preview, не завершений production installer: нема╓ повного циклу запису образу/перезавантаження/в╕дновлення, а destructive APPLY на ф╕зичн╕ диски вимкнений. Канон╕чн╕ меж╕: [INSTALLER-UI.md](INSTALLER-UI.md). Наступн╕ техн╕чн╕ кроки Bazar/плану/образу/QEMU описан╕ в [#1651](https://github.com/juv4uk/wsm-desktop/issues/1651)-[#1655](https://github.com/juv4uk/wsm-desktop/issues/1655); не вважати ╖х завершеними лише за наявност╕ старих preview-документ╕в.

## Спадок Guix

Попередня л╕н╕я: дистрибутив на GNU Guix System поверх linux-libre, KDE Plasma, Shepherd ╕ окремого Python/Calamares/CLI/TUI ╕нсталятора. Це ╕сторичний продукт ╕ джерело provenance, а не риштування активно╖ зб╕рки, runtime, package manager або required CI. Нових зм╕н туди не плану╓мо; файли нижче збережен╕ для ╕стор╕╖, не для виконання команд.

- [╤нсталятор](INSTALLER.md)
- [Канал Guix](GUIX-CHANNEL.md)
- [Проф╕л╕](PROFILES.md)
- [Перев╕рка рел╕зу](RELEASE-TESTING.md)
- [Upstream-про╓кти](UPSTREAMS.md)

## Дов╕дков╕ документи

- [Прим╕тки до рел╕зу](../RELEASE-NOTES.md)
- [DeepStyle: ╕стор╕я укра╖нського Linux](HISTORY-DEEPSTYLE.md)
- [PCIe, CXL ╕ RAS](hardware/PCIE-DOE-SPDM-CXL-RAS.md)
- [Тополог╕я пристро╖в](hardware/TOPOLOGY-RELATIONSHIPS.md)
- [Аудит upstream-╕нструмент╕в](hardware/UPSTREAM-TOOLING.md)
- [Доповнення до аудиту](hardware/UPSTREAM-TOOLING-ADDENDUM-2026-11-25.md)
- [Оптим╕зац╕я п╕д процесор](performance/CPU-OPTIMIZATION-POLICY.md)
- [Апаратний колектор](hardware/HWCHECK.md)
- [Формат зв╕ту](hardware/REPORT-FORMAT.md)
