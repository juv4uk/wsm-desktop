;; SPDX-License-Identifier: LicenseRef-Volnist
;;
;; Обгортка: пакет оболонки живе в каналі WSM, модуль (wsm packages vyshnia).
;;   guix build -L . -f ui/guix/vyshnia.scm
;; Те саме без файлу: guix build -L . -e '(@ (wsm packages vyshnia) vyshnia-m0)'

(use-modules (wsm packages vyshnia))

vyshnia-m0
