;; SPDX-License-Identifier: LicenseRef-VOLNOSTI
;;
;; Free Pascal Compiler з гілки розробки (trunk, версія 3.3.1) як рецепт каналу
;; VOLNOSTI. Це той самий компілятор, яким збирається образ «Вишні» (#948): його
;; зібрано й перевірено в образі. Збирається з git-сирців проєкту Free Pascal,
;; початковим компілятором слугує fpc 3.2.2 із Guix.
;;
;; Пін: fpc/source @ 9f09d0a4273d3a5430196b8404a32978938af0c1.
;;
;; Ліцензію пакета успадковано від upstream `fpc` (GPL-2.0+, LGPL-2.0+ з
;; винятком для RTL): цей модуль не оголошує ВОЛЬНОСТІ на чужий компілятор.
;; ВОЛЬНОСТІ стосуються лише нашого рецепта.
;;
;; Раніше тут був інший рецепт (з fpc/build), який ніколи не збирався в каналі й
;; ніким не використовувався; його замінено цим, перевіреним.

(define-module (wsm packages fpc-trunk)
  #:use-module (guix packages)
  #:use-module (guix gexp)
  #:use-module (guix git-download)
  #:use-module (guix build-system gnu)
  #:use-module (gnu packages pascal)
  #:export (fpc-trunk))

(define %fpc-trunk-commit "9f09d0a4273d3a5430196b8404a32978938af0c1")
(define %fpc-trunk-revision "0")

(define-public fpc-trunk
  (package
    (inherit fpc)
    (name "fpc-trunk")
    ;; Реалізація нижче жорстко прив’язана до x86_64 (ld-linux, ppcx64).
    ;; Не успадковуємо неперевірені архітектури upstream-пакета fpc.
    (supported-systems '("x86_64-linux"))
    (version (git-version "3.3.1" %fpc-trunk-revision %fpc-trunk-commit))
    (source (origin
              (method git-fetch)
              (uri (git-reference
                    (url "https://gitlab.com/freepascal.org/fpc/source.git")
                    (commit %fpc-trunk-commit)))
              (file-name (git-file-name name version))
              (sha256
               (base32 "0as02bjhln2dprzmrlra3lrmkx146nr0xjvxiah12fiqw8k0r93w"))))
    ;; початковий компілятор: звичайний fpc 3.2.2 (він уже обгорнутий ld-wrapper і glibc)
    (native-inputs (list fpc))
    (arguments
     `(#:tests? #f
       #:phases
       (modify-phases %standard-phases
         (add-after 'patch-source-shebangs 'patch-inline-shebangs
           (lambda _
             (substitute* "compiler/cscript.pas"
               (("#!/bin/sh") (string-append "#!" (which "sh"))))))
         (replace 'configure
           (lambda* (#:key inputs outputs #:allow-other-keys)
             (let ((ld.so (search-input-file inputs "/lib/ld-linux-x86-64.so.2")))
               (substitute* "compiler/systems/t_linux.pas"
                 ;; шлях до динамічного завантажувача glibc із Guix
                 (("/lib64/ld-linux-x86-64.so.2") ld.so)
                 ;; glibc у шляху пошуку ld
                 (("if \\(isdll\\) then")
                  (string-append
                   "Add('SEARCH_DIR(\"" (assoc-ref inputs "libc") "/lib" "\")');\n"
                   "if (isdll) then")))
               (substitute* "compiler/options.pas"
                 (("exepath\\+'../etc/'")
                  (string-append "'" (assoc-ref outputs "out") "/etc'"))))))
         (replace 'build
           (lambda* (#:key inputs #:allow-other-keys)
             (setenv "FPC" (search-input-file inputs "/bin/fpc"))
             (invoke "make" "all" "NOGDB=1")))
         (replace 'install
           (lambda* (#:key inputs outputs #:allow-other-keys)
             (let* ((out (assoc-ref outputs "out"))
                    (libdir (string-append out "/lib/fpc/3.3.1")))
               (setenv "FPC" (search-input-file inputs "/bin/fpc"))
               (invoke "make" "install" "NOGDB=1"
                       (string-append "INSTALL_PREFIX=" out))
               ;; файли, що не проходять перевірку RUNPATH (як у пакета fpc)
               (when (file-exists? (string-append out "/lib/libpas2jslib.so"))
                 (delete-file (string-append out "/lib/libpas2jslib.so")))
               ;; ppcx64 поруч із fpc, щоб драйвер його знайшов
               (symlink (string-append libdir "/ppcx64")
                        (string-append out "/bin/ppcx64"))
               (mkdir-p (string-append out "/etc"))
               (invoke (string-append libdir "/samplecfg")
                       libdir (string-append out "/etc")))))
         (add-after 'install 'wrap
           (lambda* (#:key inputs outputs #:allow-other-keys)
             (let* ((out (assoc-ref outputs "out"))
                    (fpc (string-append out "/bin/fpc"))
                    (ld (assoc-ref inputs "ld-wrapper"))
                    (glibc (assoc-ref inputs "glibc")))
               (wrap-program fpc
                 `("PATH" ":" prefix (,(string-append ld "/bin")))
                 `("LIBRARY_PATH" ":" prefix (,(string-append glibc "/lib"))))))))))
    (synopsis "Free Pascal Compiler, development trunk (3.3.1)")))
