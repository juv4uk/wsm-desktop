;; SPDX-License-Identifier: LicenseRef-Volnist
;;
;; Free Pascal 3.3.1 with the wasm32-wasip1 cross-compiler.
;;
;; Build with:  guix build -f tools/guix/fpc-wasip1.scm
;; Evaluate:    guix build -f tools/guix/fpc-wasip1.scm --dry-run
;;
;; Why this file exists
;; --------------------
;; Two repositories in this ecosystem want to compile Free Pascal to
;; wasm32-wasip1: wsm-desktop (six readers, issue #863) and wsm-lazarus (the SENS
;; implementation). Both are blocked by one fact: Guix packages FPC 3.2.2, which has
;; no wasip1 target at all. The target exists in 3.3.1.
;;
;; What was verified, and how
;; --------------------------
;;   * The published snapshot `fpc-3.3.1.wasm32-wasip1` is NOT usable here: its
;;     mtime changes between listings taken the same day, and the README inside names
;;     a tree that was "ahead of origin/main by 1 commit". The commit it names
;;     (11fa6d51...) returns 404 from GitLab while a control commit returns 200, so
;;     the snapshot corresponds to no public commit and cannot be reproduced.
;;   * The 3.3.1 tag is a commit from 2018-08-18 and contains neither wasm32 nor wasi,
;;     so "build from the tag" is not the same as "build a compiler with the target".
;;   * The pin below was checked at that commit through the GitHub mirror
;;     (gitlab.com is refused by this environment's egress policy):
;;       - rtl/wasip1/ exists
;;       - compiler/systems/i_wasi.pas and t_wasi.pas exist
;;       - MAKEFILETARGETS contains wasm32-wasip1, wasm32-wasip1threads, wasm32-wasip2
;;       - Makefile says PACKAGE_VERSION=3.3.1 and REQUIREDVERSION=3.2.2
;;     That last line is why the bootstrap below is not a guess: building 3.3.1 with
;;     a 3.2.2 compiler is upstream's own stated requirement.
;;
;; What this file does NOT claim
;; -----------------------------
;; It has never been built. There is no Guix and no FPC in the environment where it
;; was written, so the phases below are derived from the Makefile and from the
;; FreeBSD port `lang/fpc-wasip1-devel`, not from a run.
;;
;; One thing the Makefile does not enforce, and this recipe therefore says out loud:
;; the bootstrap version check is wrapped in `ifndef CROSSCOMPILE`, so a wrong native
;; compiler passes silently and fails much later inside compiler/pp.pas. The pin below
;; is checked; the bootstrap version is not, by upstream's own design.
;;
;; The hash is a placeholder on purpose. Inventing one would make the package look
;; finished and fail at the first fetch with a message nobody can act on.

(use-modules (guix packages)
             (guix gexp)
             (guix git-download)
             (guix build-system gnu)
             (gnu packages pascal)
             (gnu packages commencement)
             (srfi srfi-1)
             (srfi srfi-13)
             (wsm licenses))

(define %fpc-source-revision
  ;; HEAD of fpc/FPCSource main on 2026-11-29, verified to contain the WASI target.
  ;; Re-pinning means re-checking that rtl/wasip1 and MAKEFILETARGETS still carry
  ;; wasm32-wasip1 at the new commit - the presence of the target is the whole point.
  "526324253153")

(define-public fpc-wasip1
  (package
    (name "fpc-wasip1")
    (version "3.3.1")
    (source (origin
              (method git-fetch)
              (uri (git-reference
                    (url "https://github.com/fpc/FPCSource.git")
                    (commit %fpc-source-revision)))
              (file-name (git-file-name name version))
              ;; PLACEHOLDER. Obtain with:
              ;;   guix hash --exclude-vcs --serializer=nar <checkout>
              ;; A wrong hash fails the build at fetch time, which is the correct
              ;; place to fail - but it must be filled before anyone tries.
              (sha256 (base32 "0000000000000000000000000000000000000000000000000000"))))
    (build-system gnu-build-system)
    (arguments
     (list
      ;; Only the cross-compiler is wanted. The native compiler is already a
      ;; dependency, and installing a second one would put two `fpc` binaries in the
      ;; profile, with the wrong one winning depending on PATH order.
      #:tests? #f
      #:make-flags
      #~(list "PP=fpc"
              "CPU_TARGET=wasm32"
              "OS_TARGET=wasip1"
              ;; FPC's own internal linker is used; no binutils prefix.
              "BINUTILSPREFIX="
              ;; -O- is what the FPC wiki uses for cross builds: the cross compiler is
              ;; built to be run, not to be fast, and optimisation here has produced
              ;; miscompiles in the past.
              "OPT=-O-"
              (string-append "INSTALL_PREFIX=" #$output))
      #:phases
      #~(modify-phases %standard-phases
          (delete 'configure)
          (delete 'check)
          ;; The bootstrap compiler comes from the native fpc package, so `make`
          ;; must be told where to find it rather than searching PATH.
          (replace 'build
            (lambda* (#:key inputs #:allow-other-keys)
              (let ((native (assoc-ref inputs "fpc")))
                (invoke "make" "crossall"
                        (string-append "PP=" native "/bin/fpc")))))
          (replace 'install
            (lambda* (#:key make-flags #:allow-other-keys)
              (apply invoke "make" "crossinstall" make-flags)
              ;; A cross compiler without its unit path is a compiler that cannot
              ;; find `system`. Fail here rather than let the first user discover it.
              (let ((units (string-append #$output "/lib/fpc/3.3.1/units/wasm32-wasip1")))
                (unless (file-exists? units)
                  (error "crossinstall produced no wasm32-wasip1 units"))
                ;; No target in the tree writes an fpc.cfg: `samplecfg` is installed
                ;; only when CROSSINSTALL is unset, and it is never run. Without a cfg
                ;; the compiler cannot find `system` even though the units are there,
                ;; so it is written here rather than left to the first user.
                (call-with-output-file
                    (string-append #$output "/lib/fpc/3.3.1/fpc.cfg")
                  (lambda (port)
                    (format port "-Fu~a~%-Fu~a~%" units
                            (string-append #$output "/lib/fpc/3.3.1/units/wasm32-wasip1/*"))))))))))
    ;; The native compiler is a build-time tool: it compiles the cross compiler and is
    ;; not needed afterwards. gcc is here because FPC links through it.
    (native-inputs (list fpc `(,gcc "bin")))
    (supported-systems '("x86_64-linux"))
    (synopsis "Free Pascal 3.3.1 cross-compiler for wasm32-wasip1")
    (description
     "A Free Pascal cross-compiler targeting WASI Preview 1, built from a pinned
commit of the FPC source with the 3.2.2 compiler as bootstrap.  It exists because
Guix packages FPC 3.2.2, which has no @code{wasip1} target, while two repositories in
this ecosystem compile Free Pascal to WebAssembly.")
    (home-page "https://www.freepascal.org/")
    (license wsm-license)))

fpc-wasip1
