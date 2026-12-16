;; SPDX-License-Identifier: LicenseRef-VOLNOSTI
;;
;; Пакети каналу VOLNOSTI, які збирають git-раннери і які мають бути опубліковані як
;; substitutes у цьому ж репозиторії (docs/SUBSTITUTES.md). Збирати так:
;;   guix time-machine -C channels.lock.scm -- build -L . --manifest=drivers/profiles/wsm-channel-packages.scm
;;
;; Лише наше: FPC-інструменти, оболонка «Вишня» і FPC trunk, на якому вони збираються
;; (без нього клієнт збирав би компілятор сам). Python-пакет оболонки сюди не входить:
;; Python у системі не потрібен, а ліцензійне питання #367 не закрито.
(use-modules (guix packages)
             (wsm packages fpc-trunk)
             (wsm packages fpc-tools)
             (wsm packages vyshnia))

(packages->manifest
 (list fpc-trunk
       wsm-hwcheck-fpc
       wsm-classify-fpc
       wsm-partition-fpc
       wsm-profile-fpc
       wsm-preflight-fpc
       wsm-install-fpc
       vyshnia-m0
       vyshnia-fp))
