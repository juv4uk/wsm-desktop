# ADR 0006: Hardware-first frontend WSM - адаптувати патерн archinstall

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

- Статус: **proposed - на розгляд╕ [#10](https://github.com/juv4uk/wsm-desktop/issues/10); не ратиф╕ковано**
- Дата: 2026-11-25
- Канон╕чне завдання: [#10 - виб╕р hardware-first frontend](https://github.com/juv4uk/wsm-desktop/issues/10)
- Джерело оц╕нки: [#11 - матриця кандидат╕в](https://github.com/juv4uk/wsm-desktop/issues/11#issuecomment-7170700231) та [доповнення про `guix-install`](https://github.com/juv4uk/wsm-desktop/issues/11#issuecomment-7172014912)
- Пов'язане: [ADR 0004](0004-nix-guix-backend-strategy.md), [#12 / handoff-контракт](../INSTALLER-HANDOFF.md), [#5 - схема зв╕ту](https://github.com/juv4uk/wsm-desktop/issues/5), [#6 - collector](https://github.com/juv4uk/wsm-desktop/issues/6), [#13](https://github.com/juv4uk/wsm-desktop/issues/13), [#14](https://github.com/juv4uk/wsm-desktop/issues/14), [#23](https://github.com/juv4uk/wsm-desktop/issues/23), [#24](https://github.com/juv4uk/wsm-desktop/issues/24), [#2](https://github.com/juv4uk/wsm-desktop/issues/2)
- Перегляда╓ [ADR 0002](0002-calamares-as-installer.md) у частин╕ вибору frontend; його принцип про ╓диного власника bootloader залиша╓ться чинним.

## Контекст

Попередн╕й напрямок розглядав Calamares як граф╕чний frontend. Подальша оц╕нка показала, що Calamares не ╓ готовим Guix backend, а користувацький напрямок подальшо╖ роботи - hardware-first ╕нсталятор, який спочатку показу╓ докази про обладнання ╕ лише пот╕м переда╓ керування одному нативному backend-у. Тому Calamares б╕льше не ╓ базовим frontend-ом, хоча його ╕нтеграц╕йн╕ уроки про подв╕йний bootloader залишаються корисними.

Матриця #11 перев╕рила archinstall, NixOS installer tooling, Anaconda, YaST/libhd, Debian-installer `hw-detect`, а п╕зн╕ше - окремий про╓кт `guix-install`. Жоден готовий frontend не встановлю╓ться напряму з поточних користувацьких Nixpkgs або Guix package sets: вони ╓ моделями ╕нтеракц╕╖ або distribution-coupled ╕нструментами, а не залежностями, як╕ WSM може просто додати. Натом╕сть допом╕жн╕ пакети для виявлення обладнання доступн╕ в обох системах.

## Актуальний upstream-зн╕мок frontend-патерна (25.11.2026)

Оф╕ц╕йний release log `archinstall` познача╓ **4.5 в╕д 29.09.2026** як останн╕й рел╕з на дату цього ADR. Важлив╕ зм╕ни для нашо╖ оц╕нки:

- upstream перейшов в╕д `curses` до **Textual** для TUI; це зм╕на UI toolkit, а не причина ╕мпортувати `archinstall` як runtime dependency;
- приклад JSON-конф╕гурац╕╖ тепер ма╓ окреме тестове покриття;
- `archinstall --dry-run` у guided workflow симулю╓ конф╕гурац╕ю та збер╕га╓ generated config, але цей режим не ╓ WSM safety contract ╕ не зам╕ню╓ нашого typed plan/explicit confirmation.

**Textual 8.2.8** (MIT; рел╕з 30.06.2026) - окремий Python TUI framework ╕з п╕дтримкою Python 3.9+, Linux/macOS/Windows та можлив╕стю запускати UI у терм╕нал╕ або браузер╕. Це новий кандидат для окремо╖ перев╕рки в прототип╕ #13 - особливо accessibility, keyboard navigation, live ISO footprint, terminal compatibility та testability. Не додавати його до production dependency set, доки не перев╕рено package closure у locked Guix/Nix inputs (#39), л╕ценз╕ю й розм╕р.

Отже, актуальна рекомендац╕я уточню╓ться: **адаптувати guided/config/profile workflow archinstall; окремо оц╕нити Textual як UI toolkit; не залежати в╕д Arch installer або його install engine**.

Джерела:
- [archinstall 4.5 release](https://github.com/archlinux/archinstall/releases) - TUI migration до Textual, JSON config sample tests та release details.
- [archinstall guided configuration and dry-run](https://github.com/archlinux/archinstall/blob/master/docs/installing/guided.rst) - JSON config та безпечна симуляц╕я guided run.
- [Textual 8.2.8 release](https://github.com/Textualize/textual/releases) - upstream version, fixes та рел╕зна ╕стор╕я.
- [Textual documentation](https://textual.textualize.io/) - можливост╕, cross-platform та terminal/browser execution.


Пакет доказ╕в у [#1](https://github.com/juv4uk/wsm-desktop/issues/1#issuecomment-7172142987) п╕дтвердив, що м╕н╕мальна Guix System буду╓ться й реально завантажу╓ться в disposable QEMU до login prompt ╕з clean exit. Цей доказ задовольнив Guix boot gate #55 ╕ п╕дтримав уже ратиф╕кований виб╕р GNU Guix System у ADR 0004. Nix/NixOS в╕дкладено; його в╕дсутн╕сть не в╕дкрива╓ повторно виб╕р backend-а першого preview ╕ не блоку╓ цей frontend ADR.

## Р╕шення

### 1. Власний тонкий frontend за патерном archinstall

WSM розробля╓ власний тонкий frontend, а не форк будь-якого ╕нсталятора. Як interaction model використову╓ться **archinstall**:

- г╕дований TUI з посл╕довними кроками;
- декларативний, перегляданий JSON-план;
- проф╕л╕ зам╕сть дов╕льного меню параметр╕в;
- цикл перев╕рки у QEMU до будь-якого запису на ц╕льовий диск.

Це лише `adapt-pattern`. WSM **не** бере Arch payload, не ╕мпорту╓ archinstall як залежн╕сть для ф╕нального образу й не дозволя╓ йому встановлювати bootloader або керувати root filesystem.

### 2. Перший обов'язковий крок - апаратн╕ докази

Frontend показу╓ зв╕т `wsm-hwcheck` (#5/#6) ╕ пох╕дн╕ р╕шення для окремих критичних пристро╖в, а не один сумарний ~compatibility score~. Нев╕дом╕ дан╕ лишаються `unknown`; в╕дсутн╕сть functional test не перетворю╓ться на `passed`. Зв'язки USB/DRM/мереж╕ не виводяться з под╕бних назв чи порядку пристро╖в.

Обмеження св╕жост╕ сес╕╖ обробляються за #23: якщо схема зв╕ту не доводить ту саму boot-сес╕ю, стан ╓ `unverifiable`, а не прихованою перев╕ркою.


### Додатковий reference: NixOS hardware config у stdout

Оф╕ц╕йна NixOS Wiki документу╓ `nixos-generate-config --show-hardware-config`: команда друку╓ виявлену hardware configuration у stdout без запису конф╕гурац╕йних файл╕в. Це корисний UX-патерн для read-only preview ╕ пор╕вняння з WSM report, але не зам╕ню╓ `wsm-hwcheck`, не ╓ джерелом canonical schema та не дода╓ться як залежн╕сть Guix-first live image.

Джерело: [NixOS Wiki - nixos-generate-config](https://wiki.nixos.org/wiki/Nixos-generate-config).

### 3. Один план - один backend - один власник системи

П╕сля preflight frontend форму╓ draft plan ╕ показу╓ його користувачев╕. Подальша передача в╕дбува╓ться виключно за канон╕чним контрактом [#12](../INSTALLER-HANDOFF.md):

- frontend не викону╓ partition, format, mount для запису, зм╕ни EFI-зм╕нних, встановлення bootloader-а чи `guix system init` / `nixos-install`;
- backend викону╓ фази `validate -> realize/build -> prepare -> revalidate -> apply -> verify`;
- для першо╖ п╕дтримувано╖ ╕нсталяц╕╖ використову╓ться лише `guix-system`; NixOS залиша╓ться в╕дкладеним досл╕дницьким напрямом за ADR 0004;
- прототип #13 залиша╓ться read-only ╕ вида╓ лише `diagnostic-only` план;
- #14 доводить порядок фаз у disposable QEMU.

### 4. Класиф╕кац╕я кандидат╕в

| Кандидат | Класиф╕кац╕я для WSM | Пояснення |
| --- | --- | --- |
| **archinstall** | `adapt-pattern` | Найкраща модель г╕дованого TUI, JSON-плану, проф╕л╕в ╕ QEMU-циклу. Не форкати: payload ╕ bootloader ownership несум╕сн╕ з WSM. |
| **NixOS installer tooling** | `reference-only` для в╕дкладеного Nix-треку | `nixos-generate-config --show-hardware-config` друку╓ hardware-derived конф╕гурац╕ю в stdout без запису на диск - корисний read-only UX-приклад; `nixos-install --no-bootloader` лиша╓ться дов╕дковим, але не входить у Guix-first deployment. Це не залежн╕сть ╕ не активний backend першого рел╕зу. |
| **`guix-install`** | `adapt-pattern` + `reference-only` | Корисн╕ патерни: один install-core для CLI/GUI, `--dry-run` що генеру╓ `system.scm`/`channels.scm`, в╕дновлення п╕сля помилки з╕ зв╕льненням диска. Не брати як production dependency: pre-1.0, режим Panther/Nonguix не в╕дпов╕да╓ Free-by-default, ╕нтеграц╕я GUI в ISO незавершена. |
| **Debian-installer `hw-detect` / `hwinfo`** | `reference-only` | Еталон firmware/modalias detection ╕ невелико╖ udeb-стор╕нки; не ╓ WSM frontend-ом. |
| **Anaconda, YaST** | `reject as frontend for now` | Високий ризик конфл╕кту за disks/bootloader, distribution-coupled payload ╕ невизначений сучасний addon/handoff шлях. ╥хн╕ методи виявлення залишаються джерелом для #4. |
| **Calamares** | `deprioritized` | Б╕льше не базовий frontend. Попередня заборона паралельного bootloader job з ADR 0002 збер╕га╓ться. |

### 5. Що frontend не робить

- не генеру╓ shell-команди з дов╕льного тексту користувача; backend отриму╓ тип╕зован╕ поля й allow-listed argv;
- не дода╓ нев╕дом╕ binary caches, signing keys, nonfree канали чи автоматичний firmware download;
- не надсила╓ hardware probe у мережу без окремо╖ згоди;
- не пише serial numbers, MAC, UUID чи парол╕ у зв╕ти й логи;
- не вида╓ `ready-tested` там, де фактично була лише ╕нвентаризац╕я.

## Об╜рунтування

Матриця #11 показала, що найсильн╕ше виявлення обладнання ма╓ YaST/libhd, а найкраща автоматична генерац╕я апаратного конф╕гу - NixOS. Проте обидва ╕нструменти т╕сно пов'язан╕ з╕ сво╖м payload ╕ bootloader-ом. Натом╕сть archinstall да╓ найпридатн╕шу *форму вза╓мод╕╖* з користувачем, яку можна адаптувати без успадкування його payload-у. `guix-install` дода╓ корисн╕ Guix-специф╕чн╕ патерни lifecycle, але його поточн╕ defaults ╕ статус роблять його непридатним як залежн╕сть.

Отже WSM ╕нвесту╓ у власний тонкий frontend ╕ один нативний Guix deployment path для першого рел╕зу. Сп╕льними лишаються product/evidence/plan level; NixOS не включа╓ться до першого installer runtime, доки ADR 0004 не буде окремо переглянуто.

## Що може зм╕нити це р╕шення

- archinstall plugin API виявиться недостатн╕м без форку або його live-image footprint виявиться неприйнятним;
- з'явиться пакетований, free-by-default ╕ стаб╕льний Guix frontend з перев╕реним ISO-шляхом - тод╕ `guix-install` може перейти з reference-only до кандидата на залежн╕сть;
- Anaconda або YaST нададуть задокументований, п╕дтриманий шлях передач╕ bootloader-а ╕ payload-у без конфл╕кту;
- з'являться вим╕рювання installed-size для вс╕х кандидат╕в, як╕ зм╕нять оц╕нку live image;
- стане в╕домо, чи Leap 16 використову╓ класичний YaST або Agama у поточному workflow;
- з'являться реальн╕ тести подв╕йного встановлення bootloader або докази, що hardware preflight блоку╓ вал╕дний сценар╕й;
- #23/#18/#42 зм╕нять модель св╕жост╕ або тополог╕╖ пристро╖в;
- ADR 0004 буде окремо переглянуто з новими доказами, якщо NixOS планують повернути до першого п╕дтримуваного installer path.

## Перев╕рка р╕шення

Р╕шення вважа╓ться готовим до ратиф╕кац╕╖ лише разом ╕з:

- read-only прототипом #13 ╕ його black-box тестами;
- QEMU-перев╕ркою порядку фаз у #14 без запису на ф╕зичн╕ диски;
- виконаним gate #55 для Guix-шляху (`guix system build`, `guix system vm`, реальний login у disposable VM);
- усп╕шним `make check` ╕ в╕дсутн╕стю дубл╕кат╕в канон╕чних документ╕в.

## Посилання

- [ADR 0004: Nix ╕ Guix як окрем╕ backend-и](0004-nix-guix-backend-strategy.md)
- [ADR 0002: Calamares як ╕нсталятор](0002-calamares-as-installer.md)
- [Канон╕чний handoff-контракт #12](../INSTALLER-HANDOFF.md)
- [Issue #1: реальна Guix VM](https://github.com/juv4uk/wsm-desktop/issues/1)
- [Issue #11: матриця оц╕нки](https://github.com/juv4uk/wsm-desktop/issues/11#issuecomment-7170700231)
- [Issue #11: доповнення про guix-install](https://github.com/juv4uk/wsm-desktop/issues/11#issuecomment-7172014912)
- [archinstall](https://github.com/archlinux/archinstall)
- [guix-install](https://github.com/franzos/guix-install)
- [NixOS Manual](https://nixos.org/manual/nixos/stable/)
- [GNU Guix Manual](https://guix.gnu.org/manual/en/)
