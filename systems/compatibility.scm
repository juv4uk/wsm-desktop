;; SPDX-License-Identifier: LicenseRef-VOLNOSTI
;;
;; WSM Desktop - проф╕ль Compatibility: пропр╕╓тарний драйвер NVIDIA.
;;
;; СТАТУС: не з╕брано й не перев╕рено (у середовищ╕ написання нема╓ Guix).
;;
;; Це НЕ частина в╕льного проф╕лю. Проф╕ль п╕дключа╓ Nonguix - незалежний
;; канал сп╕льноти, який не ╓ частиною оф╕ц╕йного GNU Guix (див. docs/ETHICS.md).
;; Кожен компонент тут nonfree, ╕ користувач обира╓ його св╕домо.
;;
;; Чому окремий файл, а не прапорець у desktop.scm: у Free-проф╕лю не ма╓ бути
;; жодного шляху, який тягне Nonguix. Окремий файл робить це видно з першого
;; рядка, ╕ tests/test_system_profiles.py перев╕ря╓, що desktop.scm ╕ live.scm
;; на Nonguix не посилаються.
;;
;; Чому SDDM, а не GDM: у Nonguix прямо сказано, що GDM ╕з пропр╕╓тарним
;; драйвером ма╓ в╕дом╕ проблеми - не запускаються Wayland-сес╕╖ й бува╓ чорний
;; екран на switchable graphics. desktop.scm уже прибира╓ GDM, тож цей проф╕ль
;; лише переда╓ sddm-service-type у конф╕гурац╕ю Xorg.
;;
;; ЗБИРАТИ:
;;   guix time-machine -C channels/compatibility.lock.scm -L . -- system -L . build systems/compatibility.scm --dry-run
;;
;; Перед включенням драйвера в ISO перев╕рити право на розповсюдження: Nonguix
;; завантажу╓ б╕нарники з NVIDIA, ╕ це не те саме, що право покласти ╖х в образ.

(use-modules (gnu)
             (gnu services sddm)
             (nonguix transformations)
             (nongnu packages linux)
             (nongnu packages nvidia))

(define base-os
  (load (string-append (dirname (current-filename)) "/desktop.scm")))

;; nvda-580 - г╕лка драйвера, яка за таблицею п╕дтримки Nonguix покрива╓ в╕д
;; Pascal (GeForce 10) до Blackwell. Для Pascal це остання г╕лка, що взагал╕
;; п╕дтриму╓ ц╕ карти пропр╕╓тарним шляхом.
;;
;; configure-xorg? прийма╓ тип служби дисплейного менеджера: без цього Xorg не
;; д╕зна╓ться про модуль nvidia, ╕ сес╕я не старту╓.
(define nvidia-transform
  (nonguix-transformation-nvidia
   #:driver nvda-580
   #:configure-xorg? sddm-service-type))

(nvidia-transform
 (operating-system
  (inherit base-os)

  ;; linux-firmware потр╕бен частин╕ перифер╕╖; в╕н nonfree ╕ живе лише тут.
  (firmware (cons* linux-firmware %base-firmware))

  (kernel-arguments
   (append '("modprobe.blacklist=nouveau")
           (operating-system-kernel-arguments base-os)))))
