# Протокол перев╕рки мережево╖ готовност╕ та offline-╕нсталяц╕╖ WSM

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

- Статус: **proposed / validation protocol**
- Пов'язана задача: [#25](https://github.com/juv4uk/wsm-desktop/issues/25)
- Батьк╕вська матриця: [#8](https://github.com/juv4uk/wsm-desktop/issues/8)
- Upstream-аудит: [#4](https://github.com/juv4uk/wsm-desktop/issues/4)
- Контракти: [#12 - installer handoff](https://github.com/juv4uk/wsm-desktop/issues/12), [#24 - scenario capability matrix](https://github.com/juv4uk/wsm-desktop/issues/24)

## 1. Мета та принцип

Протокол визнача╓, як╕ мережев╕ докази потр╕бн╕ для конкретного сценар╕ю встановлення WSM, не перетворюючи ~нема╓ ╤нтернету~ на автоматичну несум╕сн╕сть комп'ютера.

**Мережа - це ланцюг незалежних умов, а не один прапорець online:**

виявлений адаптер -> driver binding -> link/carrier або Wi-Fi association -> IP configuration -> route -> DNS -> доступн╕сть конкретного потр╕бного джерела.

Кожен р╕вень ма╓ власний доказ. Усп╕х попереднього р╕вня не доводить усп╕х наступного. Доступн╕сть загального ╤нтернету також не доводить доступн╕сть pinned channel, substitute/cache або ╕ншого ресурсу, потр╕бного обраному backend-проф╕лю.

## 2. Р╕вн╕ доказ╕в

| Р╕вень | Доказ | Що можна стверджувати | Що не можна виводити |
| --- | --- | --- | --- |
| N0 - inventory | PCI/USB adapter, interface, explicit parent relationship | Адаптер/╕нтерфейс виявлено | Що драйвер прив'язаний або мережа працю╓ |
| N1 - driver | sysfs driver binding / в╕дпов╕дний kernel evidence | Драйвер прив'язаний до конкретно╖ функц╕╖ | Що ╓ carrier, association або IP |
| N2 - link | Ethernet carrier або факт Wi-Fi association, якщо джерело доступне | Ф╕зичний/рад╕оканал пов╕домля╓ про link | Що DHCP, route, DNS або зовн╕шн╕й endpoint працю╓ |
| N3 - addressing | IPv4/IPv6 address та стан конф╕гурац╕╖ | ╤нтерфейс ма╓ адресу | Що ╕сну╓ придатний маршрут до потр╕бного ресурсу |
| N4 - route | Таблиця маршрут╕в / route lookup до ц╕льового endpoint | Поточна система ма╓ маршрут для конкретного destination | Що DNS або TLS/HTTP endpoint доступний |
| N5 - DNS | Усп╕шне розв'язання конкретного allowlisted hostname | Resolver повернув адресу для цього hostname | Що TCP/TLS або серв╕с доступний |
| N6 - endpoint | Явно погоджена перев╕рка конкретного pinned source/cache endpoint | Цей endpoint в╕дпов╕в у момент перев╕рки | Що ╕нш╕ дзеркала, вс╕ пакети або весь ╤нтернет доступн╕ |

В╕дсутн╕сть даних у зв╕т╕ не можна трактувати як негативний або позитивний факт. `not-collected` - це **маркер покриття collector-а**, який поясню╓, чому спостереження нема╓; це не verdict capability. Пох╕дний verdict для такого р╕вня ма╓ бути `unknown` ╕з збереженням причини `not-collected`, coverage boundary та provenance. Не зм╕шувати його з `not-tested` (перев╕рку не запускали) або `not-detected` (повний релевантний enumeration pass не знайшов об'╓кт). `not-collected` н╕коли не задовольня╓ installation-/first-boot-critical evidence gate.

## 3. Read-only ╕нвентаризац╕я

Команди нижче ╓ прикладами для Linux live-середовища. Використовувати лише т╕ ╕нструменти, як╕ вже присутн╕; не встановлювати пакети, не п╕дн╕мати ╕нтерфейси та не зм╕нювати конф╕гурац╕ю п╕д час preflight.

### 3.1 ╤нтерфейси й адреси

~~~sh
ip -brief link
ip -brief address
ip route show
~~~

Ц╕ команди показують ╕нтерфейси, адреси й маршрути. Вони не доводять доступн╕сть endpoint-а. Перед публ╕кац╕╓ю редагувати MAC, IP, локальн╕ п╕дмереж╕, hostname та ╕нш╕ ╕дентиф╕катори.

Для окремого ╕нтерфейсу можна читати sysfs carrier, якщо файл доступний:

~~~sh
cat /sys/class/net/INTERFACE/carrier
~~~

Значення carrier не ╓ ун╕версальним доказом Wi-Fi association ╕ не зам╕ню╓ окремо╖ перев╕рки для wireless.

### 3.2 Драйвер та Wi-Fi

Для PCI/USB функц╕й використовувати вже з╕бран╕ sysfs/modalias/driver-binding докази з hardware report. Не визначати батьк╕вський пристр╕й мережевого ╕нтерфейсу за назвою або порядком; використовувати explicit topology edge з #18, якщо в╕н присутн╕й.

Для Wi-Fi не запускати scan п╕д час автоматичного preflight. Команда на кшталт iw dev INTERFACE link може показати association, але також розкрива╓ SSID/BSSID та ╕нш╕ локальн╕ дан╕. ╥╖ дозволено використовувати лише в локальному д╕агностичному режим╕ з редагуванням цих пол╕в; вони не потрапляють у публ╕чний проф╕ль.

### 3.3 DNS

Якщо systemd-resolved присутн╕й, resolvectl status ╓ read-only способом побачити поточний DNS стан. Вив╕д може м╕стити адреси DNS-сервер╕в, search domains та interface names - не публ╕кувати його без редагування.

DNS query - це вже мережевий запит. Виконувати його лише для hostname, який належить до конкретного pinned backend source allowlist ╕ потр╕бен обраному сценар╕ю. Не використовувати дов╕льний домен як ~тест ╤нтернету~.

П╕сля allowlisted DNS lookup, якщо потр╕бно перев╕рити саме локальний виб╕р маршруту до отримано╖ адреси, можна виконати read-only lookup:

~~~sh
ip route get ENDPOINT_IP
~~~

П╕дставляти лише IP, отриману для дозволеного pinned endpoint. Команда показу╓, який маршрут обере ядро; вона **не** надсила╓ пакет ╕ не доводить доступн╕сть TCP/TLS/HTTP сервера. Не публ╕кувати повну IP-адресу або локальн╕ gateway/interface details без редагування. Для IPv6 використовувати `ip -6 route get ENDPOINT_IPV6`. Якщо allowlisted hostname ма╓ к╕лька A/AAAA в╕дпов╕дей, за потреби перев╕рити маршрут до кожно╖ адреси окремо; результат одн╕╓╖ адреси не переносити на ╕нш╕.

## 4. Endpoint reachability - лише з явною згодою

N6 не ╓ частиною безумовного inventory. Перед перев╕ркою installer ма╓ показати:
- який саме backend/profile обрано;
- який pinned source, substitute або metadata endpoint буде перев╕рено;
- нав╕що цей endpoint потр╕бен;
- що саме буде в╕дправлено (hostname lookup або короткий HTTPS request);
- як╕ мережев╕ метадан╕ стануть видимими: DNS resolver може бачити запитаний hostname та адресу джерела запиту; HTTPS endpoint бачить адресу peer, з яко╖ прийшло з'╓днання (зазвичай NAT/proxy egress address, а не обов'язково публ╕чна адреса самого ПК), а також hostname/протокол запиту;
- що в╕дпов╕дний resolver або endpoint може логувати ц╕ дан╕; preflight не повинен збирати чи публ╕кувати цю адресу у hardware report;
- що перев╕рка не завантажу╓ пакети, не дода╓ ключ╕ й не зм╕ню╓ систему.

Перев╕ряти т╕льки endpoints, як╕ походять ╕з заф╕ксовано╖ конф╕гурац╕╖ обраного проф╕лю. Не використовувати загальн╕ ~speed test~, випадков╕ URL, порт-сканування або дов╕льний список дзеркал.

HTTP HEAD не ╓ ун╕версальним тестом: деяк╕ сервери його не п╕дтримують, а усп╕шний DNS lookup не гаранту╓ TLS/HTTP доступност╕. Якщо endpoint не п╕дтриму╓ безпечний короткий probe або точний метод не визначений, результат - unknown/not-tested, а не failed.

Не передавати credentials, cookies, особист╕ токени або повний конф╕гурац╕йний файл. Не виконувати package fetch/build у межах N6. Доступн╕сть substitute перев╕ря╓ться окремо в╕д доступност╕ upstream source.

## 5. Offline-first р╕шення

Для кожного сценар╕ю installer ма╓ визначити його реальн╕ мережев╕ залежност╕ за pinned inputs та фактичним станом локального середовища.

| Сценар╕й | Мережева умова | Повед╕нка |
| --- | --- | --- |
| Offline install | Ус╕ потр╕бн╕ inputs/closures уже доступн╕ локально | Можна продовжити без мереж╕, якщо ╕нш╕ критичн╕ умови виконан╕ |
| Network-assisted install | Конкретн╕ pinned sources/substitutes потр╕бн╕ для в╕дсутн╕х inputs | Перев╕рити саме ц╕ endpoints за згодою; недоступн╕сть потр╕бного джерела блоку╓ лише цей сценар╕й |
| Optional online features | Оновлення, додатков╕ пакети, добров╕льна телеметр╕я або зовн╕шня кореляц╕я | Попередження/в╕дкладення; не блокувати базове встановлення |
| Wired fallback | Wi-Fi в╕дсутн╕й, але перев╕рений Ethernet доступний | Використати Ethernet як альтернативу |
| Offline fallback | Нема╓ робочого network path, але локальн╕ inputs повн╕ | Залишити offline path доступним |

Не припускати, що ~пакет ╓ в ╕ндекс╕~ означа╓, що в╕н уже доступний у live image або локальному store. Аналог╕чно, наявн╕сть мереж╕ не доводить, що pinned revision, signing key чи substitute trust налаштован╕ правильно.

Нев╕домий стан Wi-Fi не повинен блокувати сценар╕й, який ма╓ перев╕рений Ethernet або повн╕стю локальн╕ inputs. Нев╕домий endpoint для обов'язкового в╕дсутнього input може блокувати лише network-assisted сценар╕й, доки не обрано перев╕рену альтернативу.

## 6. Privacy та безпека

Не збирати й не публ╕кувати:
- Wi-Fi password, PSK, credentials, tokens, cookies;
- SSID/BSSID, MAC, hostname, повн╕ IP-адреси;
- повний resolver configuration, search domains або локальну тополог╕ю мереж╕;
- повн╕ DHCP leases чи журнали, що можуть м╕стити ╕дентиф╕катори користувача.

Не виконувати:
- Wi-Fi scans або password/portal discovery;
- port scans, packet captures, throughput/stress tests;
- автоматичн╕ uploads hardware probes;
- зм╕ну interface state, routes, DNS, firewall чи network-manager configuration;
- встановлення драйвер╕в, firmware або пакет╕в.

## 7. Результати та profile record

| Результат | Значення |
| --- | --- |
| observed | Локальний факт прочитаний; сам по соб╕ не означа╓ мережеву готовн╕сть |
| pass | Конкретний р╕вень пройшов визначену перев╕рку |
| fail | Перев╕рка виконана ╕ конкретна умова не виконана |
| not-tested | Перев╕рка не запускалася або потребувала згоди, яко╖ не було |
| unknown | Джерело недоступне, суперечливе або недостатн╓ |

М╕н╕мальний запис для сценар╕ю:
- profile/scenario ID та backend ID;
- environment: VM або physical;
- interface report-local ID ╕ topology evidence або unknown;
- driver-binding source;
- link/address/route/DNS р╕вн╕ з окремими результатами;
- required endpoint allowlist з джерелом у pinned configuration;
- чи дав користувач згоду на N6 п╕сля disclosure hostname, endpoint та source/egress-IP visibility;
- endpoint result, timestamp ╕ метод, якщо перев╕рку виконано; source/egress IP не збер╕га╓ться в публ╕чному profile record;
- local input/closure availability evidence;
- offline alternative та п╕дстави ╖╖ доступност╕;
- redacted provenance: tool/version/command.

## 8. Вза╓мод╕я з installer-ом

- Не показувати один глобальний прапорець ~Internet works~ як доказ ус╕х мережевих вимог.
- Пояснювати, який саме р╕вень нев╕домий або не пройшов перев╕рку.
- Не блокувати offline scenario через в╕дсутн╕сть мереж╕, якщо його потр╕бн╕ inputs п╕дтверджено локально.
- Не блокувати вс╕ сценар╕╖ через в╕дсутн╕сть одного мережевого адаптера, якщо ╓ ╕нший перев╕рений шлях.
- Не пропонувати executable plan для network-assisted сценар╕ю, якщо обов'язков╕ в╕дсутн╕ inputs не можуть бути отриман╕ з перев╕реного джерела.
- В╕докремлювати мережеву готовн╕сть в╕д дов╕ри до канал╕в, signing keys та package provenance: це окрем╕ перев╕рки backend-а.

## 9. Джерела та обмеження

- Linux iproute2: ip link, ip address та ip route мають окрем╕ show/list операц╕╖; використовувати т╕льки read-only форми, не set/add/replace/flush.
- systemd, [resolvectl manual](https://www.freedesktop.org/software/systemd/man/latest/resolvectl.html): status показу╓ поточний DNS стан; query викону╓ DNS resolution ╕ тому ╓ окремою мережевою д╕╓ю.
- Конкретн╕ network-manager/iw ╕нтерфейси залежать в╕д live image та верс╕й. Перев╕ряти локальний --help/man ╕ не вважати ╖х обов'язковою частиною м╕н╕мального preflight.

Цей документ визнача╓ протокол ╕ не стверджу╓, що будь-яка ф╕зична мережа чи backend endpoint уже перев╕рен╕.
