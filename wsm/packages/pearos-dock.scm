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
  #:use-module (guix git-download)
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
       (method git-fetch)
       (uri (git-reference
             (url "https://github.com/pearOS-archlinux/pkgbuilds")
             (commit %pearos-dock-commit)))
       (file-name (git-file-name name version))
       ;; Хеш НЕ обчислено: Guix у середовищі автора відсутній, а без нього
       ;; рецепт не збереться. Це чесний NOT_VERIFIED, а не заглушка.
       (sha256 #f)))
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
           libplasma))
    (synopsis "Tahoe-style dock for KDE Plasma 6")
    (description
     "PearDock — док у стилі macOS Tahoe для KDE Plasma 6, з pearOS.
Містить launcher, перемикання вікон, анімацію та масштабування іконок.

Це opt-in компонент WSM Desktop: він не входить до стандартного профілю
і не змінює типове розташування панелей Plasma.")
    (home-page "https://github.com/pearOS-ArchLinux/pearos-dock")
    (license gpl2+)))
