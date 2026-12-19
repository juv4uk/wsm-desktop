# Hardware Preview RC1 - перев╕рка на реальному обладнанн╕

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **АРХ╤В / LEGACY - стан 2026-12-17.** Цей документ опису╓ попередню Guix System/Linux-libre, KDE та проф╕льну/рел╕зну модель. Вона не ╓ активним backend, package manager, runtime або required CI. Команди, проф╕л╕, lock-файли й acceptance-критер╕╖ нижче збережен╕ як ╕стор╕я та provenance; не використовувати ╖х як чинн╕ ╕нструкц╕╖ й не в╕дновлювати старий шлях.
>
> Активна арх╕тектура: FPC UEFI kernel + UI "Вишня" + Bazar + WASM/WASI. Чинний installer UI нараз╕ да╓ лише read-only preview; production install lifecycle та physical APPLY не п╕дтверджен╕. Див. [ARCHITECTURE.md](ARCHITECTURE.md), [FPC-ONLY-BUILD.md](FPC-ONLY-BUILD.md), [INSTALLER-UI.md](INSTALLER-UI.md) ╕ [ROADMAP.md](ROADMAP.md).

Ця ╕нструкц╕я опису╓ **read-only** перев╕рку RC1 на вашому Linux-ПК. Вона не встановлю╓ WSM Desktop, не зм╕ню╓ розд╕ли, bootloader, UEFI або firmware ╕ не вимага╓ root. Деяка runtime-д╕агностика може бути недоступна без прав - тод╕ в╕дпов╕дн╕ поля лишаються `unknown` ╕ з'явля╓ться warning. ╢дин╕ записи - файли у вказаному вами output-каталоз╕.

**Межа ф╕зичних доказ╕в:** у WSL, контейнер╕ або в╕ртуальн╕й машин╕ зв╕т опису╓ лише пристро╖ та ╕нтерфейси, видим╕ цьому гостьовому Linux-середовищу. В╕н не ╓ повною ╕нвентаризац╕╓ю ф╕зичного хоста й не п╕дтверджу╓ сум╕сн╕сть його PCI, firmware або storage path. Для bare-metal hardware evidence запускайте RC1 з native Linux або Linux live USB на самому ПК.

## 0. Що ви отриму╓те

Рел╕з м╕стить:

- `wsm-desktop-<верс╕я>-source.tar.gz` - вих╕дне дерево з ф╕ксованого ком╕ту; точна
  назва завжди береться з╕ стор╕нки рел╕зу або з `RELEASE-INFO.json`, а не з
  цього документа;
- `SHA256SUMS` - checksum tarball;
- `release-manifest.json` - точний `source_commit`, верс╕я й розм╕ри артефакт╕в.

Рел╕з **не м╕стить** ISO/USB-образу. Якщо ви хочете перев╕рити саме завантаження з USB - це окремий наступний крок; status див. у [RELEASE-NOTES.md](../RELEASE-NOTES.md).

## 1. Вимоги

- Linux (будь-який дистрибутив ╕з `/sys` ╕ `/proc`);
- Python 3.10 або нов╕ший;
- `jsonschema[format]==4.26.0` - з `requirements-install.txt` або з системного пакета;
- опц╕йно `/lib/modules/<kernel>/` та `journalctl` або `dmesg` для багатшо╖ д╕агностики.

П╕дготовка залежност╕ може потребувати мереж╕. П╕сля встановлення сам колектор працю╓ offline. Щоб не зм╕нювати системний Python ╕ уникнути обмежень PEP 668, рекомендовано в╕ртуальне оточення:

```sh
python3 -m venv ~/.venvs/wsm-preview
~/.venvs/wsm-preview/bin/pip install -r requirements-install.txt
~/.venvs/wsm-preview/bin/python scripts/wsm_hardware_check.py --out ...
```

## 2. Перев╕рка ц╕л╕сност╕ та запуск

```sh
sha256sum -c SHA256SUMS
# Назва арх╕ву залежить в╕д верс╕╖ рел╕зу; в╕зьм╕ть ╖╖ з╕ стор╕нки рел╕зу.
tar -xzf wsm-desktop-<верс╕я>-source.tar.gz
cd wsm-desktop-<верс╕я>
python3 scripts/wsm_hardware_check.py \
  --out "$HOME/wsm-check-$(date -u +%Y%m%dT%H%M%SZ)"
```

Скрипт сам створить каталог ╕з режимом `0700` ╕ в╕дмовиться продовжувати, якщо не може встановити та перев╕рити цей приватний режим. В╕н в╕дмовиться писати, якщо каталог уже ╕сну╓ й не порожн╕й. Скрипт в╕дхиля╓ симл╕нк як к╕нцевий шлях або будь-який ╕снуючий батьк╕вський компонент, а також н╕коли не прийма╓ шлях п╕д `/dev`, `/proc` або `/sys`.

Ус╕ вих╕дн╕ файли:

```text
report.json               сирий hardware evidence report (schema 1.0.0)
plan-guix.json            ╓диний diagnostic-only draft plan для guix-system
manifest.json             верс╕я, commit, exit codes, argv-команди, перев╕рки безпеки
install-guix.stdout.log   стандартний вив╕д preflight (зазвичай порожн╕й)
install-guix.stderr.log   людський summary + warnings/blockers
hwcheck.*.log             з'являються лише якщо зв╕т збира╓ться, а не пода╓ться через --report
SHA256SUMS                checksum ус╕х попередн╕х файл╕в
```

## 3. Що вважати усп╕хом

У `manifest.json` перев╕рте:

```sh
python3 - <<'PY'
import json
from pathlib import Path
m = json.loads(Path("manifest.json").read_text())
print("release:", m["release"]["version"], m["release"]["source_commit"])
print("overall:", m["overall"])
for backend, value in m["plans"].items():
    print(backend, value["status"], "safe:", value.get("safe_execution_flags"))
PY
```

Оч╕куван╕ значення:

- `overall: "pass"` - ╓диний Guix-план видано й перев╕рено;
- `overall: "preflight-blocked"` - зв╕т з╕брано, але Guix preflight зупинився з exit=3, порожн╕м stdout ╕ маркером `no plan emitted because required critical evidence is unresolved` у stderr. Це **безпечний результат**, а не помилка скрипта;
- `status: "verified-diagnostic"` для кожного виданого плану;
- `safe_execution_flags: true`, `plan_sha256_matches: true`, `source_report_sha256_matches: true`, `backend_id_matches_request: true`, `confirmable_false: true`.

Перев╕рте checksum всередин╕ каталогу:

```sh
sha256sum -c SHA256SUMS
```

Якщо `overall: "failed"` - не ╕гноруйте це. Приклад╕ть `manifest.json` ╕ в╕дпов╕дн╕ `*.stdout.log` / `*.stderr.log` до issue, але спершу перев╕рте privacy (розд╕л 5). У `manifest.json` команди збер╕гаються як argv-масиви, а шляхи до output зам╕нено на `<out>`.

## 4. Що план не означа╓

- `plan-guix.json` - д╕агностична чернетка, а не ╕нсталяц╕йний план ╕ не дозв╕л на запис.
- `plan_readiness.confirmable` завжди `false`.
- `execution.mutations_authorized`, `backend_invoked`, `disk_access_performed` завжди `false`.
- `blockers: []` означа╓ лише "не знайдено critical evidence, яке б зупинило dry-run у ц╕й верс╕╖", а не "обладнання повн╕стю сум╕сне".
- `wsm-hwcheck` 0.2.0 (схема зв╕ту 1.0.0) не запуска╓ функц╕ональних тест╕в; `driver.status=bound` ╕ наявн╕сть firmware-файлу не доводять працездатн╕сть.

Детальн╕ правила ╕нтерпретац╕╖ - в [INSTALLER-PREFLIGHT.md](INSTALLER-PREFLIGHT.md) ╕ канон╕чному [INSTALLER-HANDOFF.md](INSTALLER-HANDOFF.md).

## 5. Приватн╕сть перед надсиланням

Схема 1.0.0 забороня╓ serial numbers, MAC, UUID, WWN, hostname, username ╕ IP. `manifest.json` не м╕стить абсолютних шлях╕в до вашого output-каталогу, але `report.json` може розкрити модель ╕ середовище. Перегляньте вм╕ст перед публ╕кац╕╓ю:

```sh
python3 - <<'PY'
import json
from pathlib import Path
r = json.loads(Path("report.json").read_text())
print("privacy:", r["privacy"])
for d in r["devices"]:
    print(d["device_id"], d["category"], d.get("identity", {}))
PY
```

Надсилайте публ╕чно лише:

- верс╕ю з `manifest.json`; якщо `source_commit` ма╓ значення `null` (звичайний розпакований tarball поза його власним Git work tree, зокрема всередин╕ ╕ншого git-репо), бер╕ть commit ╕з `release-manifest.json`;
- `overall` ╕ статус Guix-плану;
- стислий human-readable summary з╕ stderr;
- модель/категор╕ю пристрою й опис проблеми.

Не надсилайте `report.json` ц╕лком без явно╖ згоди: нав╕ть п╕сля redaction в╕н може розкрити модель обладнання або середовище. Для публ╕чного issue п╕дготуйте окрему сан╕тизовану коп╕ю; чутлив╕ детал╕ над╕шл╕ть приватно. Пол╕тику див. у [REPORT-FORMAT.md](hardware/REPORT-FORMAT.md).

## 6. Додаткова перев╕рка зб╕рки (опц╕йно)

На машин╕ з Guix ╕ QEMU можна провести окрему перев╕рку заф╕ксованого lock:

```sh
make describe-lock
make check-locked-system
guix time-machine -C channels.lock.scm -- system vm --no-graphic systems/minimal.scm
```

Перш╕ дв╕ команди п╕дтверджують опис каналу та зб╕рку через `channels.lock.scm`; третя запуска╓ VM через той самий lock. Станом на RC1 authenticated pull ╕ `time-machine ... describe` завершилися усп╕шно, але locked `system build` та locked VM ще не мають опубл╕кованих результат╕в. `make vm-system-serial` запуска╓ поточний Guix проф╕ль без `channels.lock.scm` ╕ тому не може використовуватися як locked proof. `guix system vm --full-boot` ран╕ше показував `Welcome to GRUB!`, але до ядра не д╕йшов за 600 секунд; bootloader-шлях не вважа╓ться п╕дтвердженим. Не запускайте `guix system init` на реальному диску. Попередн╕й VM-експеримент, який не використовував lock, описаний у [systems/README.md](../systems/README.md).

## 7. Куди писати результати

- [#10 - hardware-first installer](https://github.com/juv4uk/wsm-desktop/issues/10) - враження в╕д preflight ╕ пропозиц╕╖ UI;
- [#8 - hardware compatibility matrix](https://github.com/juv4uk/wsm-desktop/issues/8) - фактичн╕ модел╕ пристро╖в ╕ статуси;
- [#1 - Guix VM proof](https://github.com/juv4uk/wsm-desktop/issues/1) - лише питання щодо VM-доказу.

Не в╕дкривайте новий ADR ╕ не зм╕нюйте канон╕чний handoff-контракт у межах цього RC.

## Один вердикт: `release-gate`

```sh
python3 scripts/release_gate.py --iso build/wsm-desktop.iso --boot
```

Запуска╓ вс╕ перев╕рки й пише `wsm-release-gate/1`:

| Критер╕й | Що перев╕ря╓ |
| --- | --- |
| `docs` | посилання, наявн╕сть заголовк╕в, заборонен╕ шаблони |
| `channels` | lock-файл за пол╕тиками `free` ╕ `compatibility` |
| `tests` | ус╕ набори тест╕в |
| `profile-evidence` | вал╕дн╕сть bundle-╕в зал╕за |
| `image` | хеш, ман╕фест, ISO9660, завантаження в BIOS ╕ UEFI |

`overall` бува╓ `pass`, `fail` або **`incomplete`**. Одне `not-run` робить
вердикт неповним: перев╕рка, яку не вдалося виконати, не доводить н╕чого.

Код виходу 1 бува╓ лише при справжньому провал╕. `incomplete` - це не прив╕д
зупиняти роботу, це прив╕д знати, чого саме браку╓.

Приклад сьогодн╕шнього стану:

```
overall: incomplete
  docs               pass
  channels           pass
  tests              pass
  profile-evidence   not-run   no hardware profile bundles exist yet
  image              not-run   no --iso supplied; nothing to verify
```

Тобто: документац╕я й канали в порядку, тести зелен╕, але **образу нема╓**, ╕
доказ╕в зал╕за теж. Це чесна картина, а не "майже готово".


## ╢диний release gate та виб╕р продукту

Один вердикт для конкретного продукту:

```sh
make release-gate PRODUCT=free
make release-gate PRODUCT=compatibility
make release-gate PRODUCT=all
```

- `free` перев╕ря╓ лише `channels.lock.scm` ╕ не робить заяви про Compatibility.
- `compatibility` вимага╓ окремий `channels/compatibility.lock.scm`; його в╕дсутн╕сть да╓ `incomplete / NOT_CONFIGURED`, а не PASS.
- `all` вимага╓ обидва lock-файли й обидва результати.
- Вкладена перев╕рка ISO зв╕ря╓ точну назву артефакту, SHA-256, повний наб╕р критер╕╖в ╕ узгоджен╕сть aggregate verdict.

Коди завершення однаков╕ для release gate та вкладено╖ перев╕рки ISO:

| Код | Вердикт | Значення |
| --- | --- | --- |
| `0` | `pass` | ус╕ необх╕дн╕ критер╕╖ пройшли |
| `1` | `fail` | реальна перев╕рка виявила помилку |
| `2` | `incomplete` | критер╕й не запускався або доказ не налаштований |

Не перетворюйте `2` на загальний усп╕х у shell/CI. Workflow може прийняти його
лише там, де в╕дсутн╕й ISO/profile bundle ╓ оч╕куваною умовою, ╕ ма╓ явно
перев╕рити, що це саме `incomplete`, а не `fail`.
