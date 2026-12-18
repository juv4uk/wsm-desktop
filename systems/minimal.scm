;; SPDX-License-Identifier: LicenseRef-VOLNOSTI
;;
;; М╕н╕мальний приклад Guix System для первинно╖ перев╕рки у disposable QEMU VM.
;; Це не завершена конф╕гурац╕я WSM Desktop ╕ не конф╕гурац╕я ╕нсталятора.
;;
;; У GNU/Linux звичайний \`guix system vm' використову╓ пряме завантаження ядра
;; ╕ не перев╕ря╓ оголошений bootloader. Для повного BIOS/GRUB-шляху застосовуйте
;; \`guix system vm --full-boot' у в╕докремлен╕й BIOS/SeaBIOS VM.
;; \`guix system image --image-type=qcow2' - окрема операц╕я генерац╕╖ образу.
;; Для UEFI потр╕бн╕ grub-efi-bootloader, ESP у /boot/efi та GPT.
;; Детал╕ й заф╕ксован╕ меж╕ перев╕рки див. у systems/README.md.

(use-modules (gnu))

(operating-system
  (host-name "wsm-desktop")
  (timezone "Europe/Kyiv")
  (locale "en_US.utf8")
  (keyboard-layout (keyboard-layout "us"))

  (bootloader
   (bootloader-configuration
    (bootloader grub-bootloader)
    (targets '("/dev/vda"))))

  (file-systems
   (cons*
    (file-system
      (mount-point "/")
      (device (file-system-label "wsm-root"))
      (type "ext4"))
    %base-file-systems)))
