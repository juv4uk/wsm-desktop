# Конф╕гурац╕╖ Guix System

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **АРХ╤В / LEGACY - стан 2026-12-17.** Конф╕гурац╕╖ й QEMU-докази нижче стосуються попереднього GNU Guix System/Linux-libre продукту. Це ╕сторичн╕ експерименти/provenance, не активн╕ WSM build targets, не release inputs ╕ не ╕нструкц╕╖ для встановлення ~Вишн╕~. Не запускайте команди цього документа як частину поточного development/CI.
>
> Поточний активний шлях: FPC 3.3.1 + UEFI kernel/UI + Bazar. Див. [README](../README.md), [FPC-only build](../docs/FPC-ONLY-BUILD.md) та [ROADMAP](../docs/ROADMAP.md).



Файл \`minimal.scm\` - м╕н╕мальний приклад для перев╕рки синтаксису, побудови системи та запуску у в╕докремлен╕й QEMU-в╕ртуальн╕й машин╕. Це не проф╕ль випуску WSM Desktop, не live-образ ╕ не виробничий ╕нсталятор.

## Режими запуску в╕ртуально╖ машини

У GNU/Linux команда \`guix system vm CONFIG.scm\` за замовчуванням використову╓ завантаження безпосередньо ядра. Такий режим **не перев╕ря╓ bootloader**, оголошений у конф╕гурац╕╖ операц╕йно╖ системи.

Для повного ланцюжка завантаження через bootloader використовуйте \`guix system vm --full-boot CONFIG.scm\`. У цьому проф╕л╕ вибрано BIOS GRUB (\`grub-bootloader\`) ╕з ц╕ллю \`/dev/vda\` для в╕докремлено╖ BIOS/SeaBIOS VM. Це налаштування саме для повного BIOS-шляху; воно **не означа╓**, що звичайний \`guix system vm\` завжди створю╓ MBR-образ або запуска╓ GRUB.

Команда \`guix system image --image-type=qcow2 CONFIG.scm\` - окрема операц╕я генерац╕╖ образу, а не ╕нша назва звичайного \`vm\`. Повед╕нку типу образу й bootloader потр╕бно зв╕ряти з пос╕бником саме т╕╓╖ рев╕з╕╖ Guix, яку вибрав channel snapshot.

## Заф╕ксована перев╕рка 25 листопада 2026 року

Локальний експеримент виконався у в╕докремленому WSL2/QEMU-середовищ╕ без доступу до ф╕зичних диск╕в хоста:

| Перев╕рка | Результат |
| --- | --- |
| Guix | \`1.5.0-unstable-2026-08-23\` |
| QEMU | \`11.1.2\` |
| \`guix system build systems/minimal.scm\` | \`exit=0\`; результат \`/gnu/store/xd6z8y4vvf88drnrkwbr0fx9jzhxaxa4-system\` |
| \`guix system vm systems/minimal.scm\` | \`exit=0\`; launcher \`/gnu/store/gpwv4s60qyr349f3mxbp4ybs4068yx5w-run-vm.sh\` |
| \`guix system vm --no-graphic systems/minimal.scm\` | disposable QEMU/TCG д╕йшов до \`wsm-desktop login:\`; launcher \`/gnu/store/q4bp2nljgghxxrjvrnw22fvj48cr7447-run-vm.sh\`; завершено контрольованим виходом QEMU, \`exit=0\` |
| \`guix system vm --full-boot --no-graphic systems/minimal.scm\` | SeaBIOS передав керування GRUB, з'явилося \`Welcome to GRUB!\`, але ядро не стартувало за 600 секунд на TCG; **повний boot через GRUB не п╕дтверджений** |

У звичайному VM-завантаженн╕ п╕сля пов╕домлення про ранн╕й boot Guile заф╕ксовано попередження GC та segfault процесу раннього завантаження. Система в╕дновилася й д╕йшла до login prompt. Це спостереження не прихову╓ться й потребу╓ окремого досл╕дження; сам факт появи login prompt не доводить в╕дсутност╕ ╕нших проблем.

### Походження Guix channel snapshot

Експеримент використовував Guix commit \`4e5195be20d9b124df8a8bb69213412236e4668e\`, отриманий shallow checkout ╕з вимкненою автентиф╕кац╕╓ю через пов╕льне завантаження повно╖ ╕стор╕╖ у WSL. Це корисний локальний експериментальний зн╕мок, але **сам по соб╕ не автентиф╕кований lock-файл ╕ не доказ в╕дтворювано╖ зб╕рки**. П╕зн╕ше для #39 той самий ком╕т повторно отримано в ╕зольованому проф╕л╕ з автентиф╕кац╕╓ю (`pull_exit=0`, без `--disable-authentication`) ╕ згенеровано [`channels.lock.scm`](../channels.lock.scm) з `make-channel-introduction`. Для RC1 ╕сну╓ автентиф╕кований lock, але початковий VM-proof у таблиц╕ вище лиша╓ться окремим експериментом ╕ не доводить GRUB/USB-завантаження.

## Налаштування для ц╕льового обладнання

Перед розгортанням на ф╕зичний ПК потр╕бно:
- перев╕рити ╕дентиф╕катори вс╕х файлових систем ╕ bootloader target;
- для UEFI зам╕нити \`grub-bootloader\` на \`grub-efi-bootloader\`, змонтувати EFI System Partition у \`/boot/efi\` ╕ використовувати GPT-схему;
- визначити обл╕ков╕ записи звичайних користувач╕в;
- окремо вибрати й перев╕рити desktop environment та серв╕си;
- перев╕рити повну конф╕гурац╕ю у QEMU з в╕дпов╕дним BIOS/UEFI boot path.

Не використовуйте \`guix system init\` на ф╕зичному диску як зам╕ну цим перев╕ркам. У межах цього експерименту не виконувались запис на ф╕зичний диск, зм╕ни EFI/firmware хоста або встановлення системи на реальне обладнання.
