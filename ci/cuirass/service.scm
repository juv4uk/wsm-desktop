;; SPDX-License-Identifier: LicenseRef-Volnist
;;
;; Guix System service fragment for a separate Cuirass build host.
;; Evaluate from the root of the WSM checkout: pinned local-file resolves
;; relative paths from the process working directory.

(use-modules (gnu services)
             (gnu services cuirass)
             (gnu packages ci)
             (gnu packages package-management)
             (guix gexp))

(define %wsm-cuirass-specs-file
  (local-file "ci/cuirass/specs.scm" "wsm-cuirass-specs.scm"))

;; Cuirass owns (cuirass specification), while Guix owns (guix channels).
;; Both are added explicitly to the G-expression load path: loading the
;; external specs file must not depend on whichever modules the host happened
;; to import before loading this fragment.
(define %wsm-cuirass-specs
  (with-extensions (list cuirass guix)
    #~(load #$%wsm-cuirass-specs-file)))

(define wsm-cuirass-service
  (service cuirass-service-type
           (cuirass-configuration
            ;; Keep the UI on loopback; it has no built-in authentication.
            (host "localhost")
            (port 8081)
            (fallback? #t)
            (specifications %wsm-cuirass-specs))))
