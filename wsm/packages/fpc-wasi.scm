;; SPDX-License-Identifier: LicenseRef-Volnist
;;
;; FPC with the WASI target, for Guix.
;;
;; Why this exists: GNU Guix ships fpc 3.2.2, and 3.2.2 has no WASI backend at
;; all - neither `wasip1' nor the old `wasi'. The target arrived in 3.3.1.
;; Without this package no Pascal line in the ecosystem can honestly claim a
;; reproducible WASI build: the only alternative is a downloaded snapshot that
;; no channel pins.
;;
;; The shape follows the FreeBSD ports recipe (lang/fpc-devel +
;; lang/fpc-wasip1-devel), which is the only public, reproducible path found:
;;
;;   1. build the NATIVE 3.3.1 compiler, bootstrapped by 3.2.2;
;;   2. use that native 3.3.1 as the driver for `crossall' and `crossinstall'
;;      with CPU_TARGET=wasm32 OS_TARGET=wasip1;
;;   3. keep ppcrosswasm32 and the wasm32-wasip1 units.
;;
;; 3.2.2 must NOT drive the cross build directly: it has no wasip1 RTL and the
;; recipe says so explicitly.
;;
;; Provenance of the digest, stated because it was not computed here: the
;; hex acc81b5153f5759d247b7f079c24cfc87865a70f7498d98af72ebc67fad0b3f6 was
;; converted to nix-base32 by tools/hex_to_nix_base32.py, not by hand. The
;; sha256 below is the one published in the FreeBSD ports distinfo for the
;; wasip1 source archive, reported in ecosystem#75 on 2026-11-29. This sandbox
;; cannot reach gitlab.com, so the digest was not re-derived from the bytes.
;; If the URL and the digest disagree, the fetch fails loudly - which is the
;; correct outcome, and better than shipping a package that looks pinned.

(define-module (wsm packages fpc-wasi)
  #:use-module (guix packages)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module (guix build-system gnu)
  #:use-module (gnu packages)
  #:use-module (gnu packages base)
  #:use-module (gnu packages pascal)
  #:use-module (gnu packages maths)
  #:use-module (gnu packages ncurses)
  #:use-module (gnu packages compression)
  #:use-module (ice-9 match)
  #:export (fpc-wasip1))

(define %fpc-wasi-commit "6b9f45334fc8dee59286ae778c693e36d7cb8271")

(define-public fpc-wasip1
  (package
    (name "fpc-wasip1")
    (version "3.3.1")
    (source
     (origin
       (method url-fetch)
       (uri (string-append
             "https://gitlab.com/freepascal.org/fpc/source/-/archive/"
             %fpc-wasi-commit "/source-" %fpc-wasi-commit ".tar.gz"))
       (sha256
        (base32 "1xmks3x6gg1fyy5dk63l1yknay68rwj9q1vzgcj9sxgmad8ipj5c"))
       (snippet
        ;; The tarball ships prebuilt binaries under install/; a source package
        ;; must not carry them into the store.
        '(begin (delete-file-recursively "install") #t)))))
    (build-system gnu-build-system)
    (arguments
     (list
      #:tests? #f
      #:make-flags
      #~(list "PP=" #$(file-append fpc "/bin/fpc")
              "BINUTILSPREFIX="
              ;; The bootstrap compiler is old; -O- keeps its output compatible.
              "OPT=-O-")
      #:phases
      #~(modify-phases %standard-phases
          (delete 'configure)
          (replace 'build
            (lambda* (#:key make-flags #:allow-other-keys)
              ;; 1. native 3.3.1, bootstrapped by 3.2.2
              (apply invoke "make" "all" make-flags)
              ;; 2. the wasm32-wasip1 units, driven by the compiler just built
              (apply invoke "make" "crossall"
                     "OS_TARGET=wasip1" "CPU_TARGET=wasm32"
                     (string-append "PP=" (getcwd) "/compiler/ppcx64")
                     make-flags)))
          (replace 'install
            (lambda* (#:key outputs make-flags #:allow-other-keys)
              (let ((out (assoc-ref outputs "out")))
                (apply invoke "make" "crossinstall"
                       (string-append "INSTALL_PREFIX=" out)
                       "OS_TARGET=wasip1" "CPU_TARGET=wasm32"
                       (string-append "PP=" (getcwd) "/compiler/ppcx64")
                       make-flags)
                ;; A stable name in bin/ saves every Makefile from hardcoding a
                ;; version directory that changes with each FPC release.
                (let ((compiler (string-append out "/lib/fpc/" #$version
                                               "/ppcrosswasm32")))
                  ;; INSTALL_BASEDIR takes the version from the driver compiler, not
                  ;; from PACKAGE_VERSION.  The driver here is the freshly built
                  ;; 3.3.1, so this path is right - but if it ever stops being right
                  ;; the symlink would dangle and nothing would say so.  Fail here.
                  (unless (file-exists? compiler)
                    (error "crossinstall did not install" compiler))
                  (mkdir-p (string-append out "/bin"))
                  (symlink compiler (string-append out "/bin/ppcrosswasm32"))
                  ;; No target in the FPC tree writes an fpc.cfg: samplecfg is
                  ;; installed only when CROSSINSTALL is unset, and it is never run.
                  ;; Without -Fu lines the compiler cannot find `system' even though
                  ;; the units are in the store, and the failure surfaces as
                  ;; "Fatal: Can't find unit system" in a user's project.
                  ;;
                  ;; PPC_CONFIG_PATH is the one location a relocated compiler reads
                  ;; without being asked: it is honoured ahead of the compiled-in
                  ;; defaults and needs no wrapper script.
                  (let ((cfg (string-append out "/etc/fpc.cfg"))
                        (units (string-append out "/lib/fpc/" #$version
                                              "/units/wasm32-wasip1")))
                    (unless (file-exists? units)
                      (error "crossinstall produced no wasm32-wasip1 units"))
                    (mkdir-p (string-append out "/etc"))
                    (call-with-output-file cfg
                      (lambda (port)
                        (format port "# Written by the fpc-wasip1 package.~%")
                        (format port "-Fu~a~%-Fu~a/*~%" units units))))))))))
    (native-inputs (list fpc))
    (inputs (list expat ncurses zlib))
    (supported-systems '("x86_64-linux"))
    (home-page "https://www.freepascal.org")
    (synopsis "Free Pascal cross compiler for wasm32-wasip1")
    (description
     "A Free Pascal build that carries the WebAssembly System Interface Preview 1
target.  GNU Guix ships fpc 3.2.2, which has no WASI backend, so a Pascal project
cannot declare a reproducible WASI build without this package.  It provides
@command{ppcrosswasm32} and the wasm32-wasip1 units; invoke it with
@option{-Twasip1 -Pwasm32}.")
    (license license:gpl2+)))
