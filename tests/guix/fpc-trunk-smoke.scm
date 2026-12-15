;; SPDX-License-Identifier: LicenseRef-Volnist
;;
;; Build and execute the Vyshnia M0 self-test inside a Guix derivation.
;; Running the compiler's output directly on a non-Guix CI host can select
;; the host linker and the Guix runtime loader at the same time. This test
;; keeps both compilation and execution inside the same pinned input closure.
(define-module (tests guix fpc-trunk-smoke)
  #:use-module (guix packages)
  #:use-module (guix gexp)
  #:use-module (guix build-system trivial)
  #:use-module (wsm packages fpc-trunk)
  #:export (fpc-trunk-vyshnia-m0-smoke))

(define-public fpc-trunk-vyshnia-m0-smoke
  (package
    (name "fpc-trunk-vyshnia-m0-smoke")
    (version "1")
    (source (local-file "../../ui/src" "vyshnia-m0-src" #:recursive? #t))
    (build-system trivial-build-system)
    (inputs (list fpc-trunk))
    (arguments
     (list
      #:modules '((guix build utils))
      #:builder
      #~(begin
          (use-modules (guix build utils))
          (let* ((output (assoc-ref %outputs "out"))
                 (source (assoc-ref %build-inputs "source"))
                 (fpc-root (assoc-ref %build-inputs "fpc-trunk"))
                 (fpc (string-append fpc-root "/bin/fpc"))
                 (work (getcwd))
                 (units (string-append work "/units"))
                 (binary (string-append work "/vyshnia-m0")))
            (mkdir-p units)
            (chdir source)
            (invoke fpc "-Mobjfpc" "-Sh" "-O2" "-vewn"
                    (string-append "-FU" units)
                    (string-append "-FE" work)
                    "-Fu." "-Fi."
                    (string-append "-o" binary)
                    "vyshnia_m0.lpr")
            (invoke binary "--selftest")
            (mkdir-p (string-append output "/bin"))
            (install-file binary (string-append output "/bin"))
            (call-with-output-file (string-append output "/fpc-store-path.txt")
              (lambda (port)
                (display fpc-root port)
                (newline port)))
            (call-with-output-file (string-append output "/selftest.txt")
              (lambda (port)
                (display "vyshnia-m0 --selftest: PASS" port)
                (newline port)))
            #t))))
    (synopsis "FPC trunk isolated compiler and self-test witness")
    (description
     "Compile and run the Vyshnia M0 self-test in the exact Guix build environment.")
    (home-page "https://github.com/juv4uk/wsm-desktop")
    (license (package-license fpc-trunk))))
