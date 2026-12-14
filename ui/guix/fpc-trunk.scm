;; SPDX-License-Identifier: LicenseRef-Volnist
;;
;; Обгортка: компілятор для «Вишні» живе в каналі WSM, модуль (wsm packages vyshnia),
;; змінна fpc-trunk-vyshnia.
;;   guix build -L . -f ui/guix/fpc-trunk.scm

(use-modules (wsm packages vyshnia))

fpc-trunk-vyshnia
