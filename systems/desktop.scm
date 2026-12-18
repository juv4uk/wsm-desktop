;; SPDX-License-Identifier: LicenseRef-VOLNOSTI
;;
;; WSM Desktop - ц╕льовий десктопний проф╕ль з KDE Plasma.
;;
;; СТАТУС: не з╕брано й не перев╕рено. У середовищ╕, де цей файл написано,
;; нема╓ н╕ Guix, н╕ QEMU, тому жоден рядок нижче не виконано. Перш н╕ж
;; вважати цей проф╕ль працездатним, його треба з╕брати й завантажити на
;; машин╕ з Guix:
;;
;;     guix system build systems/desktop.scm
;;     guix system vm --no-graphic systems/desktop.scm
;;
;; Назви служб ╕ пол╕в зв╕ряти з пос╕бником т╕╓╖ рев╕з╕╖ Guix, яку ф╕ксу╓
;; channels.lock.scm. Якщо поле не зб╕га╓ться - правити тут, а не в
;; документац╕╖.
;;
;; Чого тут св╕домо нема╓:
;;   - nonfree firmware ╕ драйвер╕в: вони належать проф╕лю WSM Compatibility
;;     ╕ потребують окремого р╕шення за docs/ETHICS.md;
;;   - Nonguix: Free-проф╕ль не повинен в╕д нього залежати (ADR 0003);
;;   - автоматичного встановлення: цей файл опису╓ систему, а не ╕нсталятор.

;; Keep the Free desktop on the stock linux-libre + Mesa path. Hardware-specific
;; firmware requirements and validation states live in the H170 matrix; do not
;; import the Compatibility-only wsm-gp107.modconfig into this system.
(use-modules (gnu)
             (gnu system locale)
             (wsm systems performance)
             (gnu services desktop)
             (gnu services xorg)
             (gnu services networking)
             (gnu services sddm)
             (gnu services sound)
             (gnu services xorg)
             (gnu services cups)
             (gnu packages fonts))
;; (gnu packages kde-plasma) не потр╕бен: пакет plasma приходить через
;; plasma-desktop-service-type, а не через поле packages.

(operating-system
  (host-name "wsm")
  (timezone "Europe/Kyiv")

  ;; Локаль - укра╖нська, але з en_US як запасним вар╕антом: частина
  ;; застосунк╕в дос╕ лама╓ться на не-англ╕йському locale за замовчуванням.
  (locale "uk_UA.utf8")
  (locale-definitions
   (list (locale-definition (name "uk_UA.utf8") (source "uk_UA"))
         (locale-definition (name "en_US.utf8") (source "en_US"))))

  ;; Дв╕ розкладки: латинка для парол╕в ╕ шлях╕в, укра╖нська для роботи.
  (keyboard-layout (keyboard-layout "us,ua" #:options '("grp:alt_shift_toggle")))

  (bootloader
   (bootloader-configuration
    (bootloader grub-efi-bootloader)
    (targets (list "/boot/efi"))
    (keyboard-layout keyboard-layout)))

  (file-systems
   (cons* (file-system
           (mount-point "/")
           (device (file-system-label "wsm-root"))
           (type "ext4"))
          (file-system
           (mount-point "/boot/efi")
           (device (file-system-label "wsm-efi"))
           (type "vfat"))
          %base-file-systems))

  (users
   (cons* (user-account
           (name "wsm")
           (comment "WSM Desktop")
           (group "users")
           (supplementary-groups '("wheel" "netdev" "audio" "video" "lp"))
           (home-directory "/home/wsm"))
          %base-user-accounts))

  ;; Шрифти з кирилицею - обов'язков╕, ╕накше укра╖нський ╕нтерфейс
  ;; показу╓ться квадратами.
  (packages
   (append (list font-dejavu font-liberation font-google-noto font-google-noto-sans-cjk)
           %base-packages))

  (services
   (append
    ;; Служби, що впливають на затримку: zram, earlyoom, fstrim.
    ;; Кожна пояснена в systems/performance.scm, меж╕ - в docs/PERFORMANCE.md.
    %wsm-performance-services

    (list
     ;; Робоче середовище.
     (service plasma-desktop-service-type)

     ;; Один граф╕чний вх╕д. GDM ╕з %desktop-services прибира╓мо нижче,
     ;; ╕накше два дисплейн╕ менеджери борються за один seat.
     ;; display-server навмисно НЕ задано: у Guix значення "wayland" для
     ;; sddm-service-type в╕доме як зламане - екран лиша╓ться чорним, бо
     ;; greeter не налаштований п╕д wayland. Помилку заф╕ксовано в Guix
     ;; (bug#68939), а патч bug#70527 змушу╓ службу ╕гнорувати це значення й
     ;; усе одно використовувати x11. Трима╓мо типовий x11, доки служба не
     ;; почне п╕дтримувати wayland по-справжньому.
     (service sddm-service-type (sddm-configuration))

     ;; Звук.
     ;; Системного PulseAudio тут НЕМА╢ навмисно.
     ;;
     ;; Звук обслугову╓ PipeWire у користувацькому сеанс╕ (systems/home.scm), ╕
     ;; в╕н же в╕дпов╕да╓ на PulseAudio-протокол через pipewire-pulse. Два
     ;; демони на одному пристро╖ б'ються: спершу за волод╕ння картою, пот╕м за
     ;; Bluetooth-проф╕л╕, ╕ результат вигляда╓ як "звук зник сам".
     ;;
     ;; Якщо колись знадобиться звук без входу користувача (наприклад, kiosk),
     ;; це буде окремий проф╕ль, а не типове значення.

     ;; Друк. Типовий наб╕р драйвер╕в у cups-configuration уже м╕стить
     ;; cups-filters, hplip-minimal, escpr, splix ╕ foomatic, тож окремо ╖х
     ;; перел╕чувати не потр╕бно. Веб-╕нтерфейс ув╕мкнений, бо без нього
     ;; додати мережевий принтер нема як: конф╕ги в Guix read-only, ╕
     ;; cupsctl WebInterface=yes н╕чого не зм╕нить.
     (service cups-service-type
              (cups-configuration
               (web-interface? #t)
               (default-paper-size "A4")))

     ;; Bluetooth ув╕мкнений. Ран╕ше тут стояло #f з аргументом "рад╕о, якого
     ;; н╕хто не просив". Аргумент не витримав зустр╕ч╕ з реальн╕стю: людина з
     ;; Bluetooth-мишею чи клав╕атурою не може п╕дключити ╖х п╕сля
     ;; завантаження, якщо контролер вимкнений, а п╕дключити мишу без миш╕ -
     ;; окрема задача. Це р╕вно той випадок, коли "безпечн╕ше" означа╓
     ;; "непрацездатне".
     (service bluetooth-service-type
              (bluetooth-configuration
               (auto-enable? #t))))

    (modify-services %desktop-services
      ;; Р╕вно один дисплейний менеджер.
      (delete gdm-service-type)

      ;; Мережа через NetworkManager, DNS - в╕д DHCP, без жорстко заданих
      ;; сервер╕в: про╓кт не ма╓ вбудовувати чуж╕ резолвери.
      (network-manager-service-type
       config => (network-manager-configuration
                  (inherit config)
                  (dns "default"))))))

  (name-service-switch %mdns-host-lookup-nss))
