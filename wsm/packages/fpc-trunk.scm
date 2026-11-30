;; SPDX-License-Identifier: LicenseRef-Volnist
;;
;; Нативний Free Pascal 3.3.1 (trunk) як рецепт WSM-каналу Guix.
;;
;; Походження: перенесено з локального рецепту fpc-trunk.scm, який
;; використовувався поза каналом. Тепер джерело пакета зафіксоване тут і
;; доступне через модуль (wsm packages fpc-trunk), а не через окремий файл
;; у домашньому каталозі.
;;
;; Піни: fpc/build @ 3a45536c1777044b7455c9070ab9f532c4d88d17;
;; його fpcsrc вказує на trunk-коміт
;; 81ea3d94a89bb7c1b024e559d43bbc02c958209e. fpcbuild, а не fpc/source,
;; обраний навмисно: його розкладка (fpcsrc/, fpcdocs/, install/) відповідає
;; рецепту Guix `fpc`.
;;
;; Ліцензію пакета успадковано від upstream `fpc`: цей модуль не оголошує
;; ВОЛЬНІСТЬ на чужий компілятор. ВОЛЬНІСТЬ стосується лише нашого рецепта.

(define-module (wsm packages fpc-trunk)
  #:use-module (guix packages)
  #:use-module (guix git-download)
  #:use-module (guix utils)
  #:use-module (gnu packages)
  #:use-module (gnu packages pascal)
  #:export (fpc-trunk))

(define %fpcbuild-commit "3a45536c1777044b7455c9070ab9f532c4d88d17")
(define %fpc-trunk-version "3.3.1")

;; Bootstrap-компілятор Guix — 3.2.2, не 3.3.1. Ім'я "fpc" тут не назва
;; нового пакета, а шлях, який upstream-фази мають зашитий у собі.
(define %bootstrap-version "3.2.2")
(define %bootstrap-name "fpc")

(define %arch
  (cond ((target-aarch64?) "aarch64")
        ((target-x86-32?) "i386")
        ((target-ppc32?) "powerpc")
        ((target-ppc64le?) "powerpc64")
        ((target-x86-64?) "x86_64")
        (else "unknown")))

(define %suffix
  (cond ((target-aarch64?) "a64")
        ((target-x86-32?) "386")
        ((target-ppc32?) "ppc")
        ((target-ppc64le?) "ppc64")
        ((target-x86-64?) "x64")
        (else "")))

(define-public fpc-trunk
  (package
    (inherit fpc)
    (name "fpc-trunk")
    ;; Тримати у синхроні з Makefile.fpc trunk-джерела: install-фаза
    ;; шукає lib/fpc/3.3.1/samplecfg.
    (version %fpc-trunk-version)
    (source
     (origin
       (inherit (package-source fpc))
       (method git-fetch)
       (uri (git-reference
             (url "https://gitlab.com/freepascal.org/fpc/build.git")
             (commit %fpcbuild-commit)
             (recursive? #t)))
       (file-name (git-file-name name version))
       (sha256
        (base32 "07f6igdpdnwzjc4syp6yyradjfwmr7ywd6czm9gaqbm4ixkvypfs"))
       ;; Патч glibc 2.34 до trunk не застосовується; reproducibility-патч
       ;; застосовується, тому лишаємо тільки його.
       (patches (search-patches "fpc-reproducibility.patch"))
       ;; Upstream-снипет видаляє файл, якого в trunk уже немає.
       (snippet
        '(begin
           (rename-file "install/doc" "install-doc")
           (rename-file "install/man" "install-man")
           (delete-file-recursively "install")
           (mkdir-p "install")
           (rename-file "install-doc" "install/doc")
           (rename-file "install-man" "install/man")
           (if (file-exists? "fpcsrc/tests/utils/dosbox/exitcode.exe")
               (delete-file "fpcsrc/tests/utils/dosbox/exitcode.exe"))))))
    (arguments
     (substitute-keyword-arguments (package-arguments fpc)
       ((#:phases phases)
        `(modify-phases ,phases
           ;; Upstream зашиває шляхи bootstrap 3.2.2; адаптуємо їх під
           ;; 3.3.1-дерево, не підміняючи власну назву пакета.
           (replace 'install-bin
             (lambda* (#:key inputs #:allow-other-keys)
               (let ((fpc-bootstrap-path
                      (string-append (getcwd) "/../"
                                     ,%bootstrap-name "-"
                                     ,%bootstrap-version "/fpc-bin")))
                 (with-directory-excursion
                   (string-append fpc-bootstrap-path "/fpc-"
                                  ,%bootstrap-version "." ,%arch "-linux")
                   (let ((binary-tarball
                          (string-append "binary." ,%arch "-linux.tar"))
                         (compiler-tarball
                          (string-append "base." ,%arch "-linux.tar.gz"))
                         (fpcmake-tarball
                          (string-append "utils-fpcm." ,%arch "-linux.tar.gz")))
                     (invoke "tar" "xvf" binary-tarball compiler-tarball
                             fpcmake-tarball)
                     (invoke "tar" "xvf" compiler-tarball "-C..")
                     (invoke "tar" "xvf" fpcmake-tarball "-C.."))))))
           (replace 'build
             (lambda* (#:key inputs #:allow-other-keys)
               (let* ((fpc-bootstrap-path
                       (string-append (getcwd) "/../"
                                      ,%bootstrap-name "-"
                                      ,%bootstrap-version "/fpc-bin"))
                      (fpc-bin (string-append fpc-bootstrap-path "/bin"))
                      (fpc (string-append fpc-bin "/fpc"))
                      (fpcmake (string-append fpc-bin "/fpcmake")))
                 ;; Bootstrap-компілятору потрібен власний каталог юнів 3.2.2.
                 (setenv "PATH"
                         (string-append (getenv "PATH") ":"
                                        fpc-bootstrap-path "/lib/fpc/"
                                        ,%bootstrap-version))
                 (setenv "FPC" fpc)
                 (invoke fpcmake (string-append "-T" ,%arch "-linux"))
                 (invoke "make" "build" "NOGDB=1"))))
           ;; У trunk немає fpcdocs/prog.tex; пропускаємо відсутні файли.
           (replace 'patch-release-date
             (lambda _
               (for-each
                (lambda (file)
                  (when (file-exists? file)
                    (substitute* file
                      (("\\{\\$I(NCLUDE)? %DATE%\\}")
                       (format #f "'~a'" "2021/05/19")))))
                (list "fpcdocs/prog.tex"
                      "fpcsrc/packages/amunits/examples/sortdemo.pas"
                      "fpcsrc/packages/libogcfpc/src/ogc/libversion.inc"
                      "fpcsrc/utils/fpcres/fpcjres.pas"
                      "fpcsrc/utils/fpcres/fpcres.pas"
                      "fpcsrc/utils/fpcm/fpcmmain.pp"
                      "fpcsrc/utils/fpcreslipo/fpcreslipo.pp"
                      "fpcsrc/compiler/version.pas"))))
           (replace 'install
             (lambda* (#:key outputs #:allow-other-keys)
               (let* ((out (assoc-ref outputs "out"))
                      (ppc (string-append "ppc" ,%suffix))
                      (version-dir (string-append out "/lib/fpc/" ,version)))
                 (invoke "make" "install" "NOGDB=1"
                         (string-append "INSTALL_PREFIX=" out))
                 (let ((lib (string-append out "/lib/libpas2jslib.so")))
                   (when (file-exists? lib) (delete-file lib)))
                 (symlink (string-append version-dir "/" ppc)
                          (string-append out "/bin/" ppc))
                 (mkdir-p (string-append out "/etc"))
                 (invoke (string-append version-dir "/samplecfg")
                         version-dir (string-append out "/etc")))))))))))
