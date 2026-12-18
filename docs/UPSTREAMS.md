# Джерела та upstream-документац╕я

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

Цей документ ф╕ксу╓ першоджерела, на як╕ спира╓ться арх╕тектура WSM Desktop. Перед рел╕зом потр╕бно повторно перев╕ряти документац╕ю та прив'язуватися до конкретних верс╕й/рев╕з╕й, а не вважати посилання на рухому г╕лку незм╕нним контрактом.

## GNU Guix

- [GNU Guix](https://guix.gnu.org/) - оф╕ц╕йний сайт.
- [GNU Guix Reference Manual](https://guix.gnu.org/manual/en/) - дов╕дник.
- [Binary Installation](https://guix.gnu.org/manual/en/html_node/Binary-Installation.html) - встановлення Guix package manager на вже наявний GNU/Linux distribution.
- [Оф╕ц╕йний `guix-install.sh`](https://guix.gnu.org/guix-install.sh) - upstream-скрипт для foreign distribution; це не ╕нсталятор повно╖ Guix System.
- [Invoking guix system](https://guix.gnu.org/manual/en/html_node/Invoking-guix-system.html) - build, init, vm та ╕нш╕ д╕╖ guix system.
- [Channels](https://guix.gnu.org/manual/en/html_node/Channels.html) - канали, автентиф╕кац╕я та в╕дтворення.
- [Creating a channel](https://guix.gnu.org/manual/en/html_node/Creating-a-Channel.html) - вимоги до власного каналу та застереження щодо сум╕сност╕ API.

## Calamares

- [Calamares project](https://calamares.io/) - оф╕ц╕йний сайт.
- [Module authoring documentation](https://github.com/calamares/calamares/blob/calamares/src/modules/README.md) - типи модул╕в, Python job modules та ╖хн╕й контракт.
- [Deployment configuration](https://calamares.euroquis.nl/docs/deploy-configuration) - settings.conf та побудова сценар╕ю встановлення.
- [Developer guide](https://calamares.euroquis.nl/docs/develop-code/) - правила розробки та л╕цензування.

Calamares API ╕ формат конф╕гурац╕╖ потр╕бно перев╕ряти саме для т╕╓╖ верс╕╖, яку WSM вир╕шить пакувати.

## Nonguix

- [Nonguix upstream repository](https://gitlab.com/nonguix/nonguix) - першоджерело каналу.
- [Nonguix GitHub mirror](https://github.com/nonguix/nonguix) - README та огляд про╓кту.
- [Nonguix installation instructions](https://github.com/nonguix/nonguix#installation) - channel introduction та fingerprint.

Nonguix ╓ незалежним community channel. Його ╕нструкц╕╖ м╕стять застереження щодо nonfree software; WSM Compatibility не ╓ оф╕ц╕йним проф╕лем GNU Guix.

## Сторонн╕й ╕нсталятор Guix System: `guix-install`

Станом на 26.11.2026 ╕сну╓ сторонн╕й ╕нсталятор
[`franzos/guix-install`](https://github.com/franzos/guix-install), який робить
р╕вно той вертикальний зр╕з, який WSM буду╓ сам: розм╕тка -> форматування ->
монтування -> генерац╕я `system.scm` + `channels.scm` -> `guix system init`.

Факти з README про╓кту (код не читався, тому це опис заявленого, а не
перев╕реного):

- Rust, GPL-3.0, pre-1.0, створений 29.04.2026; CLI ╕ GUI (`iced`) поверх т╕╓╖
  само╖ лог╕ки;
- режими `guix`, `nonguix`, `panther`, `enterprise`; `--dry-run` друку╓
  згенерований `system.scm` без розм╕тки;
- в╕с╕м фаз, стан збер╕га╓ться у `/tmp/.guix-install-state` п╕сля кожно╖ фази;
  повторний запуск продовжу╓ з невдало╖ фази;
- у б╕нарник **вкомп╕льован╕** ключ╕ substitute-сервер╕в (`substitutes.nonguix.org`,
  `substitutes.guix.gofranz.com`).

### Чому це вх╕дн╕ дан╕, а не р╕шення

Три реч╕ в ньому прямо розходяться з принципами WSM, ╕ саме вони роблять його
корисним для оц╕нки, а не для запозичення:

1. **Вкомп╕льован╕ ключ╕ substitute-сервер╕в** - це той самий "канал, про який
   н╕хто не зна╓, зв╕дки в╕н", в╕д якого застер╕га╓
   [LESSONS-FROM-OMARCHY.md](LESSONS-FROM-OMARCHY.md). WSM вимага╓ явного,
   автентиф╕кованого й названого каналу.
2. **Стан у `/tmp/.guix-install-state`** - передбачуваний шлях у
   world-writable каталоз╕. Це клас, який Omarchy отримав у вигляд╕ окремого
   виправлення (#7904, передбачуваний `/tmp` authfile). WSM трима╓ runtime-стан
   у приватному UID-owned каталоз╕ ([RECOVERY.md](RECOVERY.md)).
3. **Rust-реал╕зац╕я** - суперечить [ADR 0009](decisions/0009-installer-backend-not-rust.md),
   який ф╕ксу╓ Python-бекенд ╕ бере з `distinst` патерн, а не код.

Отже: не форк ╕ не залежн╕сть. Це джерело для оц╕нки в
[#10](https://github.com/juv4uk/wsm-desktop/issues/10)/[#11](https://github.com/juv4uk/wsm-desktop/issues/11):
воно показу╓, що в╕с╕м фаз, resume-on-failure ╕ `--dry-run` - реал╕стичний обсяг
для одного б╕нарника, ╕ да╓ конкретний перел╕к м╕сць, де "зручно" розходиться з
"безпечно".

## Л╕ценз╕╖

Робота про╓кту поширю╓ться п╕д л╕ценз╕╓ю ВОЛЬНОСТ╤ - повний текст у
[LICENSE](../LICENSE), пояснення в [LICENSING.md](LICENSING.md).

Сторонн╕ про╓кти, перел╕чен╕ вище, збер╕гають власн╕ л╕ценз╕╖. Посилання на
них не ╓ твердженням про сум╕сн╕сть: Guix ╕ Calamares поширюються п╕д
GPL-3.0-or-later, ╕ жодна частина цього репозитор╕ю ╖х не перел╕цензову╓.

## Правило доказовост╕

Для кожно╖ верс╕╖, пакета, драйвера або firmware у майбутньому hardware manifest потр╕бно збер╕гати джерело, точну рев╕з╕ю, л╕ценз╕ю та результат перев╕рки. Сам факт присутност╕ компонента в upstream-репозитор╕╖ не п╕дтверджу╓ його сум╕сн╕сть з конкретною конф╕гурац╕╓ю чи право включати його до WSM образу.


## Calamares - актуальн╕ джерела

- [Оф╕ц╕йний сайт Calamares](https://calamares.codeberg.page/)
- [Основний upstream repository](https://codeberg.org/Calamares/calamares)
- [Рел╕зний тег v3.4.2](https://codeberg.org/Calamares/calamares/src/tag/v3.4.2)
- [v3.4.2 CMakeLists.txt](https://codeberg.org/Calamares/calamares/src/tag/v3.4.2/CMakeLists.txt)
- [v3.4.2 CONTRIBUTING.md](https://codeberg.org/Calamares/calamares/src/tag/v3.4.2/CONTRIBUTING.md)
- [v3.4.2 partition module](https://codeberg.org/Calamares/calamares/src/tag/v3.4.2/src/modules/partition/CMakeLists.txt)
- [v3.4.2 KPMcore helper](https://codeberg.org/Calamares/calamares/src/tag/v3.4.2/CMakeModules/KPMcoreHelper.cmake)
- [Developer guide](https://calamares.codeberg.page/docs/develop-code/)
- [Deployment guide](https://calamares.codeberg.page/docs/deploy-configuration/)

Для джерел та API Calamares використовувати основний Codeberg upstream ╕ рел╕зний тег, а не покладатися на стар╕ GitHub посилання. ╤нформац╕я про пакетн╕ залежност╕, що не ╓ частиною тегу, повинна бути окремо позначена як оц╕нка й перев╕рена на конкретн╕й рев╕з╕╖.

Детал╕ сум╕сност╕ Guix/Calamares заф╕ксован╕ у [CALAMARES-FEASIBILITY.md](CALAMARES-FEASIBILITY.md).

## Стан upstream на 2026-11-26

Датований зр╕з, а не пост╕йний контракт. Кожен пункт - вх╕дн╕ дан╕ для р╕шення,
не р╕шення: р╕шення оформлю╓ться ADR або оновленням канон╕чного документа теми.

### GNU Guix 1.6.0 у п╕дготовц╕

- Рел╕зна команда Guix 15.11.2026 оголосила, що major update freeze на `master`
  **заплановано на 26.11.2026**; до цього, з 10.11.2026, на `master` уже д╕яв
  toolchain/transition freeze. П╕сля заморозки на `master` ╕дуть лише виправлення
  блокер╕в ╕ security updates, а решта зм╕н живе в team-г╕лках.
- За планом рел╕зно╖ команди (лист 15.11.2026): тиждень 49 (30.11-06.12) -
  створення й тегування release-г╕лки; тиждень 50 (07.12-13.12) - hard freeze ╕
  release candidate; **21.12.2026 - ц╕льова дата ф╕нального рел╕зу**. Це план, а
  не об╕цянка, ╕ саме так його треба читати.
- Практичний насл╕док для п╕на каналу: м╕ж 30.11 ╕ 21.12 зр╕з `master` може
  зм╕нюватися п╕д рел╕з, тому п╕н, зроблений у цьому в╕кн╕, ф╕ксу╓ пром╕жний
  стан. Виб╕р "п╕н до 30.11" чи "п╕н на тег 1.6.0 п╕сля 21.12" - окреме р╕шення
  з власним ADR, а не поб╕чний ефект рел╕зу Guix.
- Насл╕док для [#39](https://github.com/juv4uk/wsm-desktop/issues/39) ╕
  [#210](https://github.com/juv4uk/wsm-desktop/issues/210): доказом
  в╕дтворюваност╕ лиша╓ться **точний commit** у `channels/*.lock.scm`, а не
  "останн╕й master". Пер╕од заморозки - зручне в╕кно, щоб заф╕ксувати зр╕з, але
  сам факт заморозки не робить рухому г╕лку п╕ном. П╕сля виходу 1.6.0 р╕шення
  "п╕н до рел╕зу чи на рел╕з" оформлю╓ться окремо.
- [`GCD 009`](https://codeberg.org/guix/guix-consensus-documents) - прийнятий консенсусний документ,
  що вводить Guix Bootspec. Обговорення тривало 13-19.11.2026; консенсус
  прийнято 20.11.2026. Станом на 26.11.2026 upstream implementation ще оч╕ку╓
  merge, тому Bootspec поки не ╓ API заф╕ксованого в WSM Guix channel. П╕сля
  merge реал╕зац╕╖ та ╖╖ появи в конкретному pinned commit потр╕бно окремо
  оц╕нити штатний механ╕зм Guix System. Це аргумент не будувати власний формат
  bootloader-конф╕гурац╕╖ та не писати GRUB/EFI-структури самост╕йно.
- Практичний стан на цю дату: `channels/compatibility.lock.scm` п╕нить Guix
  commit `4e5195be20d9b124df8a8bb69213412236e4668e`, який на Codeberg ╓ верх╕вкою
  `master` станом на 25.11.2026. Це п╕н, а не доказ того, що зр╕з збира╓ться.

### Bootloader та initramfs: уроки Omarchy 25.11.2026

- **Omarchy розд╕лила boot backend за firmware mode:** нов╕ UEFI-╕нсталяц╕╖ переходять на `systemd-boot`, BIOS збер╕га╓ Limine; наявн╕ Limine-системи не перемикаються автоматично. Робота винесена у loader-neutral шар для boot, cmdline, kernel rebuild та restore, а не в один наб╕р прямих запис╕в у конф╕гурац╕ю конкретного loader.
- **Secure Boot не сл╕д вважати вже вв╕мкненим у Omarchy.** Злиття systemd-boot готу╓ сум╕сний другий етап для п╕дписаного shim, але на дату цього зр╕зу потр╕бн╕ окрем╕ п╕дпис kernel/modules, lockdown ╕ enrollment ключ╕в. Сам факт наявност╕ systemd-boot не ╓ доказом Secure Boot.
- **Повторне використання initramfs ма╓ вузьку умову.** Omarchy переда╓ попередньо з╕браний initramfs лише для точного kernel/package base ╕ незм╕нено╖ конф╕гурац╕╖ образу. ╤нш╕ kernel modules, keymap, платформа, shared ESP або будь-як╕ зм╕ни initramfs inputs означають локальну перебудову; за в╕дсутнього/несум╕сного артефакту використову╓ться штатний builder. П╕сля налаштування boot артефакт видаля╓ться з root image. Upstream вказу╓ приблизно 4 секунди економ╕╖ на одному конкретному install path; це не ун╕версальна оц╕нка швидкост╕.
- **Межа старо╖ Guix-конф╕гурац╕╖ та нового ядра.** Opt-in `systems/compatibility.scm` лиша╓ться окремою Guix system-конф╕гурац╕╓ю з `bootloader-configuration`; це не новий live ISO. Старий `systems/live-compat.scm` видалено. Новий boot path - власне FPC/UEFI ядро в `kernel/` за ADR 0032, тому припущення GRUB/Guix не ╓ контрактом для цього образу. Не переносити Limine/systemd-boot або ручний запис EFI-структур без окремого ADR ╕ runtime acceptance.
- **Межа Guix:** дов╕дник GNU Guix 1.5.0 документу╓ `grub-bootloader`, `grub-efi-bootloader`, removable/netboot вар╕анти GRUB, `extlinux-bootloader` та `u-boot-bootloader`; `systemd-boot` ╕ Limine не наведен╕ в цьому перел╕ку. Це не зам╕ню╓ перев╕рку точного commit з channel lock п╕д час Guix evaluation. До появи п╕дтриманого Guix backend або окремого ратиф╕кованого адаптера WSM не повинен додавати власний shell installer для ESP чи EFI boot entries.
- **Безпечне запозичення initramfs-переваги - Guix-native.** Спочатку вим╕ряти, чи потр╕бна derivation конкретного initrd уже ╓ в store/substitute closure. Повторне використання допуска╓ться лише через той самий Guix derivation та його заф╕ксован╕ inputs; Free й Compatibility locks/closures не зм╕шувати. Для Compatibility NVIDIA kernel modules, firmware та module options можуть зм╕нювати initrd, отже Free initramfs не можна вважати вза╓мозам╕нним. Жодних ручних коп╕й initramfs на ESP, обх╕дного unpack/apply або нових substitute trust roots.
- **Висновок для WSM:** запозичу╓мо loader-neutral арх╕тектурну межу, строгий fallback ╕ точну перев╕рку inputs; не переносимо Limine/systemd-boot, snapshot restore або initramfs sidecar. Перех╕д на ╕нший loader потребуватиме окремого ADR, п╕дтримуваного Guix backend, BIOS/UEFI QEMU acceptance, перев╕рки interrupted update/rollback та окремих physical evidence. До того часу д╕╓ поточний GRUB path без зм╕н.

Джерела:
- [Omarchy upstream: systemd-boot, BIOS/Limine split та prebuilt initramfs, 25.11.2026](https://omarchyupstream.com/2026-11-25/)
- [Omarchy: boot through systemd-boot with snapshot boot and restore (#19667)](https://github.com/basecamp/omarchy/pull/19667)
- [Omarchy ISO: install UEFI machines with systemd-boot (#489)](https://github.com/omacom/omarchy-iso/pull/489)
- [Omarchy: let systemd-boot install store a pre-built initramfs (#20196)](https://github.com/basecamp/omarchy/pull/20196)
- [Omarchy ISO: boot systemd-boot installs from a pre-built initramfs (#529)](https://github.com/omacom/omarchy-iso/pull/529)
- [GNU Guix 1.5.0 Manual - Bootloader Configuration](https://guix.gnu.org/manual/1.5.0/en/html_node/Bootloader-Configuration.html)
- [WSM Free channel lock](../channels.lock.scm) ╕ [Compatibility channel lock](../channels/compatibility.lock.scm): обидва ф╕ксують Guix commit `4e5195be20d9b124df8a8bb69213412236e4668e`; Compatibility додатково ф╕ксу╓ окремий Nonguix commit.

### KDE Plasma

- Актуальний stable - **Plasma 6.8.3** (10.11.2026); л╕н╕я 6.8 була
  оголошена 14.10.2026. Не сл╕д стверджувати, що 6.7 припинила отримувати
  виправлення того самого дня: KDE опубл╕кувала **Plasma 6.7.6** 03.11.2026,
  уже п╕сля виходу 6.8.0. Це останн╕й 6.7.x випуск, який видно в оф╕ц╕йному
  каталоз╕ на дату цього зр╕зу.
- Паралельно п╕дтриму╓ться LTS-л╕н╕я **6.6**: випуск 6.6.7 датований
  16.10.2026; KDE вказу╓ ор╕╓нтовний строк п╕дтримки ц╕╓╖ LTS-л╕н╕╖ до
  серпня 2029 року. Це upstream-статус, а не доказ доступност╕ 6.6.7 у нашому
  Guix lock.
- **Plasma 6.8 прибира╓ X11 login session.** У менеджер╕ входу доступна
  Wayland-сес╕я; окрем╕ X11-застосунки продовжують працювати через XWayland.
  Тобто XWayland не ╓ запасною повноц╕нною Plasma/X11-сес╕╓ю.
- WSM не вибира╓ верс╕ю Plasma сам: `plasma-desktop-service-type` приходить ╕з
  заф╕ксованого Guix-зр╕зу, тому фактична верс╕я - пох╕дна в╕д п╕на каналу
  ([#39](https://github.com/juv4uk/wsm-desktop/issues/39)). **В╕дкритий пункт:** перев╕рити,
  яку саме верс╕ю несе поточний п╕н. Без Guix evaluation/build не можна
  стверджувати н╕ "у нас 6.8+", н╕ "у нас LTS".
- Поточний minimal-live напрям WSM - CLI/TUI, а Calamares deprioritized.
  Тому зм╕на X11/Wayland у Plasma не ╓ п╕дставою повертати Calamares або
  другий frontend. Якщо Plasma desktop буде включено в перев╕рюваний шлях,
  Wayland стане ╓диною сес╕йною ц╕ллю: display, keyboard/input, GPU та resume
  необх╕дно перев╕рити на reference hardware; в╕дсутн╕сть X11 fallback не
  можна компенсувати припущенням про сум╕сн╕сть.

### Legacy/CSM: чому boot order не наша властив╕сть

Рядок ре╓стру про Legacy/CSM multi-disk hand-off (Omarchy #20178) сто╖ть
`not-covered`, ╕ ╓ спокуса "закрити" його QEMU-тестом ╕з двома дисками. Це
довело б не те, що треба.

- Специф╕кац╕я PC BIOS дозволя╓ **лише один** завантажувальний диск: якщо
  завантаження з нього не вдалося, BIOS не пробу╓ ╕нш╕ диски - х╕ба що флоп╕
  або мережу.
- SeaBIOS зазвичай пробу╓ **один** диск; у лютому 2026 з'явився патч, щоб
  пробувати диски по черз╕, саме тому що зараз в╕н цього не робить. Окремо
  виявився баг QEMU: якщо диски при╓днувати в стан╕ prelaunch, `bootorder` у
  fw_cfg лиша╓ться застар╕лим, ╕ SeaBIOS старту╓ не з того диска. Симптом не
  в╕дтворю╓ться п╕д EDK2/UEFI.
- Детерм╕нований порядок зада╓ться властив╕стю `bootindex` на пристроях QEMU;
  зм╕шувати його з `-boot order=` не можна - повед╕нка невизначена.

Висновок: порядок завантаження зада╓ прошивка машини, а не наш план. Тест ╕з
`bootindex` доводить, що **ми правильно налаштували QEMU**, а не що користувач
завантажиться з ц╕льового диска. Тому рядок лиша╓ться `not-covered`: довести
його може ф╕зичне зал╕зо або явне документоване обмеження, а не зелений прог╕н
у нашому ж стенд╕.

### Гонка simpledrm -> нативний DRM (SDDM #1917)

Це та сама гонка, в╕д яко╖ ми ставимо статичну заборону на `sleep` у
[LESSONS-FROM-OMARCHY.md](LESSONS-FROM-OMARCHY.md) (рядок Omarchy #20059).
Корисно знати механ╕зм, а не лише заборонений зас╕б.

Симптом: чорний екран ╕з п╕дсв╕ченим п╕дсв╕чуванням; на холодному старт╕
трапля╓ться у 50-75 % випадк╕в, п╕дтверджено ╕ на `amdgpu`, ╕ на `i915`.
Механ╕зм у SDDM 0.21.0: `simpledrm` зника╓ -> у seat0 `CanGraphical` ста╓ false
-> обробник `canGraphicalChanged` виклика╓ `removeSeat()` без grace-пер╕оду ->
деструктор `Display` доходить до `Auth::stop()` -> `terminate()`,
`waitForFinished(5000)`, `kill()`.

Позиц╕я розробник╕в ядра (dri-devel, 2024-05): лагодити це в userspace - не
виправлення, а обх╕д. Саме тому в тексту обговорення прямо сказано, що такий
п╕дх╕д "змушу╓ userspace додавати щось на кшталт `sleep(10)`". Plymouth, до
реч╕, уника╓ цього тим, що **не** вважа╓ `simpledrm` KMS-пристро╓м за
замовчуванням.

Окрема деталь для нас: у Omarchy (#17471) `sddm.service` впорядкований
`After=plymouth-quit.service`, тому пром╕жок м╕ж виходом Plymouth ╕ першим
модсетом композитора вбудований у граф - ╕ в цей пром╕жок консоль поверта╓
кадр ╕з прошивки (логотип виробника). `--retain-splash` сам по соб╕ не
допомага╓, бо н╕що ще не волод╕╓ диспле╓м.

Що це означа╓ для майбутнього readiness gate: чекати треба не "ск╕льки-то
секунд", а появи нативного конектора - тобто под╕╖, а не таймера.

### GCD 009: Guix Bootspec (прийнято; upstream implementation ще не змерджено)

Guix переробля╓ п╕дсистему завантажувача. Нин╕шн╕й ╕нтерфейс формально загальний,
але його семантика й пот╕к даних значною м╕рою сформован╕ навколо GRUB:
конф╕гурац╕йн╕ файли, menu entries та в╕дновлення пол╕тики bootloader-а
прот╕кають кр╕зь абстракц╕ю. GCD 009 вводить *Guix Bootspec* як верс╕йований
пром╕жний контракт м╕ж реал╕зованим покол╕нням системи та ╕нструментами, як╕
публ╕кують його для конкретного bootloader-а. ╤дея - в╕докремити вимоги
покол╕ння до запуску в╕д пол╕тики bootloader-а й deployment environment,
а backend-ам залишити перетворення цього опису у власний формат.

**Результат консенсусу:** deliberation завершилася 18.11.2026. Участь взяли
23 з 83 учасник╕в команди: 7 голос╕в `I support`, 16 - `I accept`,
0 disapprovals. Автор оголосив GCD прийнятим 20.11.2026. Це вже не draft
без р╕шення. Водночас Codeberg PR [#15](https://codeberg.org/guix/guix-consensus-documents/pulls/15)
на момент ц╕╓╖ перев╕рки все ще в╕дкритий ╕ оч╕ку╓ upstream merge; прийняття
консенсусного документа не означа╓, що реал╕зац╕я вже потрапила до Guix main.

**Що це означа╓ для WSM:**
- Поточний Guix pin у `channels.lock.scm` -
  `4e5195be20d9b124df8a8bb69213412236e4668e` (25.11.2026). У перев╕реному
  `gnu/bootloader.scm` в╕н усе ще експону╓ GRUB-shaped `bootloader-configuration`
  та `menu-entry` API; в `gnu/system.scm` ╕ `gnu/bootloader.scm` нема╓
  Bootspec migration. Не приписувати цьому snapshot новий контракт лише тому,
  що GCD вже прийнятий.
- WSM ще не викону╓ встановлення/оновлення bootloader-а й не керу╓
  м╕жпокол╕нною пол╕тикою. Тому зараз не перепису╓мо installer, не створю╓мо
  власний Bootspec writer/reader ╕ не дода╓мо припущень про новий Scheme API:
  точн╕ backend records/procedures залишен╕ upstream implementation-у.
- Трима╓мо bootloader boundary ╕зольованою. Коли Guix implementation потрапить
  до каналу, який ми реально розгляда╓мо для WSM, окремо перев╕рити: верс╕ю та
  serialization Bootspec, сум╕сн╕сть legacy generations через compatibility
  reader, backend preflight для core/extensions/resources, в╕докремлення
  bootloader policy в╕д generation history та повед╕нку `guix system image`
  для несум╕сно╖ root filesystem.
- До тако╖ перев╕рки наш╕ profile/installer contracts залишаються прив'язаними
  до фактичного pinned Guix API. GCD - прийнятий upstream direction, але ще не
  runtime/build evidence для WSM.

Джерела: [GCD 009 proposal та статус](https://codeberg.org/guix/guix-consensus-documents/pulls/15),
[оф╕ц╕йний запис про прийняття: 23/83, 7 support, 16 accept, 0 disapprovals
(20.11.2026)](https://codeberg.org/guix/guix-consensus-documents/pulls/15#issuecomment-28116399),
[оголошення початку deliberation](https://lists.libreplanet.org/archive/html/guix-devel/2026-11/msg00074.html).

### GNU Shepherd (init system Guix System)

- Shepherd - це init ╕ менеджер служб Guix System, написаний ╕ конф╕гурований
  Guile Scheme. Сер╕я 1.0 вийшла в грудн╕ 2024 (перший мажор п╕сля 21 року
  ZeroVer), станом на к╕нець 2025 актуальна л╕н╕я - 1.0.x; 1.0 вимага╓ Guile 3.x.
- Для WSM це не абстракц╕я: наш backend - Guix System, тому Shepherd у нас ╓
  PID 1, ╕ вс╕ наш╕ служби (SDDM, NetworkManager, plasma) описан╕ через нього.
  Тому повед╕нка Shepherd - це наша повед╕нка, зокрема п╕д час завершення роботи.
- **Регрес╕йний клас, який варто знати:** у 1.0.9 виправлено помилку, коли
  `stop`-процедура служби не викликалася, якщо ╖╖ залежн╕сть кидала помилку; у
  Guix System це могло призводити до того, що файлов╕ системи не розмонтовувалися
  коректно. Для ╕нсталятора, який монту╓ ц╕льов╕ файлов╕ системи п╕д `/mnt`, це
  прямий ризик: незавершене розмонтування - це не "попередження в лоз╕".
  Ф╕ксу╓мо як upstream-клас, а не як наш дефект: власного коду, який це лама╓,
  у нас нема╓.
- Др╕бниця, корисна для рел╕зно╖ дов╕ри: tarball Shepherd 1.0.0 заявлений як
  bit-for-bit в╕дтворюваний ╕з в╕дпов╕дного git-тегу.

**Точна прив'язка до WSM Guix lock (перев╕рено 26.11.2026).** У заф╕ксованому
`channels.lock.scm` ком╕т╕ Guix
`4e5195be20d9b124df8a8bb69213412236e4668e` вих╕дний код ма╓ такий контракт:

- `gnu/services/shepherd.scm` зада╓ `shepherd-1.0` як стандартне значення
  поля `shepherd` у `shepherd-configuration`;
- `gnu/packages/admin.scm` визнача╓ `shepherd-1.0` верс╕╓ю **1.0.9** та
  джерелом `shepherd-1.0.9.tar.gz`; Guix base32 hash джерела:
  `1mh080060lnycys8yq6kkiy363wif8dsip3nyklgd3a1r22wb274`.

Отже, default system Shepherd у source definitions саме нашого Free lock - 1.0.9.
Це сильн╕ше за твердження "upstream уже ма╓ виправлення": виправлена верс╕я
входить у заф╕ксований пакетний опис WSM backend-а. Але це **ще не** св╕дчення,
що конкретний WSM ISO з╕браний ╕з цим пакетом або що Shepherd 1.0.9 фактично
завантажився в QEMU/на ф╕зичному ПК. Для цього потр╕бн╕ окрем╕ Guix closure/build
та runtime boot checks.

Джерела з точного pinned commit:
- [`gnu/services/shepherd.scm` - default `shepherd-1.0`](https://git.savannah.gnu.org/cgit/guix.git/tree/gnu/services/shepherd.scm?id=4e5195be20d9b124df8a8bb69213412236e4668e)
- [`gnu/packages/admin.scm` - Shepherd 1.0.9 package definition](https://git.savannah.gnu.org/cgit/guix.git/tree/gnu/packages/admin.scm?id=4e5195be20d9b124df8a8bb69213412236e4668e)

### UKI ╕ Secure Boot: два факти, як╕ зм╕нюють дизайн

Unified Kernel Image - один PE-файл, у який складен╕ stub, ядро, initramfs ╕
командний рядок; його п╕дписують ц╕лком для Secure Boot, ╕ systemd-boot знаходить
його в ESP без окремого boot entry. Для WSM це майбутн╕й шлях, а не поточний: ми
не ма╓мо н╕ UKI, н╕ власного п╕дписувача.

Два факти, як╕ варто знати **до** того, як хтось почне будувати цей шлях:

1. **П╕д Secure Boot вбудований `.cmdline` перемага╓.** Параметри, передан╕ через
   boot entry або вручну, ╕гноруються, якщо вони вже ╓ в UKI. Без Secure Boot
   передан╕ параметри, навпаки, перекривають вбудован╕. Тобто "додамо `root=` при
   завантаженн╕" - не ун╕версальне припущення: воно залежить в╕д стану Secure
   Boot, ╕ саме тому наш bootloader-контракт не повинен покладатися на ручн╕
   параметри.
2. **Оновлення bootloader-а або UKI зм╕ню╓ TPM-вим╕рювання.** Саме тому Fedora
   зробила окремий м╕н╕мальний UKI-only GRUB для конф╕денц╕йних VM: кожне
   оновлення завантажувача зм╕ню╓ PCR, ╕ пол╕тика атестац╕╖, яка чека╓ стаб╕льних
   значень, лама╓ться. Для нас це означа╓: якщо колись з'явиться attestation-
   пол╕тика, оновлення завантажувача ста╓ под╕╓ю, а не рутиною.

Обидва факти - вх╕дн╕ дан╕ для рядка ре╓стру про boot-артефакти
([LESSONS-FROM-OMARCHY.md](LESSONS-FROM-OMARCHY.md), Omarchy #15435), який зараз
позначений `out-of-scope` саме тому, що власного updater-а й п╕дписувача в нас
нема╓.

### SBOM ╕з `guix graph`

- З Guix **1.5.0** `guix graph` ма╓ бекенди `graphml` ╕ `cyclonedx-json`, тобто
  вм╕╓ видавати Software Bill of Materials для замикання пакет╕в. Для WSM це
  ╓диний в╕домий спос╕б отримати SBOM, який сяга╓ аж до bootstrap-б╕нарник╕в,
  без власного коду.
- Формат - CycloneDX JSON, який читають сканери вразливостей (наприклад
  Dependency-Track). Це доповню╓ наш `release-manifest.json`, а не зам╕ню╓
  його: manifest каже "що ми з╕брали ╕ з якого ком╕ту", SBOM каже "з чого це
  склада╓ться".
- Обмеження, назване автором зм╕ни в upstream: у SBOM поки ╓ лише ╕м'я й верс╕я
  кожно╖ залежност╕, чого може не вистачити для точного з╕ставлення з базою
  вразливостей; а для граф╕в, де вузли - ╕мена файл╕в у store, верс╕ю
  доведеться не виводити взагал╕.
- Статус для WSM: **вх╕дн╕ дан╕**, не р╕шення. Додавання SBOM у рел╕зний
  конве╓р - окреме р╕шення з власним ADR, бо воно зм╕ню╓ склад артефакт╕в ╕
  те, що ми об╕ця╓мо перев╕ряти.

### Calamares

- Актуальний stable upstream - **3.4.3** (2026-09-10); детал╕ provenance,
  checksums ╕ насл╕дки для packaging spike з╕бран╕ в
  [CALAMARES-FEASIBILITY.md](CALAMARES-FEASIBILITY.md), а не тут.

Джерела:
- [Guix 1.6.0 release meeting notes, 15.11.2026](https://lists.libreplanet.org/archive/html/guix-devel/2026-11/msg00088.html)
- [Guix toolchain/transition freeze, 10.11.2026](https://lists.libreplanet.org/archive/html/guix-devel/2026-11/msg00039.html)
- [Guix 1.6.0 release schedule, 15.11.2026](https://lists.libreplanet.org/archive/html/guix-devel/2026-11/msg00091.html)
- [GCD 009 deliberation announcement, 13.11.2026](https://lists.libreplanet.org/archive/html/guix-devel/2026-11/msg00074.html) and [consensus acceptance record, 20.11.2026](https://codeberg.org/guix/guix-consensus-documents/pulls/15#issuecomment-28116399)
- [Guix repository on Codeberg](https://codeberg.org/guix/guix/)
- [QEMU: bootindex ╕ обмеження прошивки](https://www.qemu.org/docs/master/system/bootindex.html)
- [SeaBIOS: спроба к╕лькох диск╕в по черз╕ (2026)](https://mail.coreboot.org/archives/list/seabios@seabios.org/message/KECOCJCQOMPUF3WMIVN6YUJ7JVF7EAYW/)
- [SDDM #1917 - гонка з DRM-драйвером](https://github.com/sddm/sddm/issues/1917)
- [dri-devel: simpledrm ╕ запущен╕ дисплей-сервери](https://lists.freedesktop.org/archives/dri-devel/2024-May/453272.html)
- [GCD 009 - Guix Bootspec (accepted; implementation pending upstream merge)](https://codeberg.org/guix/guix-consensus-documents/pulls/15)
- [ArchWiki: Unified kernel image](https://wiki.archlinux.org/title/Unified_kernel_image)
- [LWN: Fedora approves a smaller GRUB (UKI, TPM PCR stability)](https://lwn.net/Articles/1085609/)
- [The Shepherd 1.0.0 released](https://shepherding.services/news/2024/12/the-shepherd-1.0.0-released/)
- [GNU Shepherd 1.0.9 released (fixes the stop/unmount bug)](https://lists.libreplanet.org/archive/html/guix-devel/2025-12/msg00032.html)
- [guix graph: CycloneDX backend, PR #2405](https://codeberg.org/guix/guix/pulls/2405)
- [GNU Guix 1.5.0 release announcement](https://guix.gnu.org/en/blog/2026/gnu-guix-1.5.0-released/)
- [KDE Plasma 6.8.3, 10.11.2026](https://kde.org/announcements/plasma/6/6.8.3/)
- [KDE Plasma 6.8 announcement, 14.10.2026](https://kde.org/announcements/plasma/6/6.8.0/)
- [KDE Plasma 6.7.6, 03.11.2026](https://kde.org/announcements/plasma/6/6.7.6/)
- [KDE Plasma 6.6.7 LTS, 16.10.2026](https://kde.org/announcements/plasma/6/6.6.7/)
- [KDE Plasma LTS support policy](https://kde.org/support/compliance/)
- [Official Plasma source release archive](https://download.kde.org/stable/plasma/)


## Досл╕дження драйвер╕в та REA

- [Процес REA -> незалежна реал╕зац╕я -> upstream -> Guix](drivers/REA-TO-UPSTREAM-PROCESS.md) - меж╕ доказ╕в, clean-room/provenance, л╕ценз╕йн╕ обмеження, ф╕зичн╕ тести та benchmark acceptance.
- [GP107 reverse-engineering research](https://github.com/juv4uk/gp107-nvidia-re) - канон╕чне зовн╕шн╓ сховище для GP107 probes, capability matrix та benchmark evidence. WSM збер╕га╓ посилання й р╕шення, а не дублю╓ raw artifacts.


## H170 hardware firmware matrix

- [H170 firmware/capability matrix](hardware/H170-FIRMWARE-MATRIX.md) - зведен╕ firmware/microcode залежност╕, upstream kernel config, Guix support та нев╕дом╕ ф╕зичн╕ стани.
