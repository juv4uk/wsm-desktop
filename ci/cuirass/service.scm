;; SPDX-License-Identifier: LicenseRef-Volnist
;;
;; Guix System service fragment for a separate Cuirass build host.
;; Evaluate from the root of the WSM checkout: pinned local-file resolves
;; relative paths from the process working directory.

(use-modules (gnu services)
             (gnu services cuirass)
             (guix gexp))

(define %wsm-cuirass-specs-file
  (local-file "ci/cuirass/specs.scm" "wsm-cuirass-specs.scm"))

(define %wsm-cuirass-specs
  #~(load #$%wsm-cuirass-specs-file))

(define wsm-cuirass-service
  (service cuirass-service-type
           (cuirass-configuration
            ;; Keep the UI on loopback; it has no built-in authentication.
            (host "localhost")
            (port 8081)
            (fallback? #t)
            (specifications %wsm-cuirass-specs))))
