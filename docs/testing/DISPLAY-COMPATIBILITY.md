# Протокол перев╕рки сум╕сност╕ диспле╖в ╕ мон╕тор╕в WSM

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

- Статус: **proposed / validation protocol**
- Пов'язана задача: [#20](https://github.com/juv4uk/wsm-desktop/issues/20)
- Батьк╕вська матриця: [#8](https://github.com/juv4uk/wsm-desktop/issues/8)
- Контракти доказ╕в: [#5 - hardware report](https://github.com/juv4uk/wsm-desktop/issues/5), [#18 - topology](https://github.com/juv4uk/wsm-desktop/issues/18)
- Межа ╕нсталятора: [#12 - installer handoff](https://github.com/juv4uk/wsm-desktop/issues/12)

## 1. Мета

Цей протокол визнача╓, як збирати й оц╕нювати докази щодо граф╕чного адаптера, DRM/KMS connector-╕в ╕ ф╕зичних диспле╖в до встановлення WSM.

В╕н не визнача╓ нову JSON-схему та не реал╕зу╓ collector. Протокол спожива╓ наявн╕ зв╕ти й явн╕ зв'язки з #18. Якщо зв'язок GPU -> connector -> display не представлений доказом, в╕н залиша╓ться **unknown**.

Головне правило: **заявлена мон╕тором можлив╕сть != можлив╕сть, яку нада╓ поточний драйвер != реально перев╕рений режим виводу**.

## 2. Р╕вн╕ доказ╕в

| Р╕вень | Що спостер╕га╓мо | Що можна стверджувати | Чого стверджувати не можна |
| --- | --- | --- | --- |
| D0 - GPU inventory | GPU, PCI ID, kernel, driver binding | GPU виявлено; вказаний драйвер прив'язаний, якщо це п╕дтверджено джерелом | Що DRM/KMS або вив╕д зображення працю╓ |
| D1 - DRM topology | DRM card, connector, явн╕ зв'язки з GPU | Як╕ connector-и експону╓ поточний kernel/driver | Що до connector-а ф╕зично п╕дключений конкретний мон╕тор, якщо нема╓ окремого доказу |
| D2 - sink observation | connector status, EDID blob, kernel-exposed modes | Ядро пов╕домля╓ про стан connector-а та доступн╕ йому режими | Що кожен режим EDID п╕дтриму╓ться GPU/кабелем або усп╕шно працю╓ |
| D3 - active runtime state | активний CRTC/connector/mode через в╕дпов╕дний userspace/compositor ╕нтерфейс | У поточн╕й сес╕╖ пов╕домля╓ться активний режим | Що зображення в╕зуально коректне або стаб╕льне |
| D4 - user-visible functional check | Користувач п╕дтвердив видиме зображення на потр╕бному ф╕зичному диспле╖ у записаному режим╕ | Конкретна комб╕нац╕я GPU/connector/display/mode пройшла обмежену функц╕ональну перев╕рку | Загальну сум╕сн╕сть з ус╕ма режимами, кабелями, портами чи майбутн╕ми ядрами |

Результат ма╓ збер╕гати р╕вень доказу та джерело. D4 не можна генерувати автоматично з D0-D3.

## 3. Безпечний зб╕р read-only evidence

Ус╕ команди нижче призначен╕ для читання. ╥х доступн╕сть ╕ точний формат залежать в╕д live image, прав користувача, ядра та верс╕╖ ╕нструмента. Перед використанням записати верс╕╖ ╕нструмент╕в; не встановлювати пакунки й не додавати binary caches лише заради preflight.

### 3.1 Контекст системи

~~~sh
uname -r
lspci -nnk
~~~

Не збер╕гати та не експортувати `/proc/cmdline` ц╕лком: kernel command line може м╕стити локальн╕ шляхи, мережев╕ параметри, boot credentials або ╕нш╕ чутлив╕ значення. Якщо для в╕дтворення справд╕ потр╕бен окремий параметр, використовувати лише явно allowlisted parser для конкретних несекретних ключ╕в; нев╕дом╕ ключ╕ в╕дкидати, значення редагувати, raw command line н╕коли не записувати до report або CI log.

Збер╕гати т╕льки потр╕бн╕ для в╕дтворення поля: kernel release, allowlisted non-sensitive boot facts (якщо так╕ потр╕бн╕), PCI vendor/device/subsystem IDs, GPU class та фактичний driver binding. Перед експортом видалити hostname та ╕нш╕ локальн╕ ╕дентиф╕катори, якщо вони потрапили до журналу.

### 3.2 DRM connector-и через sysfs

~~~sh
for d in /sys/class/drm/card*-*; do
  [ -d "$d" ] || continue
  printf '%s\n' "$d"
  [ -r "$d/status" ] && printf 'status: ' && cat "$d/status"
  [ -r "$d/enabled" ] && printf 'enabled: ' && cat "$d/enabled"
  [ -r "$d/modes" ] && { printf 'kernel modes:\n'; cat "$d/modes"; }
done
~~~

Це snapshot kernel-exposed стану. Каталог або назва connector-а - не стаб╕льний hardware identifier. status=connected означа╓, що драйвер вважа╓ sink п╕дключеним; це не перев╕рка якост╕ сигналу чи видимого зображення. modes - режими, як╕ ядро експону╓ для connector-а, а не список функц╕онально перев╕рених режим╕в.

### 3.3 DRM/KMS inventory через libdrm

Якщо modetest уже присутн╕й у live image, спочатку заф╕ксувати modetest --help та верс╕ю пакунка. Для ╕нвентаризац╕╖ використовувати лише query options, наприклад:

~~~sh
modetest -c -e -p
~~~

Ц╕ опц╕╖ призначен╕ для перел╕ку connectors, encoders, CRTCs ╕ planes. Не використовувати режими тестування/зм╕ни стану на етап╕ read-only preflight: зокрема не передавати -s, -P, -w, -r або ╕нш╕ параметри, що встановлюють mode, plane чи property. Якщо команда вимага╓ прив╕ле╖в або не може безпечно працювати поруч ╕з активним compositor-ом, пропустити ╖╖ та позначити джерело як недоступне; не зупиняти граф╕чну сес╕ю.

Вив╕д modetest залежить в╕д верс╕╖ libdrm ╕ драйвера. Не парсити його як стаб╕льний машинний API без окремого versioned adapter-а.

### 3.4 EDID

EDID належить конкретному DRM connector-у. Для д╕агностики можна передати один connector EDID-файл у edid-decode, якщо ця утил╕та вже встановлена:

~~~sh
edid-decode --version
edid-decode --hide-serial-numbers --skip-hex-dump /sys/class/drm/cardX-CONNECTOR/edid
~~~

Перший запуск чита╓ ориг╕нальн╕ байти й придатний для приватно╖ перев╕рки EDID, зокрема checksum. Не об'╓днувати EDID к╕лькох connector-╕в в один пот╕к ╕ не збер╕гати raw EDID або manufacturer/product/name/serial strings у публ╕чному проф╕л╕ за замовчуванням. Опц╕я `--skip-hex-dump` прибира╓ початковий hex dump, а `--hide-serial-numbers` маску╓ сер╕йн╕ номери в текстовому вивод╕, але ц╕ прапорц╕ **не гарантують повного видалення ╕дентиф╕катор╕в**. Будь-який експорт EDID-derived manufacturer/model strings потребу╓ окремо об╜рунтовано╖ мети й явно╖ згоди; за замовчуванням експортувати лише opaque report-local display ID та сан╕тизован╕ capability facts.

**Не використовувати `--replace-unique-ids` для перев╕рки ц╕л╕сност╕ ориг╕налу:** ця опц╕я зам╕ню╓ ун╕кальн╕ ╕дентиф╕катори та перерахову╓ EDID checksums, тому може приховати checksum-помилки, як╕ були в початкових байтах. ╥╖ можна застосувати лише в окремому другому проход╕ для формування сан╕тизованого текстового представлення; результат такого проходу не ╓ доказом checksum-ц╕л╕сност╕ ориг╕нального EDID. Якщо потр╕бен локальний д╕агностичний файл, в╕н залиша╓ться приватним ╕ видаля╓ться п╕сля перев╕рки за правилами власника системи.

### 3.4.1 Структурований DRM/DisplayID inventory (опц╕йно)

Якщо у live image вже ╓ в╕дпов╕дн╕ ╕нструменти, можна з╕брати локальний структурований snapshot через:

~~~sh
drm_info -j
~~~

drm_info -j поверта╓ JSON-представлення DRM devices/properties. Розбирати його лише адаптером, прив'язаним до перев╕рено╖ верс╕╖; не вважати його форматом WSM report ╕ не переносити поля напряму в schema без узгодження з #5/#6. Вив╕д може м╕стити ╕дентиф╕кац╕йн╕ дан╕ GPU/мон╕тора - обробляти його локально, редагувати до експорту та **не запускати upload у DRM database**.

libdisplay-info 0.4.0 (рел╕з 23.07.2026) п╕дтриму╓ DisplayID v1 Type IV timings та DisplayID v2 CTA-861 data blocks. Це перспективний parser для додатково╖ ╕нтерпретац╕╖ EDID/DisplayID, але не зам╕на kernel-exposed KMS properties, не доказ активного режиму й не functional pass. Перевагу в╕ддавати high-level API; low-level API ма╓ breaking changes у 0.4.0.

Джерела: [drm_info upstream](https://gitlab.freedesktop.org/emersion/drm_info), [libdisplay-info 0.4.0 release notes](https://mail-archive.com/wayland-devel%40lists.freedesktop.org/msg44365.html).

**Важливо:** kernel DRM/KMS документац╕я рекоменду╓ userspace брати режими з KMS properties, а не повторно обчислювати ╖х ╕з EDID: ядро може застосовувати quirks, limits та fixups. Тому EDID decoder - допом╕жне джерело ╕дентиф╕кац╕╖/д╕агностики, а не авторитетний список режим╕в для р╕шення ╕нсталятора.

### 3.5 Активний режим

Активний режим треба зчитувати з ╕нтерфейсу, який в╕дпов╕да╓ поточн╕й граф╕чн╕й сес╕╖:
- X11: xrandr --current, якщо команда доступна та сес╕я справд╕ X11;
- Wayland: в╕дпов╕дний read-only ╕нтерфейс/утил╕та конкретного compositor-а, якщо в╕н доступний;
- DRM-only/live fallback: заф╕ксувати, що active mode не з╕брано, якщо нема╓ перев╕реного read-only джерела.

Не трактувати EDID preferred/native timing або sysfs modes як поточний активний режим. Не запускати mode-setting команду лише для того, щоб отримати "кращий" доказ.

## 4. Функц╕ональна перев╕рка користувачем

D4 дозволений лише п╕сля окремо╖, явно погоджено╖ перев╕рки. Вона не ╓ частиною автоматичного inventory.

Для кожного ф╕зичного дисплея окремо:
1. Переконатися, що користувач зна╓, який саме екран перев╕ря╓ться; не визначати ф╕зичний екран за connector name або порядком.
2. Записати GPU, connector ID (report-local), явний topology edge та opaque report-local display ID ╕з сан╕тизованими capability facts. Не експортувати manufacturer/model/name strings з EDID за замовчуванням; ╖х можна додати лише за окремо╖ об╜рунтовано╖ мети й явно╖ згоди. Кабель/перех╕дник ф╕ксувати лише з╕ сл╕в користувача.
3. Записати фактичний активний режим, частоту, масштабування, pixel format / color depth, якщо ц╕ дан╕ доступн╕ з поточно╖ сес╕╖.
4. Попросити користувача п╕дтвердити, що зображення ╓ на правильному екран╕, чита╓ться, не обр╕зане та не ма╓ пом╕тних артефакт╕в, мерехт╕ння чи пер╕одичних втрат сигналу п╕д час короткого звичайного використання.
5. Позначити перев╕рку як **pass** т╕льки для ц╕╓╖ конкретно╖ комб╕нац╕╖. Якщо користувач не може п╕дтвердити результат, нема╓ доступу до екрана або режим не перев╕рявся - **not-tested**, а не pass.
6. Не зм╕нювати пост╕йн╕ налаштування, firmware, boot options або ф╕зичн╕ п╕дключення без окремо╖ згоди.

Для multi-monitor:
- кожен connector/display перев╕ря╓ться окремо;
- додатково ф╕ксу╓ться саме одночасна комб╕нац╕я екран╕в, ╖хн╕ режими й розташування;
- усп╕х одного дисплея не переноситься на ╕нш╕;
- нев╕домий topology edge не заповню╓ться евристично.

Перев╕рка одного режиму не доводить роботу вс╕х advertised modes. Для ширшого проф╕лю повторювати перев╕рку лише для конкретно заявлених ц╕льових режим╕в ╕ комб╕нац╕й.

## 5. Критер╕╖ результату

| Результат | Критер╕й |
| --- | --- |
| observed | Джерело прочитало в╕дпов╕дний факт; це не functional pass |
| pass | ╢ D4 user-visible п╕дтвердження для точно записано╖ конф╕гурац╕╖ |
| fail | Перев╕рка виконана, але зображення в╕дсутн╓ або ма╓ задокументований дефект |
| not-tested | Перев╕рку не виконували або нема╓ користувацького п╕дтвердження |
| unknown | Не вистача╓ доказ╕в для висновку, зокрема нема╓ над╕йного topology link |

Невдале читання EDID саме по соб╕ не означа╓, що мон╕тор несум╕сний. В╕дсутн╕сть connector-а, який можна ╕дентиф╕кувати, також не доводить в╕дсутн╕сть ф╕зичного порту: це може бути обмеження поточного драйвера, kernel, firmware або live image.

## 6. М╕н╕мальний запис проф╕лю

Один запис на кожну перев╕рену конф╕гурац╕ю:

| Поле | Значення |
| --- | --- |
| Profile ID | Локальний випадковий ID проф╕лю, без сер╕йного номера |
| Environment | VM або physical; н╕коли не зм╕шувати |
| Kernel / driver | Точн╕ верс╕╖ та фактичне binding evidence |
| GPU | PCI IDs, report-local device ID |
| DRM connector | Report-local ID, тип ╕ status observation |
| Display | Opaque report-local ID та сан╕тизован╕ capability facts; manufacturer/model strings - лише за окремо об╜рунтовано╖ мети й явно╖ згоди |
| Topology evidence | Relationship ID/type/source або unknown |
| Advertised modes | KMS-exposed modes; EDID parse - окрема дов╕дкова ╕нформац╕я |
| Active mode | Фактичний режим ╕з джерелом або not-collected |
| Functional check | Pass/fail/not-tested, хто п╕дтвердив ╕ коли |
| Tested combination | Для multi-monitor - ус╕ диспле╖ й одночасн╕ режими |
| Limitations | Кабель/adapter unknown, HDR/VRR not-tested, ╕нш╕ обмеження |
| Provenance | ╤нструмент ╕ верс╕я, команда, timestamp, evidence source |

Не включати serial number мон╕тора, raw EDID, hostname, MAC, UUID, WWN, IP чи ╕нш╕ стаб╕льн╕ ╕дентиф╕катори. Зовн╕шн╓ завантаження probe data не ╓ частиною цього протоколу.

## 7. Меж╕ висновку для installer-а

- D0-D2 можуть допомогти пояснити, що виявлено та як╕ можливост╕ експону╓ поточний стек.
- D3 показу╓ runtime state поточно╖ сес╕╖, але не гаранту╓ в╕зуально╖ коректност╕.
- D4 п╕дтверджу╓ лише протестовану комб╕нац╕ю й не да╓ ун╕версального сертиф╕ката сум╕сност╕.
- Unknown display path може бути критичним для ╕нтерактивного встановлення, але installer ма╓ враховувати реальн╕ альтернативи (╕нший перев╕рений дисплей або доступний ╕нший сценар╕й), а не глобально оголошувати весь комп'ютер несум╕сним.
- Нев╕дом╕ topology relationships залишаються unknown до появи evidence у верс╕йованому зв╕т╕.

## 8. Джерела

- Linux kernel, [DRM/KMS documentation](https://docs.kernel.org/gpu/drm-kms.html): connector status, modes, EDID property та правило використовувати kernel-exposed KMS properties зам╕сть повторного парсингу EDID modes.
- Linux kernel, [DRM UAPI](https://docs.kernel.org/gpu/drm-uapi.html): userspace-facing connector/property semantics.
- libdrm modetest: query/test options залежать в╕д верс╕╖; локальний modetest --help ╓ обов'язковою перев╕ркою доступних опц╕й перед використанням.
- edid-decode: перев╕ряти п╕дтримку privacy flags у локальн╕й верс╕╖ через edid-decode --help; не публ╕кувати raw EDID.

Цей документ ╓ протоколом про╓кту, а не твердженням, що наведен╕ тести вже виконан╕ на ф╕зичному обладнанн╕ WSM.
