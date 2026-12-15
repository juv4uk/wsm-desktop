;; SPDX-License-Identifier: LicenseRef-VOLNOSTI
;;
;; Cuirass specifications for WSM Desktop.
;;
;; STATUS: NOT_REGISTERABLE until the owner completes WSM channel Phase B:
;; signed introduction/history, .guix-authorizations, public keyring and a
;; successful normal "guix git authenticate" consumer check.
;;
;; This specification deliberately contains one custom ISO job only. Do not
;; add a broad (build '(channels wsm)) job or a wsm-tools package job while
;; issue #367's package-license decision is unresolved. Cuirass does not
;; publish substitutes; guix publish is a separate, independently gated service.

;; These constructors are provided by the version-pinned Cuirass and Guix
;; module extensions captured by service.scm's with-extensions expression.
(use-modules (cuirass specification)
             (guix channels))

(define %wsm-guix-channel
  (channel
   (name 'guix)
   (url "https://git.guix.gnu.org/guix.git")
   (branch #f)
   (commit "4e5195be20d9b124df8a8bb69213412236e4668e")
   (introduction
    (make-channel-introduction
     "9edb3f66fd807b096b48283debdcddccfea34bad"
     (openpgp-fingerprint
      "BBB0 2DDF 2CEA F6A8 0D1D  E643 A2A0 6DF2 A33A 54FA")))))

;; Deliberately invalid until the owner-signed Phase B commit is available.
;; Never replace this token with a guessed SHA or use --disable-authentication.
(define %wsm-channel
  (channel
   (name 'wsm)
   (url "https://github.com/juv4uk/wsm-desktop")
   (branch #f)
   (commit "OWNER_SIGNED_WSM_COMMIT_REQUIRED")))

(list
 (specification
  (name 'wsm-live-minimal-image)
  (priority 1)
  (build '(custom (ci cuirass images)))
  (channels (list %wsm-guix-channel %wsm-channel))))
