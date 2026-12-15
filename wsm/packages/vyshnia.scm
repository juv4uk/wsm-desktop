;; SPDX-License-Identifier: LicenseRef-VOLNOSTI
;;
;; Єдина UI-система «Вишня» (#948) як модуль каналу WSM.
;;
;; Тут два пакети: vyshnia-m0 (оболонка, Free Pascal із ui/src) і vyshnia-fp
;; (IDE fp з нашими драйверами екрана й меню, ADR 0012). Компілятор Free Pascal
;; 3.3.1, яким збирається IDE і образ, лежить у (wsm packages fpc-trunk).
;;
;; Ліцензії: наш код (оболонка, обгортки) під ВОЛЬНОСТІ через wsm-license;
;; IDE лишається на ліцензіях Free Pascal. Цей модуль не оголошує ВОЛЬНОСТІ на
;; чужий код.
;;
;; Джерела беруться з дерева каналу (ui/src, ui/fp) через local-file, як і в
;; (wsm packages wsm).

(define-module (wsm packages vyshnia)
  #:use-module (guix packages)
  #:use-module (guix gexp)
  #:use-module (guix git-download)
  #:use-module (guix build-system gnu)
  ;; string-suffix? походить із SRFI-13. Без цього імпорту модуль
  ;; не завантажується взагалі, а збій видно лише тоді, коли Guix
  ;; його обчислює.
  #:use-module (srfi srfi-13)
  #:use-module (gnu packages pascal)
  #:use-module (gnu packages commencement)
  #:use-module (wsm licenses)
  #:use-module (wsm packages fpc-trunk)
  #:use-module ((guix licenses) #:prefix license:)
  #:export (vyshnia-m0 vyshnia-mcp vyshnia-fp))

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


(define-public vyshnia-mcp
  (package
    (name "vyshnia-mcp")
    (version "0.1.0")
    (source (local-file "../../ui/src" "vyshnia-mcp-src" #:recursive? #t))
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
                      "-FUbuild" "-Fu." "-obuild/vy-mcp-server"
                      "vy_mcp_server.lpr")))
          (replace 'install
            (lambda _
              (let ((bin (string-append #$output "/bin")))
                (mkdir-p bin)
                (install-file "build/vy-mcp-server" bin)))))))
    (native-inputs (list fpc))
    (home-page "https://github.com/juv4uk/wsm-desktop")
    (synopsis "Локальний MCP-сервер Вишні на Free Pascal")
    (description
     "Локальний MCP JSON-RPC 2.0 сервер через Unix domain socket; stdio доступний для тестів. Мережевих транспортів немає.")
    (license wsm-license)))

(define-public vyshnia-fp
  (package
    (name "vyshnia-fp")
    ;; Збірка IDE використовує units/x86_64-linux і -dx86_64.
    (supported-systems '("x86_64-linux"))
    (version "0.1.0")
    (source (package-source fpc-trunk))
    (build-system gnu-build-system)
    (native-inputs
     `(("fpc-trunk" ,fpc-trunk)
       ("gcc-toolchain" ,gcc-toolchain)
       ("vyshnia-fp-src" ,(local-file "../../ui/fp" "vyshnia-fp-src" #:recursive? #t))
       ;; IDE потрібен з ui/src ЛИШЕ vy_cp437.inc (передається як -Fi).
       ;; Без звуження кожен коміт у ui/src змінював хеш джерела й змушував
       ;; Guix перезбирати IDE — найдовшу збірку після компілятора.
       ("vyshnia-ui-src" ,(local-file "../../ui/src" "vyshnia-ui-src"
                            #:recursive? #t
                            #:select? (lambda (file stat)
                                        (string-suffix? "vy_cp437.inc" file))))))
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
                  (invoke fpc "-Sg" "-dx86_64" "-dNODEBUG" "-dNOGDB" "-dWSM_GUIX"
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
