;; SPDX-License-Identifier: LicenseRef-VOLNOSTI
;;
;; Мінімальна система Guix «Вишні» (#948) як модуль каналу WSM: ядро
;; linux-libre, наша оболонка як служба Shepherd на фреймбуфері /dev/fb0, IDE fp,
;; компілятор для збирання оболонки на самій системі, DHCP.
;; Прошивки nonfree не підключаються.
;;
;; Образ для QEMU:
;;   guix system image -L <корінь каналу> --image-type=qcow2 ui/guix/vyshnia-os.scm
;; (або ui/guix/build-image.sh, який додає -L сам).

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

;; Звіт обладнання для інсталятора (ADR 0017): одноразово читає sysfs і кладе звіт у /run/wsm.
;; /run це tmpfs, що очищається при кожному завантаженні, тож звіт звідти з цього сеансу.
;; Лише читання, без прав і без мережі; інсталятор сам нічого не запускає, лише читає файл.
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
                          ;; запис через тимчасовий файл: інсталятор не побачить половини звіту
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
               ;; журнал подій сеансу (миша й клавіатура), його можна відтворити
               ;; командою vyshnia-m0 --replay до того самого кадру
               "--journal" "/var/log/vyshnia-journal.txt"
               ;; IDE fp у вікні оболонки: екран, клавіші й меню йдуть протоколом (ADR 0012)
               "--app" #$(file-append vyshnia-fp "/bin/fp-vyshnia"))
         #:log-file "/var/log/vyshnia.log"))
     (stop #~(make-kill-destructor))))))


(define vyshnia-mcp-service
  (simple-service
   'vyshnia-mcp shepherd-root-service-type
   (list
    (shepherd-service
     (provision '(vyshnia-mcp))
     (requirement '(user-processes))
     (respawn? #t)
     (start
      #~(make-forkexec-constructor
         (list #$(file-append vyshnia-mcp "/bin/vy-mcp-server")
               "--socket" "/run/wsm/mcp.sock")
         #:log-file "/var/log/vyshnia-mcp.log"))
     (stop #~(make-kill-destructor))))))

(define-public vyshnia-os
 (operating-system
  (host-name "vyshnia")
  (timezone "Europe/Kyiv")
  (locale "en_US.utf8")
  (keyboard-layout (keyboard-layout "us"))
  (kernel-arguments (list "console=tty0" "console=ttyS0,115200"
                          ;; без блимаючого курсора консолі: він малює поверх кадру
                          "vt.global_cursor_default=0"))

  ;; Драйвер відеокарти QEMU (стандартна VGA, bochs) дає DRM і /dev/fb0.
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

  ;; Guix уже в базових службах; додаємо компілятор FPC 3.3.1 (гілка розробки, пакет
  ;; fpc-trunk разом з IDE fp) і набір для його лінкування (binutils, ld-wrapper з
  ;; правильним динамічним завантажувачем, glibc, gcc), щоб збирати саму оболонку на цій
  ;; системі: fpc -Mobjfpc ... vyshnia_m0.lpr
  (packages (append (list fpc-trunk vyshnia-fp vyshnia-mcp)
                    (map specification->package '("gcc-toolchain"))
                    (cons vyshnia-m0 %base-packages)))
  ;; Мережа (ADR 0019): адресу дає DHCP; вікно «Налаштування → Мережа» лише показує стан.
  (services (cons* hwreport-service vyshnia-service vyshnia-mcp-service (service dhcpcd-service-type) %base-services))))
