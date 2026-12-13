;; SPDX-License-Identifier: LicenseRef-Volnist
;;
;; Мінімальна система Guix для перевірки ядра UI в QEMU (#948, M0 і M4b).
;; Служба vyshnia малює еталонну сцену у фреймбуфер /dev/fb0 (ядро linux-libre,
;; без X11). Допоміжна служба vyshnia-diag пише на послідовну консоль, що ядро
;; віддало як фреймбуфер: так видно причину, якщо картинки немає.
;; Прошивки nonfree не підключаються.

(add-to-load-path (dirname (current-filename)))

(use-modules (gnu)
             (gnu services shepherd)
             (guix gexp)
             (vyshnia))

(define vyshnia-diag-service
  (simple-service
   'vyshnia-diag shepherd-root-service-type
   (list
    (shepherd-service
     (provision '(vyshnia-diag))
     (requirement '(user-processes udev))
     (one-shot? #t)
     (start
      #~(lambda _
          (catch #t
            (lambda ()
              (call-with-output-file "/dev/console"
                (lambda (out)
                  (format out "vyshnia-diag: /proc/fb = ~s~%"
                          (call-with-input-file "/proc/fb"
                            (@ (ice-9 textual-ports) get-string-all)))
                  (format out "vyshnia-diag: /dev = ~s~%"
                          (filter (lambda (n)
                                    (or (string-prefix? "fb" n)
                                        (string-prefix? "dri" n)
                                        (string-prefix? "card" n)))
                                  (scandir "/dev"))))))
            (lambda args #f))
          #t))))))

(define vyshnia-service
  (simple-service
   'vyshnia shepherd-root-service-type
   (list
    (shepherd-service
     (provision '(vyshnia))
     (requirement '(user-processes udev vyshnia-diag))
     (respawn? #f)
     (start
      #~(make-forkexec-constructor
         (list #$(file-append vyshnia-m0 "/bin/vyshnia-m0")
               "--fb" "/dev/fb0")
         #:log-file "/var/log/vyshnia.log"))
     (stop #~(make-kill-destructor))))))

(operating-system
  (host-name "vyshnia")
  (timezone "Europe/Kyiv")
  (locale "en_US.utf8")
  (keyboard-layout (keyboard-layout "us"))
  (kernel-arguments (list "console=tty0" "console=ttyS0,115200"))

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

  (packages (cons vyshnia-m0 %base-packages))
  (services (cons* vyshnia-diag-service vyshnia-service %base-services)))
