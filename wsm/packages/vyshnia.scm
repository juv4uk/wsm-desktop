;; SPDX-License-Identifier: LicenseRef-Volnist
;;
;; Єдина UI-система «Вишня» (#948) як модуль каналу WSM.
;;
;; Тут три пакети: vyshnia-m0 (оболонка, Free Pascal із ui/src), vyshnia-fp
;; (IDE fp з нашими драйверами екрана й меню, ADR 0012) і fpc-trunk-vyshnia
;; (компілятор Free Pascal 3.3.1 з піном 9f09d0a, яким збирається сам образ).
;;
;; Ліцензії: наш код (оболонка, обгортки) під ВОЛЬНІСТЬ через wsm-license;
;; компілятор і IDE лишаються на ліцензіях Free Pascal (GPL-2.0+, LGPL-2.0+ з
;; винятком для RTL). Цей модуль не оголошує ВОЛЬНІСТЬ на чужий код.
;;
;; fpc-trunk-vyshnia має ім'я пакета "fpc-trunk" і версію 3.3.1-0.9f09d0a; це
;; інший рецепт, ніж (wsm packages fpc-trunk) (той збирається з fpc/build).
;; Імена змінних різні, щоб модулі можна було підключати разом. Ім'я пакета
;; навмисно не змінено: воно входить у хеш у сховищі, а компілятор збирається
;; довго.
;;
;; Джерела беруться з дерева каналу (ui/src, ui/fp) через local-file, як і в
;; (wsm packages wsm).

(define-module (wsm packages vyshnia)
  #:use-module (guix packages)
  #:use-module (guix gexp)
  #:use-module (guix git-download)
  #:use-module (guix build-system gnu)
  #:use-module (gnu packages pascal)
  #:use-module (gnu packages commencement)
  #:use-module (wsm licenses)
  #:use-module ((guix licenses) #:prefix license:)
  #:export (fpc-trunk-vyshnia vyshnia-m0 vyshnia-fp))

(define %fpc-trunk-commit "9f09d0a4273d3a5430196b8404a32978938af0c1")
(define %fpc-trunk-revision "0")

(define-public fpc-trunk-vyshnia
  (package
    (inherit fpc)
    (name "fpc-trunk")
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

(define-public vyshnia-m0
  (package
    (name "vyshnia-m0")
    (version "0.1.0")
    (source (local-file "../../ui/src" "vyshnia-src" #:recursive? #t))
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
    (license wsm-license)))

(define-public vyshnia-fp
  (package
    (name "vyshnia-fp")
    (version "0.1.0")
    (source (package-source fpc-trunk-vyshnia))
    (build-system gnu-build-system)
    (native-inputs
     `(("fpc-trunk" ,fpc-trunk-vyshnia)
       ("gcc-toolchain" ,gcc-toolchain)
       ("vyshnia-fp-src" ,(local-file "../../ui/fp" "vyshnia-fp-src" #:recursive? #t))
       ("vyshnia-ui-src" ,(local-file "../../ui/src" "vyshnia-ui-src" #:recursive? #t))))
    (arguments
     (list
      #:tests? #f
      #:phases
      #~(modify-phases %standard-phases
          (delete 'configure)
          (replace 'build
            (lambda* (#:key native-inputs inputs #:allow-other-keys)
              (let* ((all (or native-inputs inputs))
                     (fpc-dir (assoc-ref all "fpc-trunk"))
                     (fpc (string-append fpc-dir "/bin/fpc"))
                     (units (string-append fpc-dir "/lib/fpc/3.3.1/units/x86_64-linux"))
                     (drv (assoc-ref all "vyshnia-fp-src"))
                     (ui (assoc-ref all "vyshnia-ui-src"))
                     (cdir (string-append (getcwd) "/compiler"))
                     (ide (string-append (getcwd) "/packages/ide"))
                     (fv (string-append (getcwd) "/packages/fv/src"))
                     (cu (string-append (getcwd) "/cu"))
                     (out (string-append (getcwd) "/out")))
                (mkdir-p cu)
                (mkdir-p out)
                ;; повідомлення компілятора (msgtxt.inc) генерує msg2inc
                (with-directory-excursion cdir
                  (invoke fpc "-FE." "-FU." "utils/msg2inc.pp")
                  (invoke "./msg2inc" "msg/errore.msg" "msg" "msg"))
                ;; модулі компілятора, які потрібні IDE (compunit)
                (with-directory-excursion (string-append ide "/compiler")
                  (invoke fpc "-Ur" "-dNOCATCH" "-dx86_64" "-dBrowserCol" "-dNOOPT"
                          (string-append "-Fu" cdir)
                          (string-append "-Fu" cdir "/x86_64")
                          (string-append "-Fu" cdir "/x86")
                          (string-append "-Fu" cdir "/targets")
                          (string-append "-Fu" cdir "/systems")
                          (string-append "-Fi" cdir)
                          (string-append "-Fi" cdir "/x86_64")
                          (string-append "-Fu" units "/*")
                          (string-append "-FU" cu)
                          "compunit.pas"))
                ;; три рядки, що підключають наші модулі
                (invoke "sh" (string-append drv "/patch-ide.sh") ide fv)
                (with-directory-excursion ide
                  (invoke fpc "-Sg" "-dx86_64" "-dNODEBUG" "-dNOGDB"
                          (string-append "-Fu" cu)
                          (string-append "-Fu" cdir)
                          (string-append "-Fu" cdir "/x86_64")
                          (string-append "-Fu" cdir "/x86")
                          (string-append "-Fu" cdir "/targets")
                          (string-append "-Fu" cdir "/systems")
                          (string-append "-Fi" cdir)
                          (string-append "-Fi" cdir "/x86_64")
                          "-dBrowserCol" "-dNOCATCH"
                          ;; Free Vision збираємо з патчених сирців: українські рядки
                          (string-append "-Fu" fv)
                          (string-append "-Fi" fv)
                          (string-append "-Fu" units "/*")
                          (string-append "-Fu" drv)
                          (string-append "-Fi" ui)
                          (string-append "-FU" out)
                          (string-append "-o" out "/fp-vyshnia")
                          "fp.pas"))
                #t)))
          (replace 'install
            (lambda* (#:key outputs #:allow-other-keys)
              (let ((bin (string-append (assoc-ref outputs "out") "/bin")))
                (mkdir-p bin)
                (install-file "out/fp-vyshnia" bin)
                #t))))))
    (home-page "https://www.freepascal.org")
    (synopsis "Free Pascal IDE з драйверами екрана й меню для оболонки Вишня")
    (description
     "IDE fp з Free Pascal 3.3.1, зібрана з драйверами Video, Keyboard і Mouse,
які розмовляють з оболонкою «Вишня» текстовим протоколом, і мостом меню в глобальну
стрічку системи.")
    (license license:gpl2+)))
