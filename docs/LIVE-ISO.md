# Перший завантажувальний WSM KDE ISO

<!-- SPDX-License-Identifier: LicenseRef-Volnist -->

Це окремий live-image трек за #169/#170. Він **не змінює** опублікований
`0.1.0-rc1`: той лишається source-only hardware preview.

## Що зібрано

- Профіль: [`systems/live-iso.scm`](../systems/live-iso.scm), база — `bare-bones` Guix.
- Тип образу: `uncompressed-iso9660` (звичайний `iso9660` додає zisofs level 9
  і на цій машині стискався понад 35 хвилин).
- Розмір: 8 302 909 440 байт (7,73 GiB), `file` → bootable ISO 9660.
- SHA-256: `c054c6f7af5119f96739cdab4fc540449ffb2136a10a92554ac01d887590cbb9`.
- Сервіси: KDE Plasma, SDDM із автологіном `wsm`/`plasma`, `elogind`,
  NetworkManager, WPA supplicant, serial console `ttyS0,115200`.
- Власні інструменти: `wsm-hwcheck`, `wsm-install` і launcher
  `wsm-install-live` (read-only preflight + diagnostic-only план) та
  `.desktop`-запис `WSM Installer (preflight)`.

## Відтворення

У середовищі з Guix (у цьому проєкті — ізольований профіль `guix-m1`):

```sh
guix system image -t uncompressed-iso9660 systems/live-iso.scm
sha256sum "$(readlink result)"
```

Публікація готових ISO в GitHub Releases (частини <2 GiB + checksums) описана в
[`ISO-RELEASE.md`](../ISO-RELEASE.md).

## Перевірка, яка вже виконана

- `guix system image -n -t uncompressed-iso9660 systems/live-iso.scm` → `exit=0`.
- Реальний boot у disposable QEMU: `q35,accel=tcg`, 2048 MiB, 2 vCPU,
  `-cdrom ISO`, `-nic none`, serial stdio. Отримано маркери
  `This is the GNU system.  Welcome.` і `wsm-kde login:`; root-вхід показав
  `root@wsm-kde ~#`.
- `screendump` через QEMU monitor: 1280×800 графічний framebuffer із
  Breeze-подібним фоном, а не текстова консоль.
- Після security-fix зібрано новий hardened ISO: SHA-256 `d1a000f8c465b496565b0f611ae6f65095086a8457c663f212ca5b17073fd7ef`; той самий QEMU-boot markers підтверджено, `Login incorrect` не з'являвся, графічний framebuffer 1280×800 збережено. Це ще не compatibility-збірка з NVIDIA.
- 26.11.2026 о 22:45/22:58 EET зібрано `-login`-версії обох профілів:
  `wsm-desktop-kde-hardened-20261126-login.iso` (SHA-256
  `deec276886656b99c3f3f58e51d9fd3fc89baf814e38e5f6e9ddc704976b17f7`) і
  `wsm-desktop-kde-compat-nvidia-20261126-login.iso` (SHA-256
  `41486ff5c86db95c63a45c7fb1cf753e604eb97fef1f777093c4325a4edebd60`).
  У них консольний вхід `wsm`/`wsm`, користувач у `wheel`, `sudo` працює з
  тим самим паролем; QEMU TCG підтвердив shell і `sudo -S id -u -> 0`.
  Вільний `-login`-ISO опубліковано частинами; compatibility-версію поки
  не завантажено до GitHub Release через незавершену ліцензійну перевірку
  NVIDIA binary payload, але вона є локальним кандидатом і копією на Ventoy.
- Копія на Ventoy: `D:\wsm-desktop-kde-20261125.iso`, поруч із початковим
  `omarchy-4.5.0-x86.iso` (його не змінено). SHA-256 копії, порахований на
  Windows-боці: `C054C6F7AF5119F96739CDAB4FC540449FFB2136A10A92554AC01D887590CBB9`
  — збігається з вихідним ISO.

## Compatibility-профіль для NVIDIA

Вільний ISO вище містить лише відкритий `nouveau` (`nouveau.ko`, Mesa `nouveau_dri.so`, `libvulkan_nouveau.so`). У ньому **немає** `nvidia.ko`, `/lib/firmware/nvidia/...` або `linux-firmware`; ядро — `linux-libre 7.3.5`. Для вашої `NVIDIA GeForce GTX 1050 Ti` (Pascal `GP107`, `0x1c82`) цього недостатньо для пропрієтарного драйвера.

Дані про залізо — з [`wsm-os/docs/OWNER-HARDWARE-PROFILE.md`](https://github.com/juv4uk/wsm-os/blob/main/docs/OWNER-HARDWARE-PROFILE.md): GTX 1050 Ti 4096 MiB, CUDA capability 6.1 (`sm_61`), PCI `01:00.0`, Windows/NVML драйвер `582.66`.

Тому додано окремий [`systems/live-compat.scm`](../systems/live-compat.scm) із зафіксованими каналами [`channels/compatibility.lock.scm`](../channels/compatibility.lock.scm):

- ядро `linux 7.3.5` (не libre);
- `nvidia-service-type` із гілкою **580.xx** — останньою, яка підтримує Pascal (590+ не розпізнає GTX 10xx);
- `nvidia-module-580`, `nvidia-firmware-580`, `nvidia-settings-580` і `linux-firmware`;
- KDE Plasma, SDDM, NetworkManager/WPA, WSM preflight-інструменти — ті самі, що й у вільному профілі.

Збірка (в ізольованому профілі, побудованому з lock-файлу):

```sh
guix time-machine -C channels/compatibility.lock.scm -- \
  system image -t uncompressed-iso9660 systems/live-compat.scm
```

## Чесні обмеження

- `wsm-install-live` не виконує REALIZE/APPLY і не пише на диск; наскрізна
  інсталяція лишається за #112 та контрактом
  [`INSTALLER-HANDOFF.md`](INSTALLER-HANDOFF.md).
- Free-only Guix snapshot не містить монолітного `linux-firmware`; blobs для
  частини GPU/Wi-Fi відсутні. Для NVIDIA є окремий Compatibility-профіль;
  вільний ISO лишається вільним.
- Guix може надрукувати на ранньому етапі точну сигнатуру
  `init[1]: segfault at 3fff00 ... in guile[...]`. Розробник Guix Maxim Cournoyer
  назвав саме цей відомий випадок некритичним і послався на upstream issue
  [#3333](https://codeberg.org/guix/guix/issues/3333)
  ([листування help-guix](https://www.mail-archive.com/help-guix@gnu.org/msg21846.html)).
  Тому QEMU gate записує його як `guix-init-guile-segfault-at-3fff00` лише
  для повного fingerprint: `RIP=00000000004d5593`, `error 4`,
  `guile[d5593,401000+202000]` і 16-hex-digit SP. Будь-яка відмінність,
  навіть один hex-розряд RIP, лишається фатальним segfault. Виняток допускається
  лише за одночасної появи `WSM_LIVE_READY` і
  `WSM_INSTALLER_OK`. Попередження не приховується: воно залишається в BIOS/
  UEFI evidence JSON і в `release-manifest.json`. Будь-який інший segfault,
  general-protection fault, kernel oops, panic або BUG блокує реліз.
- Старий SHA `c054c6f7...` належить попередній тестовій конфігурації зі
  статичним паролем `wsm`, `wheel` і порожнім root-входом через serial — його
  не можна розповсюджувати. Hardened ISO з SHA `d1a000f8...` зібрано з точного lock-файлу
  і перевірено в QEMU: маркери завантаження й `wsm-kde login:` присутні,
  `Login incorrect` не з’являвся, 1280×800 framebuffer збережено.
- QEMU-перевірка не друкує саму Plasma-сесію в serial; власник сеансу SDDM і
  відсутність привілеїв `sudo` для `wsm` остаються окремим gate для bare-metal.
- Channel authentication для обох профілів виконано: free — `channels.lock.scm`
  (Guix `4e5195b`), Compatibility — `channels/compatibility.lock.scm`
  (Guix `4e5195b` + Nonguix `6b8897c`).
