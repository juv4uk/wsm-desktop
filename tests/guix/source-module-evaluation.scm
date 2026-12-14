;; SPDX-License-Identifier: LicenseRef-Volnist
;;
;; Source-tree Guix API/evaluation compatibility check against the exact
;; official Guix lock. This does not exercise WSM channel lookup/authentication.
;; The latter requires the owner's signed introduction and a dedicated lock.
;;
;; Every module under wsm/ must be loaded here: this file is the only place
;; where source modules are evaluated by Guix for real, so a module missing
;; from this list is a module nobody has checked.
;; scripts/check_scheme_module_coverage.py enforces that rule.
(use-modules (guix licenses)
             (gnu system)
             (guix packages)
             (guix store)
             (guix gexp)
             (gnu services)
             (gnu services cuirass)
             (gnu packages ci)
             (gnu packages package-management)
             ((ci cuirass images) #:select (cuirass-jobs))
             (gnu packages linux)
             (gnu packages pascal)
             (wsm licenses)
             (wsm systems performance)
             (wsm packages wsm)
             (wsm packages linux-libre)
             (wsm packages fpc-tools)
             (wsm packages fpc-wasi)
             (wsm packages fpc-trunk)
             (wsm packages vyshnia)
             (wsm systems vyshnia))

(unless (and (list? %wsm-performance-services)
             (pair? %wsm-performance-services))
  (error "WSM performance module exported no service definitions"))

;; The channel's own package module: until it is loaded here it was never
;; evaluated, and its header said so ("не зібрано й не перевірено").
(unless (package? wsm-tools)
  (error "WSM package module did not export a package record for wsm-tools"))

;; Нативний FPC 3.3.1, яким збирається образ, і «Вишня»: оболонка під ВОЛЬНІСТЬ,
;; чужий компілятор і IDE ні (ліцензію компілятора успадковано від upstream fpc).
(unless (and (package? fpc-trunk)
             (string=? (package-name fpc-trunk) "fpc-trunk")
             (eq? (package-license fpc-trunk) (package-license fpc))
             (package? vyshnia-m0)
             (eq? (package-license vyshnia-m0) wsm-license)
             (package? vyshnia-fp)
             (not (eq? (package-license vyshnia-fp) wsm-license))
             (operating-system? vyshnia-os))
  (error "FPC trunk and Vyshnia channel modules did not export the expected packages and system"))

;; Check the exact owner-supplied license metadata, without substituting a category.
(unless (and (license? wsm-license)
             (string=? (license-name wsm-license) "ВОЛЬНІСТЬ")
             (string=? (license-uri wsm-license) "file://LICENSE")
             (string=? (license-comment wsm-license)
                       "LicenseRef-Volnist; власна ліцензія WSM Desktop.")
             (eq? (package-license wsm-tools) wsm-license))
  (error "WSM Guix license metadata does not preserve LicenseRef-Volnist"))

;; Evaluate the ordinary live profile as well as the standalone channel module.
(primitive-load "systems/live-iso.scm")
(unless (and (package? wsm-live-tools)
             (eq? (package-license wsm-live-tools) wsm-license))
  (error "Live ISO package does not preserve LicenseRef-Volnist"))

;; H170 Free overlay: preserve upstream kernel metadata and append exactly one patch.
(unless (and (package? linux-libre-h170)
             (string=? (package-name linux-libre-h170) "linux-libre-h170")
             (string=? (package-version linux-libre-h170)
                       (package-version linux-libre))
             (equal? (package-license linux-libre-h170)
                     (package-license linux-libre)))
  (error "H170 kernel overlay diverges from the pinned linux-libre package"))

(let ((base-patches (origin-patches (package-source linux-libre)))
      (h170-patches (origin-patches (package-source linux-libre-h170))))
  (unless (= (length h170-patches) (+ (length base-patches) 1))
    (error "H170 kernel overlay must append exactly one patch to linux-libre")))

;; Exercise the actual Cuirass custom callback. This lowers a derivation only;
;; it does not execute the ISO build or register a jobset.
(with-store store
  (let* ((jobs (cuirass-jobs store '((systems . ("x86_64-linux")))))
         (job (and (pair? jobs) (car jobs)))
         (name (and job (assoc-ref job #:job-name)))
         (drv (and job (assoc-ref job #:derivation))))
    (unless (and (= (length jobs) 1)
                 (equal? name "wsm-live-minimal-image.x86_64-linux")
                 (string? drv)
                 (> (string-length drv) 0))
      (error "Cuirass custom job did not produce the expected ISO derivation"
             jobs))))

;; Evaluate the host fragment from the repository root. This checks the
;; pinned service record but does not start PostgreSQL or Cuirass.
(primitive-load "ci/cuirass/service.scm")
(unless (and (service? wsm-cuirass-service)
             (cuirass-configuration?
              (service-value wsm-cuirass-service)))
  (error "WSM Cuirass service fragment did not construct a pinned service"))

;; The service must hold its specifications as a G-expression. The public
;; with-extensions contract is checked statically in test_cuirass_specs.py;
;; Guix 4.5195be does not export a public accessor for a G-expression's
;; extension list, so do not reach into its private record fields here.
(unless (gexp? %wsm-cuirass-specs)
  (error "WSM Cuirass specs are not represented by a G-expression"))

(display "WSM-SOURCE-MODULE-EVAL-OK ")
(display (length %wsm-performance-services))
(display " services, channel package: ")
(display (package-name wsm-tools))
(display " ")
(display (package-version wsm-tools))
(newline)
