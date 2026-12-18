# Проф╕л╕ драйвер╕в ╕ firmware

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

## Призначення

Каталог м╕стить окрем╕ машиночитан╕ проф╕л╕ для конкретно╖ reference-машини H170-Gaming 3. Це ре╓стр доказ╕в ╕ кандидат╕в, а не список гарант╕й сум╕сност╕ й не автоматичний пакет для встановлення.

- drivers/profiles/h170-free.json - базовий в╕льний проф╕ль.
- drivers/profiles/h170-compatibility.json - окремий opt-in запис кандидата NVIDIA 580.x для Pascal. В╕н не вмика╓ й не розповсюджу╓ драйвер.
- drivers/schema/profile.schema.json - JSON Schema Draft 2020-12.

## Р╕вн╕ доказ╕в

Поля навмисно розд╕ляють етапи, як╕ не можна зводити до одного прапорця:

1. package_resolution - чи знайдено пакет у конкретному pinned Guix channel.
2. kernel_config - чи драйвер вбудований або доступний як модуль у конкретному ядр╕.
3. live_rootfs, initrd, installed_rootfs - чи ╓ потр╕бн╕ файли саме на в╕дпов╕дному етап╕ завантаження/роботи.
4. runtime_binding ╕ runtime_load - чи драйвер реально прив'язався до пристрою та чи завантажив потр╕бне firmware.
5. functional_validation - окремий тест функц╕╖ пристрою в названому середовищ╕.

not-assessed означа╓, що перев╕рки ще не було. unknown означа╓, що наявних даних недостатньо. Н╕ те, н╕ ╕нше не означа╓ ан╕ усп╕х, ан╕ помилку.

## Зв'язок ╕з evidence bundle WSM

Цей manifest - каталог кандидат╕в ╕ стад╕й ╕нтеграц╕╖ драйвера; в╕н не ╓
п╕дтвердженням функц╕онально╖ сум╕сност╕. Загальний контракт
[`wsm-profile-evidence/2`](../HARDWARE-PROFILE-EVIDENCE.md) ма╓ ╕ншу
роль: прив'язу╓ точн╕ bytes hardware report ╕ `profile.scm`, а кожен
функц╕ональний `pass`/`fail` - до окремого hashed functional-test
artifact. Не зливайте ц╕ схеми в одну й не п╕двищуйте статус manifest
через сам факт наявност╕ evidence bundle.

Поточн╕ H170 manifests навмисно лишаються `profile_status: draft`:
channel lock не доводить package resolution/build; Windows PCI identity
не доводить Linux binding; перел╕к candidate packages не доводить
firmware в live rootfs/initrd; жоден functional test не позначений
`pass`. ╤нтеграц╕я з installer можлива лише п╕сля окремо╖ реал╕зац╕╖
та acceptance policy, що спожива╓ обидва контракти.


## Початковий H170 target

Ф╕зичний проф╕ль ╕з juv4uk/wsm-os/docs/OWNER-HARDWARE-PROFILE.md, повторно перев╕рений 2026-09-02, опису╓ Gigabyte H170-Gaming 3 / Intel Core i5-6400 / Intel HD Graphics 530 / NVIDIA GTX 1050 Ti Pascal / Killer E2200 / Kingston NVMe / Samsung SATA / HDA audio.

Проф╕ль джерела ╓ Windows-observed ╕ закр╕плений на [wsm-os@40ef00079d478d43fa496ec066bb96ac4c0850a3](https://github.com/juv4uk/wsm-os/blob/40ef00079d478d43fa496ec066bb96ac4c0850a3/docs/OWNER-HARDWARE-PROFILE.md). Для NVIDIA GeForce GTX 1050 Ti Windows PnP заф╕ксував vendor:device ID `10de:1c82` (`VEN_10DE DEV_1C82`, subsystem `SUBSYS_33511462`); це ╓ доказом ╕дентичност╕ пристрою у Windows, але не Linux driver binding. BDF `00000000:01:00.0` - лише адреса пристрою на шин╕ й не ╓ PCI ID. Для ╕нших адаптер╕в PCI IDs не вигадуються та залишаються порожн╕ми до read-only Linux inventory на ф╕зичн╕й машин╕. Wi-Fi та Bluetooth не п╕дтверджен╕ й залишаються `unobserved`. Windows identity сама по соб╕ не доводить наявн╕сть Linux-модуля, firmware у rootfs/initrd, runtime binding чи функц╕ональн╕сть.

## Provenance джерел ╕ канал╕в

- **Free:** `channels.lock.scm` ф╕ксу╓ лише оф╕ц╕йний Guix channel `4e5195be20d9b124df8a8bb69213412236e4668e`. Для нього записано authenticated pull/channel introduction, але package query, system evaluation, build та ISO не виконан╕.
- **Compatibility:** `channels/compatibility.lock.scm` окремо ф╕ксу╓ Guix `4e5195be20d9b124df8a8bb69213412236e4668e` ╕ Nonguix `6b8897cd6f3223b158c070cdc9cc638279f8c337`. Структурна наявн╕сть цих revisions у lock не ╓ доказом криптограф╕чно╖ автентиф╕кац╕╖: ╖╖ ще треба виконати через pinned `guix time-machine`; тому ман╕фест чесно ставить `channel_authentication_evidence: not-evaluated`.
- **Owner hardware evidence:** обидва проф╕л╕ посилаються на незм╕нний snapshot [`wsm-os@40ef00079d478d43fa496ec066bb96ac4c0850a3`](https://github.com/juv4uk/wsm-os/blob/40ef00079d478d43fa496ec066bb96ac4c0850a3/docs/OWNER-HARDWARE-PROFILE.md). У ньому BIOS F22e та UEFI спостережен╕ у Windows; Secure Boot лиша╓ться `unknown`.
- Channel revisions - лише identity inputs. Вони не доводять package resolution, kernel configuration, firmware у rootfs/initrd, runtime binding чи функц╕ональн╕сть.


## Оновлен╕ upstream-ор╕╓нтири для GTX 1050 Ti (2026-11-26)

Ц╕ дов╕дки уточнюють покол╕ння-кандидати, але не п╕двищують жоден runtime/build статус у ман╕фестах:

- **В╕льний шлях Nouveau/NVK:** актуальна [документац╕я Mesa NVK](https://docs.mesa3d.org/drivers/nvk.html) вказу╓ Kepler ╕ нов╕ш╕ покол╕ння, Vulkan 1.4 для оф╕ц╕йно п╕дтриманих GPU та м╕н╕мальне ядро Linux 6.6. Документац╕я окремо попереджа╓, що developer-only override може в╕дкрити нав╕ть погано перев╕рен╕ або зламан╕ GPU. Це не доводить роботу PCI ID `10de:1c82`, Guix-пакета чи KDE acceleration на H170.

- **Compatibility-шлях NVIDIA:** NVIDIA визнача╓ Linux 580.x як останню Unix-г╕лку для Pascal ([строки п╕дтримки](https://nvidia.custhelp.com/app/answers/detail/a_id/3142/kw/windows%20supported/related/1)). Для Pascal потр╕бен proprietary kernel-module flavor; в╕дкрит╕ NVIDIA kernel modules доступн╕ лише для Turing ╕ нов╕ших покол╕нь ([оф╕ц╕йний пос╕бник](https://docs.nvidia.com/datacenter/tesla/driver-installation-guide/610/kernel-modules.html)). Не п╕дм╕няти цю залежн╕сть open-module пакетом.

Станом на 2026-11-26 оф╕ц╕йна стор╕нка Linux 580.196.11 (рел╕з 23.11.2026) прямо перел╕чу╓ GeForce GTX 1050 Ti у Supported Products: [NVIDIA 580.196.11](https://www.nvidia.com/en-us/drivers/details/285683/). Це лише product-list evidence; pinned Nonguix revision не означа╓, що package version дор╕вню╓ 580.196.11.

Це лише upstream references. У проф╕лях навмисно залишаються `package_resolution: not-assessed`, `kernel_config: not-assessed`, `runtime_binding: unknown`, `functional_validation: not-run` та невизначен╕ license/redistribution. Наступний доказ - точний Guix package/closure ╕ ABI на заф╕ксованому channel; п╕сля цього окремо потр╕бн╕ image/rootfs/initrd inspection та фактичний тест. Не використовувати developer override як production acceptance.

## Окрема оц╕нка системно╖ конф╕гурац╕╖ Compatibility

`systems/compatibility.scm` - opt-in Guix-конф╕гурац╕я для оц╕нювання
Nonguix/NVIDIA. Вона не збира╓ legacy live ISO ╕ не ╓ частиною нового FPC
kernel image. Для не╖ збер╕га╓ться окремий lock; Free ╕ Compatibility inputs
не зм╕шуються.

| Команда | Що доводить | Чого не доводить |
| --- | --- | --- |
| `make describe-compatibility-lock` | Guix розв'язу╓ pinned Guix + Nonguix channels ╕з перев╕ркою автентичност╕ за замовчуванням | package build або роботу пристрою |
| `make check-compatibility-eval` | structural lock policy, channel resolution та evaluation `systems/compatibility.scm` через `--dry-run` | побудову нового FPC-образу або завантаження на ф╕зичному H170 |
| `make build-compatibility-system` | побудову system derivation у Guix store | live ISO, BIOS/UEFI boot чи ф╕зичну функц╕ональн╕сть NVIDIA |

Приклад посл╕довност╕ п╕сля commit у чистому checkout:

```sh
make describe-compatibility-lock
make check-compatibility-eval
make build-compatibility-system
```

Ц╕ targets не входять до `make check`, Free image workflow або нового kernel
build. Вони оц╕нюють лише окрему Guix-конф╕гурац╕ю. Нав╕ть усп╕шний
`build-compatibility-system` не зм╕ню╓ manifest status на functional pass:
для нового образу потр╕бн╕ власн╕ FPC/UEFI/QEMU докази, а твердження про GTX
1050 Ti - окрема дозволена ф╕зична перев╕рка на H170. Жодна з цих команд не
запуска╓ `guix system init` ╕ не зм╕ню╓ ф╕зичний диск, EFI/NVRAM чи firmware хоста.

## Вал╕дац╕я

Запустити:

    python3 tests/test_driver_profiles.py

До ╕нтеграц╕╖ у Live ISO потр╕бно заповнити кожне поле реальним результатом pinned package query/build, перев╕рити rootfs/initrd окремо та зберегти точн╕ логи/верс╕╖. Для функц╕онального статусу потр╕бен окремий QEMU або дозволений physical test; QEMU/WSL не доводять binding на ф╕зичному H170.

## Меж╕ безпеки

Проф╕л╕ не виконують firmware update, не завантажують модул╕, не монтують/форматують диски та не зм╕нюють EFI. `profile_class: free` ╕ `enabled_by_default: true` описують клас та пол╕тику вв╕мкнення, а не п╕дтверджують Free-сум╕сн╕сть кожного пакета. Для неперев╕рених кандидат╕в `source_license` лиша╓ться `unknown`, а `package_resolution` - `not-assessed`, доки пакет не перев╕рено на точн╕й рев╕з╕╖ з `channels.lock.scm` ╕ не завершено окремий license review. Free profile не м╕стить Nonguix або proprietary components. Compatibility profile вимкнений за замовчуванням; л╕ценз╕я, ABI, походження та право розповсюдження NVIDIA package залишаються unknown до окремого review.

## Наявний system-level Compatibility проф╕ль

`systems/compatibility.scm` тепер ╕сну╓ в `main` як окремий opt-in рецепт Nonguix/NVIDIA `nvda-580`. Це не робить H170 compatibility manifest buildable: наявний `channels.lock.scm` ф╕ксу╓ лише оф╕ц╕йний Guix, а recipe потребу╓ `(nonguix transformations)` ╕ `(nongnu packages ...)`. Окремий `channels/compatibility.lock.scm` уже ф╕ксу╓ Guix + Nonguix commits та introduction fingerprints, але його криптограф╕чну автентиф╕кац╕ю ще не виконано. Тому package resolution/build/redistribution у H170 Compatibility лишаються `not-assessed`/`unknown`. Free profile та основний `systems/live.scm` не повинн╕ ╕мпортувати Compatibility чи Nonguix.



## GP107 Pascal: окрема перев╕рка м╕кропрограми

Для NVIDIA GTX 1050 Ti (GP107) не можна робити висновок, що сам в╕дкритий
модуль ядра автоматично забезпечу╓ повноц╕нне 3D-прискорення та обчислення
без м╕кропрограми.

У в╕дкрит╕й реал╕зац╕╖ Nouveau:
- [gp107.c](https://codebrowser.dev/linux/linux/drivers/gpu/drm/nouveau/nvkm/engine/gr/gp107.c.html)
  оголошу╓ залежност╕ граф╕чного руш╕я в╕д м╕кропрограм FECS/GPCCS та
  файл╕в контексту GR.
- [gm200.c](https://codebrowser.dev/linux/linux/drivers/gpu/drm/nouveau/nvkm/engine/gr/gm200.c.html)
  завантажу╓ FECS ╕ GPCCS через механ╕зм ACR; резервна функц╕я
  `gm200_gr_nofw()` пов╕домля╓ про в╕дсутню м╕кропрограму та поверта╓
  `-ENODEV`.

Отже, для ╕н╕ц╕ал╕зац╕╖ граф╕чного руш╕я GP107, потр╕бного для 3D та
обчислень, необх╕дн╕ в╕дпов╕дн╕ файли м╕кропрограми. Linux-libre без цих
нев╕льних файл╕в не можна називати повноц╕нно прискореним стеком GP107
для 3D та обчислень. Це **не доводить**, що базовий вив╕д зображення
та KMS також неможлив╕ без м╕кропрограми GR: п╕дтримку дисплея потр╕бно
перев╕ряти окремо.

Важливо розр╕зняти:
- м╕кропрограму, яку дозволено поширювати за окремою л╕ценз╕╓ю виробника;
- в╕льну м╕кропрограму з доступним для зм╕н вих╕дним кодом;
- незалежну в╕дкриту реал╕зац╕ю м╕кропрограми.

Сам факт присутност╕ файл╕в NVIDIA у linux-firmware не робить ╖х
в╕льним програмним забезпеченням. Перш н╕ж заявляти про повн╕стю в╕льне
прискорення GP107, потр╕бно довести законний ╕ техн╕чно реал╕стичний
шлях незалежно╖ в╕дкрито╖ реал╕зац╕╖. Не обходити ланцюжок перев╕рки
п╕дпису ACR ╕ не зм╕нювати статуси м╕кропрограми без окремих доказ╕в.

### Л╕ценз╕йн╕ обмеження м╕кропрограми NVIDIA

У поточному [linux-firmware WHENCE](https://kernel.googlesource.com/pub/scm/linux/kernel/git/firmware/linux-firmware/+/refs/heads/main/WHENCE)
групу м╕кропрограм GP107 для Nouveau позначено як таку, що дозволена
до поширення за умовами `LICENCE.nvidia`. Це дозв╕л на поширення за
окремими умовами, а не в╕льна л╕ценз╕я з правом зм╕нювати м╕кропрограму.

[LICENCE.nvidia](https://kernel.googlesource.com/pub/scm/linux/kernel/git/firmware/linux-firmware.git/+/133355e89e7f0ab5d61e51eaeda6166c1bb3deb3/LICENCE.nvidia)
м╕стить обмеження щодо зворотного анал╕зу, декомп╕ляц╕╖, дизасемблювання
та перекладу м╕кропрограми. NVIDIA публ╕ку╓ аналог╕чн╕ обмеження у
[л╕ценз╕╖ драйвера Linux](https://www.nvidia.com/en-us/drivers/nvidia-license/).
Це умови л╕ценз╕╖ виробника; ╖хн╕й вплив разом ╕з можливими
законодавчими винятками для сум╕сност╕ потр╕бно оц╕нювати окремо
в╕дпов╕дно до застосовного права. Не можна автоматично вважати, що
сам факт волод╕ння в╕деокартою скасову╓ ц╕ умови.

Практичний насл╕док для WSM: не включати ц╕ файли до в╕льного проф╕лю
та не перетворювати досл╕дження REA на декомп╕ляц╕ю, переклад або обх╕д
ACR без попередньо╖ правово╖ оц╕нки. Досл╕дження можна продовжувати
через в╕дкритий код upstream, публ╕чн╕ специф╕кац╕╖, незалежн╕
спостереження за обладнанням ╕ власну реал╕зац╕ю в межах п╕дтверджених
прав. Якщо колись знадобиться шлях ╕з дозволеною до поширення
м╕кропрограмою, в╕н ма╓ бути окремим необов'язковим проф╕лем ╕з
в╕дпов╕дною л╕ценз╕╓ю.

Це обмеження не робить проф╕ль H170 функц╕онально перев╕реним:
`runtime_binding`, розв'язання пакет╕в, наявн╕сть м╕кропрограми на
етапах завантаження та `functional_validation` залишаються окремими
неп╕дтвердженими станами.


## Intel HD Graphics 530 (Skylake): DMC, GuC та HuC

Для Skylake i915 потр╕бно розр╕зняти базову граф╕ку та функц╕╖
м╕кроконтролер╕в:
- **DMC** керу╓ станами дисплейного руш╕я з низьким енергоспоживанням.
  У [upstream i915](https://code.googlesource.com/linux/torvalds/linux/+/69ffab9b9e698248cbb4042e47f82afb00dc1bb4/drivers/gpu/drm/i915/display/intel_dmc.c)
  в╕дсутн╕сть м╕кропрограми DMC призводить до вимкнення керування
  живленням п╕д час роботи. Це не ╓ доказом, що базова граф╕ка або KMS не працюватимуть.
- **GuC** не ╓ обов'язковим для базово╖ роботи драйвера; в╕н може
  забезпечувати планування граф╕чних контекст╕в ╕ керування живленням.
  **HuC** потр╕бен лише для окремих мед╕аможливостей. Див.
  [документац╕ю i915](https://docs.kernel.org/6.18/gpu/i915.html).
- Linux-firmware [WHENCE](https://kernel.googlesource.com/pub/scm/linux/kernel/git/firmware/linux-firmware/+/refs/heads/main/WHENCE)
  перел╕чу╓ Skylake DMC/GuC firmware п╕д Intel LICENSE.i915.
  Ця л╕ценз╕я дозволя╓ лише незм╕нене б╕нарне поширення та забороня╓
  зворотний анал╕з, декомп╕ляц╕ю та дизасемблювання:
  [LICENSE.i915](https://kernel.googlesource.com/pub/scm/linux/kernel/git/firmware/linux-firmware/%2B/refs/tags/20250211/LICENSE.i915).

Для в╕льного проф╕лю це означа╓: i915 можна оц╕нювати як в╕дкритий
драйвер, але повноц╕нне керування живленням дисплея через DMC не можна
заявляти без в╕дпов╕дно╖ м╕кропрограми. GuC/HuC оц╕нюються окремо
за конкретними функц╕ями. У H170 manifest firmware позначено
`optional` для базово╖ граф╕ки та `nonfree` за л╕ценз╕╓ю; це не
п╕двищу╓ package, runtime або functional-validation statuses.


### Як читати firmware.redistribution у Free manifest

Поле `firmware.redistribution` опису╓ в╕домий клас л╕ценз╕╖
м╕кропрограми, а не факт ╖╖ включення до образу. Тому Free manifest
може чесно позначити в╕дому залежн╕сть як `nonfree`, водночас залишаючи
`package_candidates: []`, `package_resolution: not-assessed` ╕ вс╕
стад╕╖ присутност╕/завантаження неп╕дтвердженими. Саме
`policy.nonfree_components_included: false` та в╕дсутн╕сть package
candidates гарантують, що в╕дома нев╕льна м╕кропрограма не ста╓ частиною
Free closure. Не приховуйте нев╕льну залежн╕сть значенням `unknown`,
якщо ╖╖ л╕ценз╕я вже встановлена.


## ╤нш╕ H170 пристро╖: де host firmware не потр╕бна

Статичний огляд поточного upstream-коду да╓ так╕ попередн╕ висновки:

- **Killer E2200 / `alx`:** у каталоз╕ upstream-драйвера нема╓
  `request_firmware` або `MODULE_FIRMWARE`; отже, host-loadable
  м╕кропрограма драйверу не потр╕бна. Таблиця PCI ID м╕стить E2200;
  LKDDb з╕ставля╓ його з `1969:e091`. Власний hardware profile
  п╕дтверджу╓ модель E2200, але не точний PCI ID - поле `pci_ids`
  залиша╓ться порожн╕м до окремого спостереження.
- **HDA audio:** звичайний codec path не потребу╓ vendor firmware.
  Окремий `snd-hda-patch-loader` може завантажити необов'язковий
  користувацький псевдо-firmware patch для ╕н╕ц╕ал╕зац╕╖. Це не
  обов'язкова залежн╕сть базового драйвера. Точний codec ID, зокрема
  можливий ALC1150, ще не п╕дтверджений.
- **NVMe та AHCI/SATA:** generic host drivers не вимагають firmware
  blob для звичайно╖ роботи контролера. Внутр╕шня firmware SSD/HDD
  належить самому накопичувачу й не ╓ host firmware package, яке Guix
  ма╓ завантажувати; ╖╖ верс╕я/оновлення не перев╕рялися.
- **USB/xHCI:** generic host controller path окремо перев╕ря╓ться
  у source audit; це не ╓ доказом наявност╕ конкретних USB-перифер╕й.

Ц╕ висновки стосуються залежност╕ host driver в╕д зовн╕шньо╖ firmware.
Вони не доводять package resolution, kernel config, ф╕зичне binding,
мережевий траф╕к, звук, storage I/O чи suspend/resume. У manifest
в╕дпов╕дн╕ стани лишаються окремими й неп╕дтвердженими.


## Intel Core i5-6400: BIOS microcode та ранн╓ оновлення ОС

Для точного CPUID `0x000506E3` (i5-6400) власне досл╕дження BIOS
F22e у [wsm-os](https://github.com/juv4uk/wsm-os/blob/main/hardware/bios-f22e/FIT-AND-STRUCTURE-ANALYSIS.md)
п╕дтвердило:
- BIOS м╕стить м╕крокод рев╕з╕╖ `0xC2` в╕д 2017-11-16;
- UEFI-проба до запуску ОС побачила саме `0xC2`;
- Windows п╕сля завантаження пов╕домля╓ `0xD6` в╕д 2019-10-03.

Отже, Linux-libre без зовн╕шнього Intel microcode package **не означа╓
в╕дсутн╕сть м╕крокоду**: CPU старту╓ з `0xC2`, уже наданого BIOS.
Але без раннього оновлення ОС проф╕ль не повторю╓ п╕дтверджену Windows
рев╕з╕ю `0xD6`. Ядро Linux п╕дтриму╓ ранн╓ завантаження м╕крокоду з
initrd за шляхом `kernel/x86/microcode/GenuineIntel.bin`; див.
[документац╕ю Linux microcode loader](https://www.kernel.org/doc/html/next/x86/microcode.html).

Оф╕ц╕йний [Intel microcode repository](https://github.com/intel/Intel-Linux-Processor-Microcode-Data-Files)
постача╓ м╕крокод як б╕нарн╕ оновлення. Його
[л╕ценз╕я](https://github.com/intel/Intel-Linux-Processor-Microcode-Data-Files/blob/main/license)
дозволя╓ лише незм╕нене б╕нарне поширення та забороня╓ зворотний
анал╕з, декомп╕ляц╕ю й дизасемблювання. Тому цей пакет класиф╕ковано
як `nonfree`; в╕н не входить до WSM Free closure. Рев╕з╕ю м╕крокоду
потр╕бно записувати в benchmark metadata, оск╕льки вона може впливати
на errata, безпеку та в╕дтворюван╕сть результат╕в. Не застосовувати
late-load ╕ не досл╕джувати б╕нарний blob декомп╕ляц╕╓ю.


## Guix channel: NVK уже вв╕мкнений у Mesa для x86_64

У заф╕ксованому канал╕ Guix, commit
`4e5195be20d9b124df8a8bb69213412236e4668e` в╕д 2026-11-25:
- [gnu/packages/gl.scm](https://codeberg.org/guix/guix/src/commit/4e5195be20d9b124df8a8bb69213412236e4668e/gnu/packages/gl.scm)
  визнача╓ Mesa 26.2.6; для x86_64 переда╓
  `-Dvulkan-drivers=amd,intel,intel_hasvk,nouveau,swrast,virtio`
  та дода╓ Cargo inputs для Mesa. Отже NVK уже вв╕мкнений у package recipe.
- [gnu/packages/linux.scm](https://codeberg.org/guix/guix/src/commit/4e5195be20d9b124df8a8bb69213412236e4668e/gnu/packages/linux.scm)
  визнача╓ типовий `linux-libre` як 7.3.5.
- [Документац╕я NVK](https://docs.mesa3d.org/drivers/nvk.html)
  вказу╓ м╕н╕мальне ядро Linux 6.6.

Отже, не потр╕бно форкувати Mesa або створювати окремий Guix recipe
лише для вв╕мкнення NVK на x86_64. Але це **не** доводить усп╕шну
зб╕рку конкретного WSM system closure, встановлення ICD, runtime
binding або функц╕ональн╕сть GP107. Головна перешкода Free-проф╕лю
залиша╓ться окремою: GP107 GR потребу╓ FECS/GPCCS firmware, яке ма╓
нев╕льну л╕ценз╕ю та проходить через ACR.


## П╕дтримка драйвер╕в у типов╕й конф╕гурац╕╖ Linux-libre

У тому самому pinned Guix commit
`4e5195be20d9b124df8a8bb69213412236e4668e` типовий
[Linux-libre 7.3 x86_64 config](https://codeberg.org/guix/guix/src/commit/4e5195be20d9b124df8a8bb69213412236e4668e/gnu/packages/aux-files/linux-libre/7.3-x86_64.conf)
м╕стить так╕ символи:
- `CONFIG_DRM_I915=m` - Intel HD Graphics 530;
- `CONFIG_DRM_NOUVEAU=m` - NVIDIA Nouveau;
- `CONFIG_ALX=m` - Killer E2200;
- `CONFIG_SND_HDA_INTEL=m` ╕ `CONFIG_SND_HDA_CODEC_REALTEK=m` - HDA/Realtek;
- `CONFIG_SATA_AHCI=m` - SATA/AHCI;
- `CONFIG_NVME_CORE=y` ╕ `CONFIG_BLK_DEV_NVME=y` - NVMe;
- `CONFIG_USB_XHCI_HCD=y` ╕ `CONFIG_USB_XHCI_PCI=y` - xHCI;
- `CONFIG_MICROCODE=y` - п╕дтримка завантажувача CPU microcode.

Це означа╓, що типова конф╕гурац╕я ядра вже ма╓ потр╕бн╕ драйвери;
власн╕ kernel patches лише для ╖хнього вв╕мкнення не потр╕бн╕.
Але значення `m` або `y` у конф╕гурац╕╖ не доводить, що ядро
з╕брано, модуль потрапив до конкретного образу/initrd, прив'язався
до пристрою або пройшов функц╕ональний тест. Ц╕ стани не згортаються
в одне твердження ~п╕дтриму╓ться~.


### Не зм╕шувати Free та Compatibility kernel configs

`systems/wsm-gp107.modconfig` - ╕сторичний kernel-config кандидат з╕
старого proprietary Compatibility ISO. В╕н не ╓ вх╕дним файлом нового FPC
kernel image ╕ не використову╓ться активним build path. Його whitelist
вимика╓ `nouveau` та `i915`, оск╕льки ╕сторичний образ був задуманий для
NVIDIA 580.x; це не конф╕гурац╕я Free profile.

Free profile ма╓ спиратися на типовий Guix Linux-libre 7.3.5 config,
у якому `CONFIG_DRM_NOUVEAU=m` та `CONFIG_DRM_I915=m`. Не коп╕ювати
Compatibility `localmodconfig` до Free profile: це непом╕тно вилучило б
саме т╕ в╕дкрит╕ GPU drivers, як╕ ми перев╕ря╓мо. Старий ISO release path
залишився лише в git history ╕ не ╓ ц╕ллю зб╕рки.


## Досл╕дження драйвер╕в та незалежн╕ реал╕зац╕╖

Для переходу в╕д апаратних доказ╕в до незалежного в╕дкритого коду
використовуйте [процес REA -> upstream -> Guix](REA-TO-UPSTREAM-PROCESS.md).
В╕н визнача╓ меж╕ м╕ж low-level GP107 research, WSM hardware decisions,
upstream patches та пакетною ╕нтеграц╕╓ю.


## Зведена апаратна матриця

[H170 firmware/capability matrix](../hardware/H170-FIRMWARE-MATRIX.md)
зводить firmware dependencies, л╕ценз╕йн╕ обмеження та меж╕ Free profile.


## Пакети-кандидати для H170 Free (за pinned Guix lock)

Це **карта upstream package names**, а не п╕дтвердження ╖х розв'язання чи зб╕рки.
Для in-kernel драйвер╕в окремих Guix-рецепт╕в на кожен модуль не потр╕бно:
╖х постача╓ пакет ядра `linux-libre`. Користувацьк╕ граф╕чн╕ драйвери
Intel/NVK постача╓ один upstream пакет `mesa`.

| Апаратний шлях | Guix package candidates | Що саме покрива╓ кандидат |
|---|---|---|
| Intel MEI / HECI | `linux-libre` | модул╕ `mei` та `mei_me` |
| Intel HD Graphics 530 | `linux-libre`, `mesa` | kernel `i915` + Mesa Intel userspace |
| NVIDIA GP107 у Free research path | `linux-libre`, `mesa` | kernel `nouveau` + Mesa/NVK userspace; не закрива╓ firmware |
| Killer E2200 | `linux-libre` | kernel `alx` |
| Kingston NV2 NVMe | `linux-libre` | вбудований NVMe host path |
| Samsung SATA | `linux-libre` | kernel `ahci` |
| HDA audio | `linux-libre` | kernel `snd_hda_intel`; точний codec ще не п╕дтверджений |

У locked Guix snapshot package source вже показу╓, що Mesa 26.2.6 для
`x86_64-linux` збира╓ться з Vulkan drivers `amd,intel,intel_hasvk,nouveau,swrast,virtio`,
а типовий Linux-libre 7.3 x86_64 config ма╓ в╕дпов╕дн╕ kernel options.
Це дозволя╓ назвати `linux-libre` ╕ `mesa` як **кандидатн╕ upstream пакети**,
але не означа╓, що package query, Guix evaluation, build, closure, ISO presence,
initrd inclusion або hardware function пройшли.

У H170 Free manifest для кожного рядка тому лишаються
`package_resolution: not-assessed`, `runtime_binding: unknown` ╕
`functional_validation: not-run` (окр╕м окремого вже описаного MEI witness,
який не доводить WSM Guix runtime). Package names не ╓ WSM-owned recipes;
не створювати дубл╕кати upstream драйвер╕в у `wsm/packages/`.

### Firmware не ╓ частиною цього набору

- GP107 FECS/GPCCS та пов'язаний Nouveau GR firmware - nonfree; не включати
  до Free й не позначати package candidate до окремого clearance за #586.
- Skylake DMC/GuC та Intel CPU microcode - окрем╕ optional/nonfree capabilities;
  не додавати до Free closure.
- Не додавати загальний `linux-firmware` пакет лише заради цих пристро╖в:
  спершу потр╕бна точна file/closure/license перев╕рка та явне р╕шення.
- Proprietary NVIDIA 580.x / Nonguix - окремий opt-in Compatibility path,
  не Free candidate; його package resolution, ABI, license та redistribution
  лишаються неоц╕неними.

`pciutils` та `usbutils` - д╕агностичн╕ ╕нструменти ╕нвентаризац╕╖, не
kernel-driver packages. ╥хню присутн╕сть у live image сл╕д перев╕ряти окремо
в╕д ц╕╓╖ driver-candidate map.
