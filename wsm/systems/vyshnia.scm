;; SPDX-License-Identifier: LicenseRef-VOLNOSTI
;;
;; М╕н╕мальна система Guix ~Вишн╕~ (#948) як модуль каналу WSM: ядро
;; linux-libre, наша оболонка як служба Shepherd на фреймбуфер╕ /dev/fb0, IDE fp,
;; комп╕лятор для збирання оболонки на сам╕й систем╕, DHCP.
;; Прошивки nonfree не п╕дключаються.
;;
;; Образ для QEMU:
;;   guix system image -L <кор╕нь каналу> --image-type=qcow2 ui/guix/vyshnia-os.scm
;; (або ui/guix/build-image.sh, який дода╓ -L сам).

(define-module (wsm systems vyshnia)
  #:use-module (gnu)
  #:use-module (gnu packages)
  #:use-module (gnu packages bash)
  #:use-module (gnu services shepherd)
  #:use-module (gnu services networking)
  #:use-module (guix gexp)
  #:use-module (wsm packages fpc-tools)
  #:use-module (wsm packages fpc-trunk)
  #:use-module (wsm packages vyshnia)
  #:export (vyshnia-os))

;; Зв╕т обладнання для ╕нсталятора (ADR 0017): одноразово чита╓ sysfs ╕ кладе зв╕т у /run/wsm.
;; /run це tmpfs, що очища╓ться при кожному завантаженн╕, тож зв╕т зв╕дти з цього сеансу.
;; Лише читання, без прав ╕ без мереж╕; ╕нсталятор сам н╕чого не запуска╓, лише чита╓ файл.
(define hwreport-service
  (simple-service
   'hwreport shepherd-root-service-type
   (list
    (shepherd-service
     (provision '(hwreport))
     (requirement '(user-processes udev))
     (one-shot? #t)
     (start
      #~(lambda _
          (zero? (system* #$(file-append bash-minimal "/bin/sh") "-c"
                          ;; запис через тимчасовий файл: ╕нсталятор не побачить половини зв╕ту
                          "mkdir -p /run/wsm && \"$1\" > /run/wsm/hwcheck.json.new && mv /run/wsm/hwcheck.json.new /run/wsm/hwcheck.json"
                          "sh" #$(file-append wsm-hwcheck-fpc "/bin/wsm-hwcheck")))))))))

(define vyshnia-service
  (simple-service
   'vyshnia shepherd-root-service-type
   (list
    (shepherd-service
     (provision '(vyshnia))
     (requirement '(user-processes udev))
     (respawn? #f)
     (start
      #~(make-forkexec-constructor
         (list #$(file-append vyshnia-m0 "/bin/vyshnia-m0")
               "--desktop" "/dev/fb0"
               ;; журнал под╕й сеансу (миша й клав╕атура), його можна в╕дтворити
               ;; командою vyshnia-m0 --replay до того самого кадру
               "--journal" "/var/log/vyshnia-journal.txt"
               ;; IDE fp у в╕кн╕ оболонки: екран, клав╕ш╕ й меню йдуть протоколом (ADR 0012)
               "--app" #$(file-append vyshnia-fp "/bin/fp-vyshnia"))
         #:log-file "/var/log/vyshnia.log"))
     (stop #~(make-kill-destructor))))))

(define-public vyshnia-os
 (operating-system
  (host-name "vyshnia")
  (timezone "Europe/Kyiv")
  (locale "en_US.utf8")
  (keyboard-layout (keyboard-layout "us"))
  (kernel-arguments (list "console=tty0" "console=ttyS0,115200"
                          ;; без блимаючого курсора консол╕: в╕н малю╓ поверх кадру
                          "vt.global_cursor_default=0"))

  ;; Драйвер в╕деокарти QEMU (стандартна VGA, bochs) да╓ DRM ╕ /dev/fb0.
  (initrd-modules (append '("bochs") %base-initrd-modules))

  (bootloader
   (bootloader-configuration
    (bootloader grub-bootloader)
    (targets '("/dev/vda"))
    (terminal-outputs '(console serial))))

  (file-systems
   (cons*
    (file-system
      (mount-point "/")
      (device (file-system-label "Guix_image"))
      (type "ext4"))
    %base-file-systems))

  ;; Guix уже в базових службах; дода╓мо комп╕лятор FPC 3.3.1 (г╕лка розробки, пакет
  ;; fpc-trunk разом з IDE fp) ╕ наб╕р для його л╕нкування (binutils, ld-wrapper з
  ;; правильним динам╕чним завантажувачем, glibc, gcc), щоб збирати саму оболонку на ц╕й
  ;; систем╕: fpc -Mobjfpc ... vyshnia_m0.lpr
  (packages (append (list fpc-trunk vyshnia-fp)
                    (map specification->package '("gcc-toolchain"))
                    (cons vyshnia-m0 %base-packages)))
  ;; Мережа (ADR 0019): адресу да╓ DHCP; в╕кно ~Налаштування -> Мережа~ лише показу╓ стан.
  (services (cons* hwreport-service vyshnia-service (service dhcpcd-service-type) %base-services))))
