;; SPDX-License-Identifier: LicenseRef-Volnist
;;
;; Cuirass custom job for the WSM Minimal Live ISO.
;; Module path: ci/cuirass/images.scm -> (ci cuirass images).
;;
;; The public image-job API is pinned by channels.lock.scm. This callback
;; lowers the ISO derivation; it does not build the ISO, register a jobset,
;; authenticate the remote WSM channel, or prove BIOS/UEFI boot.

(define-module (ci cuirass images)
  #:use-module ((gnu ci) #:select (arguments->systems image->job))
  #:use-module ((gnu system image) #:select (image-with-os iso9660-image))
  #:use-module (ice-9 ftw)
  #:use-module (srfi srfi-1)
  #:export (cuirass-jobs))

;; First release target is the owner's H170 x86_64 platform only.
(define %wsm-image-system "x86_64-linux")

(define (load-live-minimal)
  "Load the release OS profile from the checked-out WSM channel."
  (let ((profile (search-path %load-path "systems/live-minimal.scm")))
    (unless profile
      (error "Cuirass could not find systems/live-minimal.scm in WSM channel"))
    (primitive-load profile)))

(define (cuirass-jobs store arguments)
  "Return the pinned Cuirass ISO derivation job for the supported release system."
  (let* ((systems (filter (lambda (system)
                            (string=? system %wsm-image-system))
                          (arguments->systems arguments)))
         (os (load-live-minimal))
         (image (image-with-os iso9660-image os)))
    (unless (pair? systems)
      (error "Cuirass request does not include the WSM image system"
             %wsm-image-system))
    (map (lambda (system)
           (image->job store image
                       #:name "wsm-live-minimal-image"
                       #:system system))
         systems)))
