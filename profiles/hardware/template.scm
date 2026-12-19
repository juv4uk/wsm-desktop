;; SPDX-License-Identifier: LicenseRef-VOLNOSTI
;;
;; ШАБЛОН profile.scm для апаратного проф╕лю. Не ╓ проф╕лем.
;;
;; Коп╕юйте в profiles/hardware/<vendor>/<model>/profile.scm лише тод╕, коли ╓
;; native Linux evidence з ц╕╓╖ машини. Див. profiles/hardware/README.md:
;; в╕дсутн╕сть проф╕лю - чесний стан, синтетичний каталог - н╕.
;;
;; Генератор доказ╕в хешу╓ ТОЧН╤ байти цього файлу. Будь-яка правка п╕сля
;; збору доказ╕в анулю╓ bundle, тому спершу довед╕ть файл до ф╕нального
;; вигляду, а вже пот╕м запускайте scripts/draft_profile_evidence.py.
;;
;; Зам╕н╕ть кожне ЗАМ╤НИТИ. Не залишайте жодного в опубл╕кованому проф╕л╕:
;; коментар ╕з ЗАМ╤НИТИ в тому, що назива╓ться декларац╕╓ю, - це об╕цянка,
;; яку н╕хто не перев╕ряв.

(use-modules (gnu)
             (gnu services)
             (gnu services base)
             (gnu services desktop)
             (gnu services networking)
             (gnu services shepherd)
             (gnu system nss)
             (gnu packages linux))

;; Цей шаблон створю╓ лише H170 Free candidate:
;; оф╕ц╕йний Guix + Linux-libre + upstream Mesa.
;; Один boot profile ма╓ один активний GPU-драйвер. Не зм╕шуйте nouveau
;; ╕ пропр╕╓тарний nvidia в одному boot profile.
;;
;; Compatibility - окрема конф╕гурац╕я з власним channel lock, non-libre
;; kernel та driver path; вона не вмика╓ться зм╕нною або перемикачем у цьому
;; шаблон╕. Для GP107 firmware distribution gate залиша╓ться окремим.
(operating-system
  (host-name "ЗАМ╤НИТИ")
  (timezone "ЗАМ╤НИТИ")
  (locale "ЗАМ╤НИТИ")

  ;; Ядро. Для 'free - linux-libre. Для 'compatibility - nongnu linux,
  ;; бо пропр╕╓тарний модуль не збира╓ться проти Linux-libre.
  (kernel linux-libre)

  ;; Аргументи ядра ф╕ксують саме те, що перев╕рялося. Не додавайте сюди
  ;; прапорц╕ "на всяк випадок": кожен ╕з них - частина доказу.
  (kernel-arguments '("quiet"))

  (initrd-modules '())

  (file-systems
   ;; ЗАМ╤НИТИ на реальн╕ UUID з ц╕╓╖ машини. Не коп╕юйте чуж╕.
   (cons* (file-system
            (mount-point "/")
            (device (uuid "ЗАМ╤НИТИ" 'ext4))
            (type "ext4"))
          %base-file-systems))

  (users (cons* (user-account
                 (name "ЗАМ╤НИТИ")
                 (group "users")
                 (supplementary-groups '("wheel" "netdev" "audio" "video")))
                %base-user-accounts))

  (packages (append (list
                     ;; М╕н╕мум, потр╕бний для повторно╖ перев╕рки цього ж
                     ;; проф╕лю на ц╕й машин╕.
                     (specification->package "pciutils")
                     (specification->package "usbutils"))
                    %base-packages))

  (services
   (append (list
            (service network-manager-service-type)
            (service wpa-supplicant-service-type)
            ;; Desktop-серв╕си додаються лише якщо проф╕ль справд╕ про
            ;; робочий ст╕л. Для headless-перев╕рки ╖х не потр╕бно.
            (service elogind-service-type))
           %base-services))

  ;; М╕крокод - окремий факт з окремим доказом. Для 'free в╕н в╕дсутн╕й.
  (kernel-loadable-modules '())

  (name-service-switch %mdns-host-lookup-nss))
