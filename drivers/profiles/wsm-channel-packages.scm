;; SPDX-License-Identifier: LicenseRef-VOLNOSTI
;;
;; Пакети каналу WSM, як╕ збирають git-раннери ╕ як╕ мають бути опубл╕кован╕ як
;; substitutes у цьому ж репозитор╕╖ (docs/SUBSTITUTES.md). Збирати так:
;;   guix time-machine -C channels.lock.scm -- build -L . --manifest=drivers/profiles/wsm-channel-packages.scm
;;
;; Лише наше: FPC-╕нструменти, оболонка ~Вишня~ ╕ FPC trunk, на якому вони збираються
;; (без нього кл╕╓нт збирав би комп╕лятор сам). Python-пакет оболонки сюди не входить:
;; Python у систем╕ не потр╕бен, а л╕ценз╕йне питання #367 не закрито.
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
