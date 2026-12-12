;; SPDX-License-Identifier: LicenseRef-Volnist
;;
;; WSM Desktop — PearDock (pearOS dock для KDE Plasma 6)
;;
;; СТАТУС: SOURCE. Рецепт написано за дослідженням #920, але НЕ зібрано:
;; Guix у середовищі автора відсутній. Позначки BUILD/RUNTIME/QEMU — ні.
;;
;; Джерело — монорепозиторій pearOS pkgbuilds, підкаталог `pearos-dock/`.
;; PKGBUILD має порожній `source=()`, тобто збирається з локального
;; checkout-у; тому піном є коміт монорепозиторію, а не tarball.
;;
;; ЧОМУ ЦЕ ВЗАГАЛІ МОЖЛИВО (дослідження #920):
;;   CMake PearDock: QT_MIN_VERSION 6.4.0, KF6_MIN_VERSION 6.0.0
;;   Pinned Guix:    Qt 6.12.0, KF6 6.24.0
;;   → обидві вимоги задоволені без жодного bump. Це відрізняє Dock від
;;     AppMenu, який вимагає KF6 ≥ 6.26.0 і на pinned Guix не збереться.
;;
;; ЩО НЕ ПЕРЕНЕСЕНО З ARCH (закон гільдії №5):
;;   - `pear-temp-fix` — Arch-специфічний пакет, у Guix не існує й не потрібен;
;;   - `QT_PLUGIN_PATH` з PKGBUILD — у Guix ламає ізоляцію профілів.
;;
;; ВАЖЛИВО: CMake-проєкт усередині зветься `kara`, а не `pearos-dock`.
;; Тому `#:configure-flags` і шляхи встановлення мусять це враховувати.

(define-module (wsm packages pearos-dock)
  #:use-module (guix packages)
  #:use-module (guix download)
  #:use-module (guix build-system cmake)
  #:use-module (guix licenses)
  #:use-module (guix utils)
  #:use-module (gnu packages kde)
  #:use-module (gnu packages kde-frameworks)
  #:use-module (gnu packages kde-plasma)
  #:use-module (gnu packages qt))

(define %pearos-dock-commit
  "634f17aac842a644efeb9b2454e15a60db949bc0")

(define-public pearos-dock
  (package
    (name "pearos-dock")
    (version "26.6.10")
    (source
     (origin
       (method url-fetch)
       ;; Тарбол монорепозиторію на PINNED коміті, не рухома гілка.
       (uri (string-append
             "https://github.com/pearOS-archlinux/pkgbuilds/archive/"
             %pearos-dock-commit ".tar.gz"))
       (file-name (string-append name "-" version "-checkout.tar.gz"))
       ;; sha256 у hex: 623fa7241355a855aa8300a157256355
       ;;                edcd2d632e12b3a009836037d70c96c4
       ;; Звірити однією командою:
       ;;   guix hash -x --serializer=nar <розпакований-тарбол>  — не те,
       ;;   правильніше: guix download <той-самий-uri> і порівняти.
       (sha256
        (base32 "1i4n1kbkfq4316hb64ifccnwvvamccjmg880hfm5ba2m2cjafgv2"))))
    (build-system cmake-build-system)
    (arguments
     (list
      ;; Джерело лежить у підкаталозі монорепозиторію.
      #:build-directory "pearos-dock"
      #:tests? #f                      ; у PearDock немає тестового набору
      #:configure-flags
      #~(list "-DCMAKE_BUILD_TYPE=Release")
      #:phases
      #~(modify-phases %standard-phases
          ;; CMakeLists лежить у підкаталозі, тому конфігурацію запускаємо
          ;; з нього, а не з кореня checkout-у.
          (replace 'configure
            (lambda* (#:key outputs configure-flags #:allow-other-keys)
              (let ((out (assoc-ref outputs "out")))
                (mkdir-p "build")
                (with-directory-excursion "build"
                  (apply invoke "cmake"
                         (append configure-flags
                                 (list "-DCMAKE_INSTALL_PREFIX=" out
                                       "../pearos-dock"))))))))))
    (native-inputs
     (list extra-cmake-modules))
    (inputs
     (list qtbase
           qtdeclarative
           ki18n
           kservice
           kwindowsystem
           kconfig
           kconfigwidgets
           kcoreaddons
           kitemmodels
           plasma-activities
           libplasma
           ;; libprocesscore (soname-шим pear-temp-fix) входить у libksysguard.
           ;; Guix збирає з джерела, тому шим .so.10→.so.11 не потрібен —
           ;; потрібна сама залежність, інакше лінкування впаде.
           libksysguard))
    (synopsis "Tahoe-style dock for KDE Plasma 6")
    (description
     "PearDock — док у стилі macOS Tahoe для KDE Plasma 6, з pearOS.
Містить launcher, перемикання вікон, анімацію та масштабування іконок.

Це opt-in компонент WSM Desktop: він не входить до стандартного профілю
і не змінює типове розташування панелей Plasma.")
    (home-page "https://github.com/pearOS-ArchLinux/pearos-dock")
    ;; Ліцензія НЕ одна. Аудит дерева (187 файлів) дає:
    ;;   30 файлів — GPL-2.0-or-later
    ;;    6 файлів — LGPL-2.0-or-later
    ;;   37 текстових файлів без SPDX взагалі
    ;; Один символ gpl2+ тут був би неправдою про LGPL-частину.
    (license (list gpl2+ lgpl2.0+))))
