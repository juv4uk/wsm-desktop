;; SPDX-License-Identifier: LicenseRef-VOLNOSTI
;;
;; WSM channel set: the official Guix channel plus this repository as a channel.
;;
;; Нав╕що: доти вс╕ зб╕рки використовують `-L "$PWD"`, тобто дерево джерел
;; п╕дклада╓ться вручну. Це працю╓ для зб╕рки з репозитор╕ю, але не ╓ каналом:
;; сторонн╕й користувач не може зробити `guix pull` ╕ отримати (wsm packages wsm).
;;
;; СТАН: канал ще не автентиф╕кований. У .guix-channel нема╓ introduction, а
;; без п╕дписаного introduction-ком╕ту, .guix-authorizations ╕ публ╕чного .key на main
;; Guix в╕дмовиться приймати цей канал без --disable-authentication.
;;
;; Тому цей файл - не "готовий канал", а точне м╕сце, де видно р╕зницю:
;;
;;   guix time-machine -C channels/wsm.scm -- describe      ; в╕дмова: не автентиф╕ковано
;;   guix time-machine -C channels/wsm.scm --disable-authentication -- describe
;;
;; Друга команда працю╓ вже сьогодн╕ й саме тому нею не користуються для
;; рел╕зних зб╕рок: вона вимика╓ р╕вно ту перев╕рку, яку про╓кт об╕ця╓.
;;
;; П╕сля trust bootstrap цей файл ста╓ звичайним каналом без жодних прапорц╕в.
;;
;; Формат той самий, що у channels.lock.scm: один вираз (list ...) без
;; use-modules. Guix оц╕ню╓ channel-файли в контекст╕, де
;; make-channel-introduction ╕ openpgp-fingerprint уже доступн╕, а структурний
;; чекер оч╕ку╓ р╕вно одну форму.

(list
 ;; Оф╕ц╕йний Guix - з тим самим introduction, що й у channels.lock.scm.
 (channel
  (name 'guix)
  (url "https://git.guix.gnu.org/guix.git")
  (branch #f)
  (introduction
   (make-channel-introduction
    "9edb3f66fd807b096b48283debdcddccfea34bad"
    (openpgp-fingerprint
     "BBB0 2DDF 2CEA F6A8 0D1D  E643 A2A0 6DF2 A33A 54FA"))))

 ;; WSM - без introduction, доки трива╓ bootstrap.
 (channel
  (name 'wsm)
  (url "https://github.com/juv4uk/wsm-desktop")
  (branch "main")))
