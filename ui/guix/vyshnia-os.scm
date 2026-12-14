;; SPDX-License-Identifier: LicenseRef-Volnist
;;
;; Мінімальна система Guix для перевірки ядра UI в QEMU (#948, M4b і M1).
;; Служба vyshnia запускає інтерактивний робочий стіл на фреймбуфері /dev/fb0
;; (ядро linux-libre, без X11): вікна, які рухаються мишею.
;; Прошивки nonfree не підключаються.

(add-to-load-path (dirname (current-filename)))

(use-modules (gnu)
             (gnu packages)
             (gnu services shepherd)
             (gnu services networking)
             (guix gexp)
             (vyshnia)
             (fpc-trunk)
             (vyshnia-fp))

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
  (packages (append (list fpc-trunk vyshnia-fp)
                    (map specification->package '("gcc-toolchain"))
                    (cons vyshnia-m0 %base-packages)))
  ;; Мережа (ADR 0019): адресу дає DHCP; вікно «Налаштування → Мережа» лише показує стан.
  (services (cons* vyshnia-service (service dhcp-client-service-type) %base-services)))
