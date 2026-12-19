;; SPDX-License-Identifier: LicenseRef-VOLNOSTI
;;
;; WSM Desktop - користувацьке середовище.
;;
;; СТАТУС: не з╕брано й не перев╕рено (у середовищ╕ написання нема╓ Guix).
;;
;; Нав╕що окремий home-конф╕г, якщо ╓ system-конф╕г:
;;
;; Звук у Guix - це per-user служба, а не системна. PipeWire запуска╓ться в
;; сеанс╕ користувача, ╕ саме там живе WirePlumber. Спроба зробити це системною
;; службою да╓ два звуков╕ стеки, як╕ борються за одне пристр╕й.
;;
;; Чому PipeWire, а не PulseAudio:
;;
;; У Plasma 6 аплет гучност╕ й розд╕л "Звук" розмовляють PulseAudio-протоколом -
;; ╖м байдуже, хто саме його обслугову╓. Але запис екрана (KWin) бере звук ╕з
;; PipeWire-джерел, яких у старого демона нема╓, а Bluetooth-ауд╕о живе в
;; WirePlumber. Тому PipeWire з ув╕мкненою емуляц╕╓ю PulseAudio - це ╓диний
;; вар╕ант, де працю╓ все: ╕ аплет, ╕ старий софт, ╕ запис екрана.
;;
;; enable-pulseaudio? лиша╓мо #t (типове): без нього половина програм не побачить
;; звукового сервера взагал╕.

(use-modules (gnu home)
             (gnu home services)
             (gnu home services desktop)
             (gnu home services sound)
             (gnu services)
             (gnu packages)
             (guix gexp))

(define %wsm-home-packages
  (specifications->packages
   (list
    ;; Те, без чого робочий ст╕л незручний, але що не ╓ системним:
    "pavucontrol"        ; м╕кшер: без нього не видно, хто говорить у динам╕к
    "xdg-utils"          ; в╕дкрити файл/посилання типовою програмою
    "xdg-desktop-portal"
    "xdg-desktop-portal-gtk")))

(home-environment
 (packages %wsm-home-packages)

 (services
  (list
   ;; dbus потр╕бен PipeWire ╕ б╕льшост╕ десктопних програм.
   (service home-dbus-service-type)

   ;; PipeWire + WirePlumber + pipewire-pulse.
   ;; Служба старту╓ при вход╕, а не при завантаженн╕: звук - це сеанс.
   (service home-pipewire-service-type))))
