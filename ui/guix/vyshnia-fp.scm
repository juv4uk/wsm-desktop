;; SPDX-License-Identifier: LicenseRef-Volnist
;;
;; IDE fp (Free Pascal) для «Вишні» (#948, ADR 0012): та сама IDE з тих самих
;; сирців, що й fpc-trunk, але з нашими драйверами Video/Keyboard/Mouse
;; (ui/fp/vyshnia_drv.pas) і мостом меню (ui/fp/vyshnia_menu.pas), підключеними
;; трьома доданими рядками (ui/fp/patch-ide.sh). Екран, клавіші й меню йдуть
;; протоколом ui/src/vy_proto.pas, а не терміналом. Сама IDE і RTL лишаються на
;; своїх ліцензіях (GPL/LGPL з винятком); нашою є лише ця обгортка і модулі ui/fp.
;;
;; Збирання: guix build -f ui/guix/vyshnia-fp.scm
;; Результат: bin/fp-vyshnia (запускається оболонкою, а не з терміналу).

(define-module (vyshnia-fp)
  #:use-module (guix packages)
  #:use-module (guix gexp)
  #:use-module (guix build-system gnu)
  #:use-module (gnu packages commencement)
  #:use-module (fpc-trunk)
  #:use-module ((guix licenses) #:prefix license:)
  #:export (vyshnia-fp))

(define-public vyshnia-fp
  (package
    (name "vyshnia-fp")
    (version "0.1.0")
    (source (package-source fpc-trunk))
    (build-system gnu-build-system)
    (native-inputs
     `(("fpc-trunk" ,fpc-trunk)
       ("gcc-toolchain" ,gcc-toolchain)
       ("vyshnia-fp-src" ,(local-file "../fp" "vyshnia-fp-src" #:recursive? #t))
       ("vyshnia-ui-src" ,(local-file "../src" "vyshnia-ui-src" #:recursive? #t))))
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

vyshnia-fp
