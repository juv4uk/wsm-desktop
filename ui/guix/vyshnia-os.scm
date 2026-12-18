;; SPDX-License-Identifier: LicenseRef-VOLNOSTI
;;
;; Обгортка: система ~Вишн╕~ тепер живе в канал╕ WSM, модуль (wsm systems vyshnia).
;; Збирати з коренем каналу в шляху завантаження:
;;   guix system image -L . --image-type=qcow2 ui/guix/vyshnia-os.scm
;; (ui/guix/build-image.sh робить це сам).

(use-modules (wsm systems vyshnia))

vyshnia-os
