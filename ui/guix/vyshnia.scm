;; SPDX-License-Identifier: LicenseRef-Volnist
;;
;; Єдина UI-система WSM (#948): пакет ядра M0 і мінімальна система для QEMU.
;;
;; Пакет збирається Free Pascal із вихідників у ui/src. Система це перевірка
;; ланцюга «ядро linux-libre + наш бінарник» у disposable VM: при старті вона
;; малює еталонну сцену на системну консоль. Це не завершена конфігурація WSM
;; Desktop. Прошивки nonfree не підключаються.
;;
;; Збирання пакета:
;;   guix build -f ui/guix/vyshnia.scm
;; Образ для QEMU:
;;   guix system image --image-type=qcow2 ui/guix/vyshnia-os.scm

(define-module (vyshnia)
  #:use-module (guix packages)
  #:use-module (guix gexp)
  #:use-module (guix build-system gnu)
  #:use-module (gnu packages pascal)
  #:use-module ((guix licenses) #:prefix license:))

(define-public vyshnia-m0
  (package
    (name "vyshnia-m0")
    (version "0.1.0")
    (source (local-file "../src" "vyshnia-src" #:recursive? #t))
    (build-system gnu-build-system)
    (arguments
     (list
      #:tests? #f
      #:phases
      #~(modify-phases %standard-phases
          (delete 'configure)
          (replace 'build
            (lambda _
              (mkdir-p "build")
              (invoke "fpc" "-Mobjfpc" "-Sh" "-O2" "-vewn"
                      "-FUbuild" "-Fusrc" "-obuild/vyshnia-m0"
                      "vyshnia_m0.lpr")))
          (replace 'install
            (lambda _
              (let ((bin (string-append #$output "/bin")))
                (mkdir-p bin)
                (install-file "build/vyshnia-m0" bin)))))))
    (native-inputs (list fpc))
    (home-page "https://github.com/juv4uk/wsm-desktop")
    (synopsis "Ядро єдиної UI-системи WSM, віха M0")
    (description "Кадровий буфер 1 біт на піксель й еталонна сцена.")
    (license #f)))

vyshnia-m0
