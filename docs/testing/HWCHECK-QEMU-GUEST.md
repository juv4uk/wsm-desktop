# Запуск WSM hardware checker та installer preflight у гостьов╕й Linux-систем╕ QEMU

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

- Статус: **ручна QEMU runtime-перев╕рка; не входить у hosted CI**
- Пов'язано: #3 (hardware preflight), #13 (власний installer CLI), #14 (QEMU integration), #16 (hardware evidence), #64 (bounded serial/stderr capture), #66
- Runner: `scripts/ci_qemu_hwcheck_guest.py`
- Host dependencies: `qemu-system-x86_64`, `busybox-static`, `cpio`, `kmod` (`modprobe`), `ldd`, `gzip`, `sudo`, `mknod`, `timeout`, `zstd`, `xz`.
- П╕дготовка та запуск:

  ```sh
  python3.11 -m pip install -r requirements-dev.txt
  make qemu-acceptance-manual
  ```

  За потреби шлях до ╕нтерпретатора можна перевизначити через `QEMU_PYTHON`; ц╕ль вимага╓ ABI `cpython-311`.

## Ланцюг перев╕рки

Linux host готу╓ тимчасовий initramfs ╕з runner kernel, BusyBox та pinned CPython runtime. Усередин╕ QEMU-гостя запуска╓ться справжн╕й `wsm_hwcheck`: в╕н чита╓ власн╕ read-only `/sys` ╕ `/proc` та запису╓ Hardware Evidence Report у ╓диний шлях `WSM_HWCHECK_REPORT`.

П╕сля collector-а той самий г╕сть викону╓ власний `wsm-install --preflight --report <той самий файл> --backend guix --dry-run --quiet`. Жодного synthetic report або host `/sys` зам╕сть guest evidence не п╕дставля╓ться. CLI smoke перев╕ря╓, що план залиша╓ться:

- `plan_status=diagnostic-only`;
- `plan_readiness.confirmable=false`;
- `execution.dry_run=true`;
- `mutations_authorized=false`;
- `backend_invoked=false`;
- `disk_access_performed=false`.

Зв╕т прив'язу╓ться до точних raw bytes через SHA-256; canonical plan ма╓ окремий `plan_sha256`. Host прийма╓ р╕вно один bounded serial marker ╕з ф╕ксованим набором пол╕в.

## Runtime Python та ABI

Guest використову╓ незм╕нний upstream `python-build-standalone` tag `20261123`:

- CPython 3.11.18, target `x86_64-unknown-linux-gnu`;
- archive `install_only_stripped`;
- SHA-256: `75b92c55bc6a5f58fe4d08fc5261c983b2b17930192d62946fe7c9cf6fd66316`.

Для коп╕ювання native validator wheels host також ма╓ працювати п╕д CPython 3.11 з ABI `cpython-311`. Запускайте повну перев╕рку явно як `PYTHON=python3.11 make qemu-acceptance-manual`. Runner fail-closed в╕дмовля╓ться коп╕ювати wheels з ╕ншою ABI - зокрема CPython 3.12 extension не можна ╕мпортувати в Python 3.11 guest. `jsonschema[format]` обмежено верс╕╓ю 4.26.0; повний allowlist distributions форму╓ться на host ╕ коп╕ю╓ться до тимчасового initramfs. Усередин╕ гостя нема╓ pip, package manager або мереж╕.

GNU/Linux runtime не назива╓ться static. Скрипт перев╕ря╓ ELF-залежност╕ через `ldd`, в╕дмовля╓ться в╕д unresolved libraries та коп╕ю╓ лише знайден╕ зовн╕шн╕ shared libraries.

## ╤золяц╕я й обмеження

- QEMU TCG, 2 GiB guest RAM, 1 vCPU та bounded wall-clock timeout.
- Г╕сть завантажу╓ться з kernel та initramfs; в╕ртуального диска нема╓.
- `-nic none`; нема╓ host block device, USB/GPU passthrough, shared folders або EFI variable store.
- Python archive обмежено 40 MiB; tar - 50 000 запис╕в ╕ 256 MiB розпакованих файл╕в; initramfs - 256 MiB; report - 512 KiB; installer plan - 64 KiB.
- Serial ╕ stderr мають ф╕ксован╕ л╕м╕ти; переповнення capture або в╕дсутн╕й/дубльований marker - hard failure.
- CLI блоку╓ `subprocess.run/Popen` та мережев╕ socket APIs; Guix backend не виклика╓ться.

Усп╕х доводить лише, що QEMU guest collector створив зв╕т ╕ власний `wsm-install` сформував на ньому read-only, non-confirmable diagnostic plan. Це **не** WSM ISO boot, authenticated Guix channel build, Guix deployment, запис на диск, ╕нсталяц╕я або ф╕зична перев╕рка H170/GTX 1050 Ti. Для цього потр╕бен окремий WSM-owned ISO та disposable-disk end-to-end сценар╕й; цей harness його не зам╕ню╓.
