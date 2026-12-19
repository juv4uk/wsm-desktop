# Контракт тополог╕╖ обладнання WSM

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

- Статус: **proposed / review draft**
- Критичний шлях: **н╕** - контракт тополог╕╖ не входить у перший preview
- Власник контракту зв╕ту: [#5 - versioned hardware evidence report](https://github.com/juv4uk/wsm-desktop/issues/5)
- Власник тополог╕╖: [#18 - device and interface topology](https://github.com/juv4uk/wsm-desktop/issues/18)
- Пов'язан╕ роботи: [#6 - inventory collector](https://github.com/juv4uk/wsm-desktop/issues/6), [#12 - installer handoff](https://github.com/juv4uk/wsm-desktop/issues/12)

## 1. Мета ╕ меж╕

Плоский список пристро╖в не опису╓, яка функц╕я належить USB composite device, який драйвер прив'язаний саме до USB-╕нтерфейсу, який GPU створив DRM-конектор, або до якого контролера належить мережевий чи block device.

Цей контракт пропону╓ невеликий граф зв'язк╕в усередин╕ одного hardware report. В╕н ма╓ збер╕гати р╕зницю м╕ж:

- **вузлом** - пристро╓м або лог╕чним об'╓ктом, який ма╓ власну спостережувану ╕дентичн╕сть у поточному зв╕т╕;
- **зв'язком** - спрямованим твердженням м╕ж двома вузлами;
- **доказом** - конкретним kernel/sysfs спостереженням або явно описаним пох╕дним висновком;
- **силою твердження** - безпосередньо в╕дкритий ядром зв'язок, детерм╕нований пох╕дний зв'язок або обережно позначена ╕нференц╕я.

Цей документ не визнача╓ ф╕зичну схему материнсько╖ плати, не в╕дновлю╓ маршрут кабелю за назвою конектора, не ╓ функц╕ональним тестом ╕ не зм╕ню╓ колектор. В╕н також не дозволя╓ використовувати serial/MAC/UUID/WWN як ключ╕ графа.

## 2. Модель даних

### 2.1 Report-local topology

Пропонована форма нового контракту:

```json
{
  "topology": {
    "nodes": [
      {
        "node_id": "node-usb-if-01",
        "kind": "usb-interface",
        "attributes": {
          "interface_number": 1,
          "interface_class": "03",
          "interface_subclass": "01",
          "interface_protocol": "01"
        },
        "evidence": [
          {
            "kind": "live-observation",
            "source": "sysfs",
            "observed_at": "2026-01-01T00:00:00Z",
            "confidence": "confirmed",
            "summary": "Interface attributes read from the canonical sysfs interface node",
            "reference": "/sys/devices/.../1-2:1.1"
          }
        ]
      }
    ],
    "relationships": [
      {
        "relationship_id": "rel-0001",
        "type": "interface-of",
        "from_node_id": "node-usb-if-01",
        "to_node_id": "node-usb-device-01",
        "assertion": "kernel-exposed",
        "evidence": [
          {
            "kind": "live-observation",
            "source": "sysfs",
            "observed_at": "2026-01-01T00:00:00Z",
            "confidence": "confirmed",
            "summary": "Resolved interface path has the USB device as its direct parent",
            "reference": "/sys/devices/.../1-2:1.1"
          }
        ]
      }
    ]
  }
}
```

Це ╕люстрац╕я форми, а не готовий JSON Schema або реальний hardware report. Ус╕ ╕дентиф╕катори вузл╕в та зв'язк╕в ╓ випадковими/посл╕довними лише в межах одного report. Вони не повинн╕ бути стаб╕льними м╕ж перезавантаженнями чи р╕зними зв╕тами.

### 2.2 Вузли

Рекомендован╕ види вузл╕в:

| `kind` | Призначення | М╕н╕мальн╕ атрибути, якщо доступн╕ |
| --- | --- | --- |
| `inventory-device` | Посилання на пристр╕й у наявному `devices[]` | `device_ref` на report-local `device_id` |
| `pci-slot-group` | Лог╕чне групування PCI-функц╕й одного domain:bus:device | Задокументована пох╕дна адреса; не physical-slot ID |
| `usb-interface` | Окрема функц╕я USB composite device | Номер ╕нтерфейсу, class/subclass/protocol, modalias |
| `driver` | Драйвер, на який вказу╓ власний `driver` symlink функц╕╖ | Назва драйвера; не прир╕внювати автоматично до назви module |
| `network-interface` | Netdev або лог╕чний мережевий ╕нтерфейс | Лише безпечн╕ властивост╕; не MAC та не IP |
| `drm-card` | DRM card, пов'язана з GPU пристро╓м | Report-local посилання на inventory device |
| `drm-connector` | Конектор, створений DRM card | Report-local назва/тип, status, modes за наявност╕ |
| `display-sink-observation` | Сан╕тизоване спостереження EDID/status/modes | Лише allowlisted capability facts; без сирого EDID та ╕дентиф╕кац╕йних рядк╕в |
| `storage-host` | Виявлений SCSI/NVMe/╕нший host/controller вузол | Лише доступн╕ безпечн╕ атрибути |
| `block-device` | Block device або namespace | Report-local посилання; без UUID/WWN/serial |
| `sound-card` / `sound-controller` | ALSA card та ╖╖ спостережуваний device/controller | Лише факти, в╕дкрит╕ конкретним драйвером |
| `hda-codec` / `alsa-endpoint` | Доступний codec/endpoint | Лише за наявност╕ в╕дпов╕дного driver-specific ABI |

Вузол, що представля╓ наявний `devices[]` запис, ма╓ посилатися на його `device_id`; не дублювати ╕дентичн╕сть ╕ не створювати другий незалежний опис того самого пристрою. Для лог╕чних об'╓кт╕в, як╕ не ╓ записами `devices[]`, використову╓ться окремий тип╕зований вузол.

Атрибути мають бути тип╕зован╕ за `kind`; не додавати дов╕льний словник, у який колектор може непом╕тно записати serial, MAC або ╕нш╕ ╕дентиф╕катори. Кожен атрибут повинен мати зрозум╕ле походження.

### 2.3 Тип╕зован╕ спрямован╕ зв'язки

Початковий allowlist:

| Тип | Напрямок | Достатня п╕дстава | Обмеження |
| --- | --- | --- | --- |
| `interface-of` | USB interface -> USB device | Канон╕чний sysfs path та п╕дтверджений безпосередн╕й parent; read-only `bInterfaceNumber`, `bInterfaceClass`, `bInterfaceSubClass`, `bInterfaceProtocol`, `modalias` | Device-level class/driver не опису╓ кожен ╕нтерфейс; binding одного interface не поширю╓ться на sibling interfaces |
| `bound-to` | PCI function або USB interface -> driver | Власний resolved `driver` symlink функц╕╖ | В╕дсутн╕сть symlink не доводить несум╕сн╕сть |
| `function-of` | PCI function -> `pci-slot-group` | Однаков╕ domain:bus:device компоненти адреси | Т╕льки derived logical grouping, не ф╕зичний слот/чип |
| `virtual-function-of` | PCI VF -> PF | Явн╕ `physfn` / `virtfnN` symlink | Лише SR-IOV |
| `exposed-by` | DRM connector -> DRM card/GPU device | Resolved DRM device links ╕ п╕дтверджена ancestry | `cardN` та connector name - report-time handles |
| `edid-observed-at` | Display-sink observation -> DRM connector | Read-only EDID/status/modes, прив'язан╕ до цього connector | Не доводить ф╕зичний кабельний маршрут або працездатн╕сть mode |
| `attached-to` | Network/block/sound child -> bus device/controller | Канон╕чний resolved sysfs device link/ancestry | Для virtual/dm/md/loop та непокритих драйвер╕в зв'язок залиша╓ться unknown |
| `stacked-on` | Network interface -> network interface | `iflink` з╕ставлений з `ifindex` у тому самому snapshot | Це лог╕чне stacking/linking, не PCI/USB parentage |

Не додавати загальне `connected-to` для мон╕тора лише на п╕дстав╕ connector name, EDID чи `status=connected`. Для ц╕╓╖ ╕нформац╕╖ ╕сну╓ точн╕ший `edid-observed-at`: в╕н пов╕домля╓, де ядро спостер╕гало sink data, але не робить висновку про ф╕зичну трасу кабелю.

Новий тип зв'язку потребу╓ таблиц╕ допустимих тип╕в вузл╕в для обох к╕нц╕в, напрямку, доказу та негативних приклад╕в. Не дозволяти в╕льний текст як тип ребра.

### 2.4 Форма зв'язку

Пропонован╕ обов'язков╕ поля:

- `relationship_id`: ун╕кальний лише всередин╕ зв╕ту;
- `type`: значення з allowlist;
- `from_node_id`, `to_node_id`: посилання на вузли цього самого report;
- `assertion`: `kernel-exposed`, `derived` або `inferred`;
- `evidence`: непорожн╕й список provenance-запис╕в.

Для provenance можна повторно використати семантику наявного `$defs/evidence` з #5: kind, source/tool, version/URL за наявност╕, observed_at, confidence, summary та optional reference. Для sysfs доказу reference ма╓ м╕стити лише нормал╕зований безпечний шлях або його шаблон, а не дов╕льний вив╕д повного каталогу.

Core collector ма╓ випускати лише `kernel-exposed` та обережн╕ `derived` зв'язки. `inferred` дозволя╓ться лише окремим явним шаром, ╕з поясненням правила та без задоволення installation/first-boot critical gate. Не перетворювати в╕дсутн╕й зв'язок на негативний факт.

## 3. Алгоритм збору з sysfs

1. Використовувати `/sys/bus` та `/sys/class` як точки discovery, а не як остаточну тополог╕ю.
2. Resolving symlink-╕в виконувати до реального `/sys/devices` path.
3. Пор╕внювати реальн╕ ancestry/parent directories; не покладатися на сталу глибину дерева або порядок обходу.
4. Читати лише documented read-only attributes ╕ власн╕ `driver` symlink-и потр╕бно╖ функц╕╖.
5. Розр╕зняти stable ABI та testing/obsolete ABI. Testing ABI ма╓ бути пом╕чений як provisional, а помилки доступу/в╕дсутн╕сть атрибута - як неповне покриття.
6. Для hotplug-sensitive джерел збер╕гати час snapshot та обробляти `ENOENT`, `EACCES`, `EIO` без фальшивого висновку.
7. Не виконувати bind/unbind, rescan, remove, driver_override, force-probe чи ╕нш╕ записи до sysfs.

Джерело визначення canonical sysfs paths: [Linux sysfs rules](https://docs.kernel.org/admin-guide/sysfs-rules.html). Меж╕ стаб╕льност╕ ABI: [ABI overview](https://docs.kernel.org/admin-guide/abi.html), [testing ABI](https://docs.kernel.org/admin-guide/abi-testing.html).

### 3.1 Опц╕йне доповнення locality через hwloc

[hwloc 2.16.0](https://www.open-mpi.org/software/hwloc/) може доповнювати hardware inventory структурною ╕нформац╕╓ю про CPU, NUMA, кеш╕ та locality I/O-пристро╖в. Для WSM це лише **опц╕йний provider локальност╕**, а не власник canonical topology relationships:

- Базов╕ вузли й зв'язки WSM спочатку формуються з canonical sysfs paths, resolved symlinks та ancestry. hwloc не зам╕ню╓ доказ USB interface -> parent, PCI/USB function -> driver або DRM connector -> card.
- I/O discovery у hwloc за замовчуванням вимкнений (кр╕м lstopo) через варт╕сть збору. Повн╕ше розп╕знавання PCI-пристро╖в може потребувати libpciaccess; actual I/O locality upstream опису╓ як Linux-specific. В╕дсутн╕сть об'╓кта в hwloc output тому не ╓ доказом в╕дсутност╕ пристрою або зв'язку.
- hwloc OS indexes можуть бути непосл╕довними й зм╕нюватися п╕сля оновлення BIOS або системи. Logical indexes ╓ зручним порядком лише всередин╕ одного topology snapshot. Жоден з цих ╕ндекс╕в не можна використовувати як stable ID, report-local ID м╕ж зв╕тами або зовн╕шн╕й ключ; допустиме лише тимчасове з╕ставлення в тому самому snapshot.
- hwloc нада╓ структурну модель, а не вим╕ряну performance model. NUMA distances, memory attributes (наприклад DRAM/HBM) ╕ CPU kinds, якщо доступн╕, збер╕гаються як окрем╕ факти з╕ сво╖м source/version/time; не виводити з дерева гарант╕╖ bandwidth, latency або працездатност╕ пристрою.
- Якщо optional provider в╕дсутн╕й, не може прочитати дан╕ або поверта╓ неповне дерево, canonical sysfs graph залиша╓ться доступним, а locality - unknown/not-collected. Locality enrichment не задовольня╓ installation-critical gate ╕ не зм╕ню╓ hardware verdict.

Отже, рекомендована посл╕довн╕сть: **sysfs topology -> semantic validation -> optional hwloc locality annotation**. Не додавати hwloc до обов'язково╖ залежност╕ першого live preflight лише заради locality metadata.

Джерела: [hwloc 2.16.0](https://www.open-mpi.org/software/hwloc/), [I/O device discovery](https://www.open-mpi.org/projects/hwloc/doc/v2.16.0/iodevices.html), [FAQ про ╕ндекси та structural model](https://www.open-mpi.org/projects/hwloc/doc/v2.16.0/faq.html).

## 4. Особлив╕ правила для диспле╖в

- `/sys/class/drm/cardN/device` та connector device links треба resolve-ити; зв'язок connector -> card створю╓ться лише п╕сля перев╕рки в╕дпов╕дно╖ device ancestry.
- `status`, `modes`, EDID, active mode ╕ функц╕ональний mode test - р╕зн╕ факти.
- EDID - спостереження sink, доступне через конкретний connector; це не доказ, що EDID належить ф╕зичному мон╕тору напряму, а не KVM/dock/forwarded source.
- Парсити EDID лише локально та за потреби; не експортувати сир╕ байти, serial/name/manufacturer/product strings або ╕дентиф╕кац╕йний hash за замовчуванням.
- Не писати в DRM `status` для примусового probing.

Джерела: [DRM KMS](https://docs.kernel.org/gpu/drm-kms.html), [DRM sysfs implementation](https://github.com/torvalds/linux/blob/master/drivers/gpu/drm/drm_sysfs.c), [EDID admin guide](https://docs.kernel.org/admin-guide/edid.html).

## 5. Вал╕дац╕я ╕ fail-safe семантика

Schema validation:

- вс╕ `node_id` та `relationship_id` ун╕кальн╕ в межах report;
- кожен `device_ref` посила╓ться на ╕снуючий `devices[].device_id`;
- кожен `from_node_id` ╕ `to_node_id` ╕сну╓ в тому самому `topology.nodes[]`;
- тип зв'язку п╕дтриму╓ться, а kind обох к╕нц╕в в╕дпов╕да╓ його direction table;
- кожне ребро ма╓ хоча б один evidence item ╕ коректний `assertion`;
- однакове ребро не може дублюватися;
- заборонен╕ stable identifiers та raw EDID payloads в╕дхиляються;
- нев╕дом╕ поля в╕дхиляються у межах кожного тип╕зованого вузла/ребра.

Semantic validation та fixtures:

1. USB composite device з двома interfaces ╕ р╕зними driver bindings; binding одного ╕нтерфейсу не поширю╓ться на sibling.
2. GPU з HDMI та DP connectors; connector ownership п╕дтверджу╓ться device ancestry, а EDID observations не створюють ф╕зично╖ cable edge.
3. Storage controller з двома block devices; ребра ╕снують лише за прямими/derived sysfs ancestry, partition не плута╓ться з controller.
4. Virtual/stacked network interface без bus parent; hardware parent залиша╓ться unknown, але `stacked-on` може ╕снувати.
5. Неповний sysfs collector з `EACCES` або hot-unplug; нев╕дом╕ зв'язки не домальовуються.

Обов'язков╕ negative tests: dangling references, duplicate edges, unsupported type, wrong direction, empty evidence, inferred edge на critical gate, serial/MAC/UUID/WWN leakage, raw EDID leakage, в╕дсутн╕й driver symlink, в╕дсутн╕й `device` link та в╕дсутн╕й/invalid EDID.

В╕дсутн╕сть edge означа╓ лише ~зв'язок не встановлено цим зв╕том~. Вона не означа╓ ~зв'язку нема╓~ або ~пристр╕й несум╕сний~.

## 6. Верс╕йн╕сть ╕ сум╕сн╕сть

Поточна v1.0.0 schema ма╓ root-level `additionalProperties: false`; report-format опису╓ strict validation. Тому нове поле `topology` буде в╕дхилене вал╕датором v1.0.0. Не додавати його непом╕тно до v1.0.0 ╕ не називати зм╕ну backward-compatible лише тому, що поле optional.

Рекомендац╕я: зберегти v1.0.0 незм╕нною ╕ випустити нову major schema revision для topology envelope. У новому контракт╕ старий `devices[]` залиша╓ться доступним, а `topology` ╓ окремим графом. Producer пише точну schema version. Consumer, який не п╕дтриму╓ major version, ма╓ явно в╕дмовити з поясненням. За потреби можна надати окремий **явний lossy adapter** до v1.0.0, який вилуча╓ topology, дода╓ warning про втрату зв'язк╕в ╕ н╕коли не домальову╓ ╖х з╕ старих пол╕в.

До затвердження власником #5 це залиша╓ться дизайном, а не новим контрактом. Не зм╕нювати schema, collector, installer handoff або UI до погодження перел╕ку node kinds, edge types та compatibility policy.

## 7. Джерела

- [Linux sysfs rules](https://docs.kernel.org/admin-guide/sysfs-rules.html)
- [Linux ABI overview](https://docs.kernel.org/admin-guide/abi.html)
- [Linux testing ABI](https://docs.kernel.org/admin-guide/abi-testing.html)
- [USB sysfs implementation](https://github.com/torvalds/linux/blob/master/drivers/usb/core/sysfs.c)
- [USB testing ABI](https://raw.githubusercontent.com/torvalds/linux/master/Documentation/ABI/testing/sysfs-bus-usb)
- [PCI sysfs](https://docs.kernel.org/PCI/sysfs-pci.html)
- [DRM KMS](https://docs.kernel.org/gpu/drm-kms.html)
- [DRM sysfs implementation](https://github.com/torvalds/linux/blob/master/drivers/gpu/drm/drm_sysfs.c)
- [Network class ABI](https://github.com/torvalds/linux/blob/master/Documentation/ABI/testing/sysfs-class-net)
- [Block device ABI](https://www.kernel.org/doc/Documentation/ABI/testing/sysfs-block-device)
- [ALSA driver API](https://docs.kernel.org/sound/kernel-api/alsa-driver-api.html)
- [HDA codec notes](https://docs.kernel.org/sound/hd-audio/notes.html)
