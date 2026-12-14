;; SPDX-License-Identifier: LicenseRef-Volnist
;;
;; WSM Desktop — live-профіль для завантажувального ISO.
;;
;; СТАТУС: не зібрано й не перевірено (у середовищі написання немає Guix і
;; QEMU). Збирати на машині з Guix:
;;
;;     guix system image --image-type=iso9660 systems/live.scm
;;
;; Що це дає: завантажувальний ISO з KDE Plasma і нашими інструментами
;; (wsm-hwcheck, wsm-install, wsm-guix-deploy) усередині.
;;
;; Чого це НЕ дає: автоматичного встановлення. Установлення на диск — окремий
;; крок, який користувач виконує свідомо: wsm-guix-deploy готує конфігурацію,
;; далі guix system init. Автоматизувати цей крок означає реалізувати APPLY з
;; docs/INSTALLER-HANDOFF.md, і цього поки немає.
;;
;; ПЕРЕД ЗБИРКОЮ: задайте пароль для користувача wsm. У профілі його немає
;; навмисно — порожній пароль у живому образі це відкриті двері, а
;; захардкоджений пароль гірший за відсутній. Додайте (password ...) у
;; user-account або входьте через root у консолі.

;; Generic x86_64 Live desktop: inherit the stock Guix linux-libre kernel from
;; %base and upstream graphics stack. This image is not tailored to H170 or
;; another named machine. Hardware-specific firmware/driver manifests are
;; evidence records, not live-image build inputs. Do not reuse
;; systems/wsm-gp107.modconfig here: it belongs only to a separate experimental
;; NVIDIA Compatibility build and intentionally disables i915/Nouveau.
(use-modules (gnu)
             (gnu system locale)
             (gnu services)
             (gnu services shepherd)
             (gnu services desktop)
             (gnu services networking)
             (gnu services sddm)
             (gnu packages fonts)
             (gnu packages kde-plasma)
             (gnu packages disk)
             (wsm packages wsm))

;; Завантажуємо сусідній файл за абсолютним шляхом, а не через include з
;; відносним: тоді результат не залежить від того, з якого каталогу запущено
;; guix. current-filename дає шлях до цього файлу під час читання.
(define base-os
  (load (string-append (dirname (current-filename)) "/desktop.scm")))

;; Acceptance for the live image is a serial marker, not "it built". Without a
;; marker the only thing a boot smoke test can say is "QEMU exited".
;;
;; The service writes once, after user processes are up, and never fails the
;; boot: if the console is missing, the marker is simply absent, and the
;; verifier reports a missing marker instead of a broken system.
(define wsm-live-ready-marker
  (simple-service 'wsm-live-ready shepherd-root-service-type
    (list (shepherd-service
           (documentation "Announce on the serial console that the live system is up.")
           (provision '(wsm-live-ready))
           (requirement '(user-processes))
           (respawn? #f)
           (start #~(lambda ()
                      (catch #t
                        (lambda ()
                          (call-with-output-file "/dev/console"
                            (lambda (port)
                              (display "WSM_LIVE_READY" port)
                              (newline port)
                              (force-output port))))
                        (lambda _ #f))
                      #t))
           (stop #~(const #t))))))

(operating-system
  (inherit base-os)

  ;; Інсталятор має мати свої інструменти в live-профілі.
  ;; gptfdisk, parted і dosfstools не входять у %base-packages:
  ;; вони надають sgdisk, partprobe та mkfs.fat відповідно.
  ;; Явні власники решти інструментів у pinned Guix:
  ;; eudev/udevadm — %base-packages-linux.
  ;; util-linux/mount — %base-packages-linux (util-linux+udev).
  ;; e2fsprogs/mkfs.ext4 — %base-packages-utils.
  ;; coreutils/mkdir — %base-packages-utils.
  ;; TrustedToolClosureTests звіряє ці пояснення з канонічною tool_map.
  (packages
   (cons* wsm-tools
          font-dejavu
          font-liberation
          font-google-noto
          gptfdisk
          parted
          dosfstools
          (operating-system-packages base-os)))

  ;; У live-сесії немає сенсу тримати повний набір локалей у пам'яті.
  (locale-definitions
   (list (locale-definition (name "uk_UA.utf8") (source "uk_UA"))
         (locale-definition (name "en_US.utf8") (source "en_US"))))

  ;; Ядро без тихих параметрів: якщо live-образ не стартує, причину має бути
  ;; видно на консолі, а не вгадано. console=ttyS0 потрібен і для маркера.
  (kernel-arguments '("console=ttyS0,115200"))

  ;; Keep only the inherited user services here. operating-system-services
  ;; also instantiates Guix essential services; the new OS adds those itself.
  ;; Reusing the expanded list would duplicate shepherd-root-service-type.
  (services
   (append (list wsm-live-ready-marker)
           (operating-system-user-services base-os))))
