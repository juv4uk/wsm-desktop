;; SPDX-License-Identifier: LicenseRef-VOLNOSTI
;;
;; FPC with the WASI target, for Guix.
;;
;; GNU Guix ships fpc 3.2.2, and 3.2.2 has no WASI backend at all - neither
;; `wasip1' nor the old `wasi'. The target arrived in 3.3.1. Without this
;; package no Pascal line in the ecosystem can honestly claim a reproducible
;; WASI build: the only alternative is a snapshot no channel pins.
;;
;; Shape, from the FreeBSD ports recipe (lang/fpc-devel + lang/fpc-wasip1-devel):
;;   1. build the NATIVE 3.3.1 compiler, bootstrapped by 3.2.2;
;;   2. use that native 3.3.1 as the driver for `crossall'/`crossinstall'
;;      with CPU_TARGET=wasm32 OS_TARGET=wasip1;
;;   3. keep ppcrosswasm32 and the wasm32-wasip1 units.
;; 3.2.2 must NOT drive the cross build: it has no wasip1 RTL.
;;
;; Digest provenance, stated because it was not computed here: the hex
;; acc81b5153f5759d247b7f079c24cfc87865a70f7498d98af72ebc67fad0b3f6 is the
;; one published in the FreeBSD ports distinfo and reported in ecosystem#75.
;; The Nix-base32 spelling is verified by the native command:
;;   bazar hash nix-base32 acc81b5153f5759d247b7f079c24cfc87865a70f7498d98af72ebc67fad0b3f6
;; CI checks the empty, abc and pinned FPC WASI digest vectors with FPC 3.2.2 and 3.3.1.

(define-module (wsm packages fpc-wasi)
  #:use-module (guix packages)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module (guix build-system gnu)
  #:use-module (wsm licenses)
  #:use-module (gnu packages base)
  #:use-module (gnu packages pascal)
  #:use-module (gnu packages maths)
  #:use-module (gnu packages ncurses)
  #:use-module (gnu packages compression)
  #:use-module (gnu packages xml)
  #:export (fpc-wasip1))

(define %fpc-wasi-commit "6b9f45334fc8dee59286ae778c693e36d7cb8271")

;; The origin is a separate definition on purpose: nested inside the package it
;; was impossible to read, and the first build failed with "missing field
;; initializers" because one paren closed the package before its fields.
(define %fpc-wasi-source
  (origin
    (method url-fetch)
    (uri (string-append
          "https://gitlab.com/freepascal.org/fpc/source/-/archive/"
          %fpc-wasi-commit "/source-" %fpc-wasi-commit ".tar.gz"))
    (sha256
     (base32 "1xmks3x6gg1fyy5dk63l1yknay68rwj9q1vzgcj9sxgmad8ipj5c"))
    (snippet
     #~(begin
         (delete-file-recursively "install")
         #t))))

(define-public fpc-wasip1
  (package
    (name "fpc-wasip1")
    (version "3.3.1")
    (source %fpc-wasi-source)
    (build-system gnu-build-system)
    (arguments
     (list
      #:tests? #f
      #:make-flags
      ;; "PP=" and the path must be ONE element. Written as two list items they
      ;; become `PP=` (empty) plus a store path handed to make as a *goal*, and
      ;; FPC's Makefile then falls back to the 32-bit bootstrap - which is
      ;; exactly the i686 download that failed six builds.
      #~(list (string-append "PP=" #$(file-append fpc "/bin/fpc"))
              "BINUTILSPREFIX="
              "OPT=-O-")
      #:phases
      #~(modify-phases %standard-phases
          (delete 'configure)
          (replace 'build
            (lambda* (#:key make-flags #:allow-other-keys)
              (apply invoke "make" "all" make-flags)
              ;; The cross build must be driven by the compiler just built, not
              ;; by 3.2.2. make-flags carries PP=3.2.2, and a later assignment
              ;; on the command line wins - so the cross PP goes LAST.
              (apply invoke "make" "crossall"
                     "OS_TARGET=wasip1" "CPU_TARGET=wasm32"
                     (append make-flags
                             (list (string-append "PP=" (getcwd)
                                                  "/compiler/ppcx64"))))))
          (replace 'install
            (lambda* (#:key outputs make-flags #:allow-other-keys)
              (let ((out (assoc-ref outputs "out")))
                (apply invoke "make" "crossinstall"
                       (string-append "INSTALL_PREFIX=" out)
                       "OS_TARGET=wasip1" "CPU_TARGET=wasm32"
                       (append make-flags
                               (list (string-append "PP=" (getcwd)
                                                    "/compiler/ppcx64"))))
                ;; INSTALL_BASEDIR takes the version from the driver compiler, not
                ;; from PACKAGE_VERSION.  The driver here is the freshly built 3.3.1,
                ;; so this path is right - but if that ever stops being right the
                ;; symlink would dangle and nothing would say so.  Fail here instead.
                (let ((compiler (string-append out "/lib/fpc/" #$version
                                               "/ppcrosswasm32")))
                  (unless (file-exists? compiler)
                    (error "crossinstall did not install" compiler))
                  (mkdir-p (string-append out "/bin"))
                  (symlink compiler (string-append out "/bin/ppcrosswasm32"))
                  ;; No target in the FPC tree writes an fpc.cfg: samplecfg is
                  ;; installed only when CROSSINSTALL is unset, and it is never run.
                  ;; Without -Fu lines the compiler cannot find `system' even though
                  ;; the units are in the store, and the failure surfaces later as
                  ;; "Fatal: Can't find unit system" in a user's own project.
                  ;;
                  ;; /etc/ rather than lib/fpc/<version>/: a relocated compiler reads
                  ;; PPC_CONFIG_PATH ahead of its compiled-in defaults, and a cfg in
                  ;; the version directory is a path it never looks at.
                  (let ((units (string-append out "/lib/fpc/" #$version
                                              "/units/wasm32-wasip1")))
                    (unless (file-exists? units)
                      (error "crossinstall produced no wasm32-wasip1 units"))
                    (mkdir-p (string-append out "/etc"))
                    (call-with-output-file (string-append out "/etc/fpc.cfg")
                      (lambda (port)
                        (format port "# Written by the fpc-wasip1 package.~%")
                        (format port "-Fu~a~%-Fu~a/*~%" units units)))))))))))
    (native-inputs (list fpc))
    (inputs (list expat ncurses zlib))
    (supported-systems '("x86_64-linux"))
    (home-page "https://www.freepascal.org")
    (synopsis "Free Pascal cross compiler for wasm32-wasip1")
    (description
     "A Free Pascal build that carries the WebAssembly System Interface
Preview 1 target.  GNU Guix ships fpc 3.2.2, which has no WASI backend, so a
Pascal project cannot declare a reproducible WASI build without this package.
It provides @command{ppcrosswasm32} and the wasm32-wasip1 units; invoke it with
@option{-Twasip1 -Pwasm32}.")
    (license wsm-license)))
