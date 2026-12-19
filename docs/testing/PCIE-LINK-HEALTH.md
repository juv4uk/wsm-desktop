# Протокол read-only перев╕рки PCIe AER та devlink health

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

- Статус: **proposed / validation protocol**
- Пов'язана задача: [#69](https://github.com/juv4uk/wsm-desktop/issues/69)
- Матриця тестування: [#8](https://github.com/juv4uk/wsm-desktop/issues/8)
- Upstream tooling audit: [#4](https://github.com/juv4uk/wsm-desktop/issues/4)
- Driver/runtime evidence: [#16](https://github.com/juv4uk/wsm-desktop/issues/16)
- Topology relationships: [#18](https://github.com/juv4uk/wsm-desktop/pull/42)

## 1. Призначення та меж╕

Протокол опису╓, як WSM може локально читати доступн╕ PCIe Advanced Error Reporting (AER) counters ╕, за наявност╕ в╕дпов╕дного драйвера, стан `devlink health`.

Це д╕агностичн╕ спостереження, а не сертиф╕кат справност╕ PCIe, не функц╕ональний тест пристрою й не глобальний verdict сум╕сност╕. Ненульовий л╕чильник сам по соб╕ не доводить, що конкретний endpoint несправний; нульовий не доводить, що link або пристр╕й здоровий.

Цей документ визнача╓ лише read-only протокол доказ╕в ╕ acceptance cases, а не реал╕зац╕ю збору. Не зм╕нювати schemas/, wsm_hwcheck/, collector або installer verdict logic у межах цього протоколу; реал╕зац╕йн╕ зм╕ни потребують окремого погодження з власниками #5/#6/#16/#18.

Автоматичний preflight лиша╓ться read-only. Заборонен╕ `setpci`, error injection, stress/throughput tests, link retraining, device reset, driver reload, firmware update/flash та recovery процедури.

## 2. PCIe AER: доступн╕ л╕чильники

Для AER-capable PCI functions ядро може експонувати так╕ attributes у `/sys/bus/pci/devices/<BDF>/`:

| Attribute | Зм╕ст | ╤нтерпретац╕я |
| --- | --- | --- |
| `aer_dev_correctable` | Correctable ERR_COR events, пов╕домлен╕ ц╕╓ю PCI function | Correctable errors; апаратний/програмний стек може виправити ╖х без втрати функц╕╖ |
| `aer_dev_nonfatal` | Uncorrectable non-fatal events, пов╕домлен╕ ц╕╓ю PCI function | Окремий клас uncorrectable errors; сам по соб╕ не доводить в╕дмову пристрою |
| `aer_dev_fatal` | Uncorrectable fatal events, пов╕домлен╕ ц╕╓ю PCI function | Fatal errors, пов╕домлен╕ цим компонентом |
| `aer_rootport_total_err_cor` | ERR_COR messages, отриман╕ Root Port | Сукупне спостереження Root Port, не л╕чильник одного endpoint |
| `aer_rootport_total_err_nonfatal` | ERR_NONFATAL messages, отриман╕ Root Port | Сукупне спостереження Root Port для його PCIe hierarchy |
| `aer_rootport_total_err_fatal` | ERR_FATAL messages, отриман╕ Root Port | Сукупне спостереження Root Port для його PCIe hierarchy |

Device-level attributes доступн╕ лише для компонент╕в, де ядро експону╓ AER statistics. Root-port totals доступн╕ лише для в╕дпов╕дних AER-capable Root Ports / Root Complex Event Collectors. ╤нш╕ attributes можуть бути в╕дсутн╕ через можливост╕ пристрою, ядра або платформи.

**Статус ABI:** ц╕ sysfs attributes задокументован╕ в Linux `Documentation/ABI/testing/sysfs-bus-pci-devices-aer`, тобто належать до testing ABI, а не до гарантовано стаб╕льного sysfs API. ╥хня наявн╕сть, назва або формат можуть зм╕нюватися м╕ж kernel releases. Кожне evidence record ма╓ збер╕гати `kernel_release`, точну назву attribute, BDF джерела та результат читання. Якщо attribute в╕дсутн╕й, перейменований або його формат не розп╕знано, результат - `unknown/not-collected`; не п╕дм╕няти його нулем ╕ не вгадувати нову назву.

### 2.1 Критичн╕ семантичн╕ обмеження

1. AER counters в╕дображають помилки, побачен╕ або пов╕домлен╕ саме тим компонентом, на якому прочитано counter. Endpoint-проблема може бути заф╕ксована link partner або Root Port; сам endpoint може показувати нуль.
2. Root Port totals агрегують пов╕домлення для PCIe hierarchy. Вони можуть включати помилки, як╕ Root Port бачить у соб╕; не приписувати ╖х автоматично downstream endpoint.
3. Один ERR_COR message може представляти к╕лька correctable errors. Тому `TOTAL_ERR_COR` не обов'язково дор╕вню╓ сум╕ детал╕зованих запис╕в.
4. В╕дсутн╕й або unreadable attribute означа╓ `not-collected` / `unknown`, а не нуль.
5. Ненульове значення не ╓ самост╕йною причиною блокувати ╕нсталяц╕ю; воно може бути накопиченим ╕сторичним сигналом.
6. Нульове значення означа╓ лише те, що саме цей counter показу╓ нуль, а не загальну справн╕сть.

Реал╕зац╕я Linux експону╓ AER statistics через read-only `DEVICE_ATTR_RO` attributes. ╤нш╕ AER attributes, включно з ratelimit controls, не ╓ частиною цього протоколу й не повинн╕ зм╕нюватися.

## 3. Read-only зб╕р snapshot

Наведена команда призначена для локального д╕агностичного режиму. Не встановлювати додатков╕ пакунки заради preflight; читати лише attributes, як╕ вже доступн╕:

```sh
for attr in /sys/bus/pci/devices/*/aer_dev_correctable \
            /sys/bus/pci/devices/*/aer_dev_nonfatal \
            /sys/bus/pci/devices/*/aer_dev_fatal \
            /sys/bus/pci/devices/*/aer_rootport_total_err_cor \
            /sys/bus/pci/devices/*/aer_rootport_total_err_nonfatal \
            /sys/bus/pci/devices/*/aer_rootport_total_err_fatal; do
  [ -r "$attr" ] || continue
  printf "%s\n" "$attr"
  cat "$attr"
done
```

Для кожного значення report збер╕га╓ BDF фактичного джерела, назву attribute, результат читання, kernel release та час спостереження. У зовн╕шньому зв╕т╕ використовувати report-local device ID; абсолютний sysfs path не ╓ стаб╕льним public identifier.

Якщо частина attributes недоступна, не переривати весь preflight. Позначати конкретн╕ джерела як `unknown` / `not-collected`.

### 3.1 Один snapshot ╕ delta

Один запуск preflight чита╓ snapshot. В╕н не повинен називати абсолютне значення "к╕льк╕стю помилок п╕д час ╕нсталяц╕╖" або "поточною частотою помилок".

Delta м╕ж двома snapshot-ами можна обчислювати лише за одночасного виконання умов:
- та сама boot session;
- той самий BDF ╕ той самий attribute;
- в╕домий монотонний порядок часу;
- нема╓ ознак reboot, driver/device reset або зм╕ни джерела.

Якщо л╕чильник зменшився, boot session зм╕нилася або provenance не зб╕га╓ться - delta ╓ `unknown`. Не припускати, що counter збер╕га╓ться м╕ж reboot або driver reload.

## 4. Attribution через topology

Counter належить PCI function, на як╕й його прочитано. Щоб пов'язати його з endpoint, потр╕бн╕ окрем╕ явн╕ topology relationships ╕з #18.

Заборонено:
- приписувати Root Port total найближчому або ╓диному endpoint;
- визначати джерело помилки за порядком PCI enumeration;
- вважати endpoint ╕з нульовими counters гарантовано справним;
- об'╓днувати Root Port та endpoint counters у сп╕льний total.

Якщо relationship в╕дсутн╕й або unknown, evidence лиша╓ться локальним для BDF джерела й не поширю╓ться на ╕нш╕ пристро╖.

## 5. Опц╕йний devlink health

Якщо `devlink` уже встановлений ╕ драйвер заре╓стрував health reporter, локальний виклик

```sh
devlink health show
```

може показати status/configuration цих reporter-╕в. Покриття залежить в╕д конкретного драйвера. В╕дсутн╕сть reporter-а означа╓ `not-available` / `not-collected`, а не "пристр╕й здоровий".

### Дозволено в автоматичному preflight
- `devlink health show` - лише GET/status/configuration query;
- заф╕ксувати, що binary/provider в╕дсутн╕й, reporter не заре╓стрований або доступ заборонений;
- локально збер╕гати м╕н╕мальний нормал╕зований результат без vendor/device dumps, як╕ не потр╕бн╕ для р╕шення.

### Не запускати автоматично
| Операц╕я | Причина |
| --- | --- |
| `devlink health recover` | Запуска╓ driver recovery та зм╕ню╓ стан пристрою |
| `devlink health test` | Створю╓ тестову health event ╕ може запустити recovery flow |
| `devlink health diagnose` | Виклика╓ driver callback; netlink operation вимага╓ admin permission |
| `devlink health dump show` / dump-get | За в╕дсутност╕ готового dump драйвер може створити новий |
| `devlink health dump clear` | Видаля╓ збережений dump |
| `devlink health set` | Зм╕ню╓ reporter configuration, включно з auto-recovery / auto-dump |

Ц╕ команди можуть бути доречн╕ в окремому support workflow, але лише п╕сля пояснення мети, оц╕нки ризику та явно╖ згоди користувача. Вони не ╓ частиною pre-install compatibility preflight.

## 6. ╤нтерпретац╕я для WSM

| Observation | Що можна сказати | Чого не можна сказати |
| --- | --- | --- |
| AER attributes в╕дсутн╕ | Джерело не з╕бране або не п╕дтриму╓ться | Що PCIe errors в╕дсутн╕ |
| Доступн╕ counters = 0 | Ц╕ counters нараз╕ показують нуль | Що link або пристр╕й повн╕стю справн╕ |
| Correctable counter > 0 | Компонент пов╕домив correctable AER events | Що endpoint несправний або помилки тривають зараз |
| Non-fatal / fatal counter > 0 | Компонент пов╕домив в╕дпов╕дний клас uncorrectable events | Що саме цей endpoint ╓ джерелом без topology attribution |
| Root Port total > 0 | Root Port отримував AER messages у сво╖й hierarchy | Що конкретний downstream endpoint ╓ винуватцем |
| devlink reporter status доступний | Драйвер експону╓ reporter ╕ його статус | Що вс╕ функц╕╖ пристрою працюють |
| devlink reporter в╕дсутн╕й | Provider не надав цей тип evidence | Що пристр╕й здоровий |

AER / devlink observations можуть п╕дтримати пояснювальне попередження або рекомендац╕ю перев╕рити hardware, firmware чи cabling у support mode. Вони не повинн╕ самост╕йно встановлювати hard-stop сум╕сност╕, обирати target disk або дозволяти/забороняти backend deployment.

## 7. Acceptance matrix

| Case | Оч╕куваний результат |
| --- | --- |
| AER tree / attribute в╕дсутн╕й | `not-collected`; preflight продовжу╓ться |
| Permission denied | Конкретне джерело `unavailable`; не п╕дм╕няти нулем |
| Нульов╕ counters | `observed-zero`, не `healthy` |
| Ненульовий correctable | Окреме correctable observation; не hard-stop |
| Ненульовий non-fatal / fatal | В╕дпов╕дний severity observation ╕з BDF source |
| Root Port total nonzero, endpoint zero | Attribution лиша╓ться root-port-local |
| Topology relationship unknown | Endpoint attribution = `unknown` |
| Boot session зм╕нилася | Delta = `unverifiable` |
| Counter regression | Delta = `unverifiable` |
| devlink binary / reporter в╕дсутн╕й | `not-available` / `not-registered` |
| Потр╕бн╕ diagnose / dump / recover / test | Автоматичний preflight ╖х не виклика╓ |

## 8. Джерела

- [Linux sysfs PCI AER ABI](https://github.com/torvalds/linux/blob/master/Documentation/ABI/testing/sysfs-bus-pci-devices-aer) - attributes, ?as seen/reported? semantics та Root Port attribution.
- [Linux PCIe AER HOWTO](https://www.kernel.org/doc/html/latest/PCI/pcieaer-howto.html) - error classes та модель обробки.
- [Linux AER implementation](https://github.com/torvalds/linux/blob/master/drivers/pci/pcie/aer.c) - `DEVICE_ATTR_RO` counters.
- [Linux devlink health](https://docs.kernel.org/6.19/networking/devlink/devlink-health.html) - reporter lifecycle, dumps та recovery.
- [devlink netlink specification](https://docs.kernel.org/netlink/specs/devlink.html) - GET / SET / RECOVER / DIAGNOSE / DUMP operations ╕ permissions.

Документ визнача╓ безпечн╕ правила збору. В╕н не стверджу╓, що будь-який AER counter, devlink reporter або ф╕зичний PCIe link уже перев╕рено на машин╕ користувача.