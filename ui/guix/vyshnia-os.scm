;; SPDX-License-Identifier: LicenseRef-Volnist
;;
;; Мінімальна система Guix для перевірки ядра UI в QEMU (#948, M0).
;; При старті службa виводить сцену M0 на /dev/console. Для зручності в QEMU
;; із -nographic консоль іде в послідовний порт.

(add-to-load-path (dirname (current-filename)))

(use-modules (gnu)
             (gnu services shepherd)
             (guix gexp)
             (vyshnia))

(define vyshnia-demo-service
  (simple-service
   'vyshnia-demo shepherd-root-service-type
   (list
    (shepherd-service
     (provision '(vyshnia-demo))
     (requirement '(user-processes))
     (one-shot? #t)
     (start
      #~(lambda _
          (system (string-append #$vyshnia-m0 "/bin/vyshnia-m0 --ascii"
                                 " > /dev/console 2>&1"))
          #t))))))

(operating-system
  (host-name "vyshnia")
  (timezone "Europe/Kyiv")
  (locale "en_US.utf8")
  (keyboard-layout (keyboard-layout "us"))
  (kernel-arguments (list "console=tty0" "console=ttyS0,115200"))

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

  (packages (cons vyshnia-m0 %base-packages))
  (services (cons vyshnia-demo-service %base-services)))
