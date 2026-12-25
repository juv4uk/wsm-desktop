; SPDX-License-Identifier: LicenseRef-VOLNOSTI
;
; Каталог Plasma 6.5.5 - згенеровано з pinned Guix, НЕ вигадано.
;
; Джерело: gnu/packages/kde-plasma.scm на коміті
;   4e5195be20d9b124df8a8bb69213412236e4668e
;   (guix-mirror/guix на GitHub, бо git.savannah.gnu.org недоступний).
;
; Що це: 65 визначень пакетів і 147 ребер залежностей, витягнутих із полів
; (inputs (list ...)) та (propagated-inputs (list ...)).
;
; Межа: ребра ведуть лише до пакетів, що теж визначені в цьому файлі.
; Залежності на Qt, KF6 та інші модулі Guix сюди не входять - вони в
; інших файлах. Тобто це НЕ повне замикання, а внутрішній граф Plasma.

(визначити каталог
  (сполучити
    (пакет aurorae (6 5 5) (kdecoration))
    (пакет bluedevil (6 5 5) (libplasma))
    (пакет breeze (6 5 5) (kdecoration))
    (пакет breeze-gtk (6 5 5) (breeze))
    (пакет calindori (6 5 5) ())
    (пакет discover (6 5 5) ())
    (пакет flatpak-kcm (6 5 5) ())
    (пакет kactivitymanagerd (6 5 5) ())
    (пакет kde-cli-tools (6 5 5) (plasma-activities plasma-workspace))
    (пакет kde-gtk-config (6 5 5) (kdecoration))
    (пакет kdecoration (6 5 5) ())
    (пакет kdeplasma-addons (6 5 5) (libplasma plasma5support))
    (пакет kgamma (6 5 5) ())
    (пакет kglobalacceld (6 5 5) ())
    (пакет kinfocenter (6 5 5) (libplasma system-settings))
    (пакет klassy (6 5 5) (kdecoration))
    (пакет kmenuedit (6 5 5) ())
    (пакет knighttime (6 5 5) ())
    (пакет koi (6 5 5) (kde-cli-tools plasma-workspace))
    (пакет kpipewire (6 5 5) ())
    (пакет krdp (6 5 5) (kpipewire))
    (пакет kscreen (6 5 5) (layer-shell-qt libkscreen libplasma))
    (пакет kscreenlocker (6 5 5) (layer-shell-qt libkscreen libplasma))
    (пакет ksshaskpass (6 5 5) ())
    (пакет ksystemstats (6 5 5) (libksysguard))
    (пакет kwallet-pam (6 5 5) ())
    (пакет kwin (6 5 5) (aurorae breeze kdecoration kglobalacceld knighttime kpipewire kscreenlocker libplasma plasma-activities))
    (пакет kwrited (6 5 5) ())
    (пакет layer-shell-qt (6 5 5) ())
    (пакет libkscreen (6 5 5) ())
    (пакет libksysguard (6 5 5) ())
    (пакет libplasma (6 5 5) (plasma-activities))
    (пакет milou (6 5 5) (libplasma))
    (пакет ocean-sound-theme (6 5 5) ())
    (пакет oxygen-sounds (6 5 5) ())
    (пакет plasma (6 5 5) (aurorae bluedevil breeze breeze-gtk discover flatpak-kcm kactivitymanagerd kde-cli-tools kde-gtk-config kdeplasma-addons kglobalacceld kinfocenter kmenuedit knighttime krdp kscreen kscreenlocker ksshaskpass ksystemstats kwallet-pam kwin layer-shell-qt libkscreen libksysguard milou ocean-sound-theme oxygen-sounds plasma-browser-integration plasma-desktop plasma-disks plasma-firewall plasma-integration plasma-nm plasma-pa plasma-systemmonitor plasma-thunderbolt plasma-vault plasma-welcome plasma-workspace plasma-workspace-wallpapers plasma5support polkit-kde-agent powerdevil qqc2-breeze-style system-settings xdg-desktop-portal-kde))
    (пакет plasma-activities (6 5 5) ())
    (пакет plasma-activities-stats (6 5 5) (plasma-activities))
    (пакет plasma-browser-integration (6 5 5) (plasma-activities plasma-workspace))
    (пакет plasma-desktop (6 5 5) (breeze kpipewire kscreenlocker kwin layer-shell-qt libkscreen libksysguard libplasma plasma-activities plasma-activities-stats plasma-workspace plasma5support))
    (пакет plasma-disks (6 5 5) ())
    (пакет plasma-firewall (6 5 5) ())
    (пакет plasma-integration (6 5 5) (breeze xdg-desktop-portal-kde))
    (пакет plasma-mobile (6 5 5) (kpipewire kwin layer-shell-qt libkscreen libplasma plasma-activities plasma-workspace))
    (пакет plasma-mobile-sounds (6 5 5) ())
    (пакет plasma-nano (6 5 5) (libplasma))
    (пакет plasma-nm (6 5 5) (libplasma))
    (пакет plasma-pa (6 5 5) (libplasma))
    (пакет plasma-pass (6 5 5) (plasma5support))
    (пакет plasma-phonebook (6 5 5) ())
    (пакет plasma-systemmonitor (6 5 5) (ksystemstats libksysguard))
    (пакет plasma-thunderbolt (6 5 5) ())
    (пакет plasma-vault (6 5 5) (libksysguard libplasma plasma-activities))
    (пакет plasma-welcome (6 5 5) (libplasma))
    (пакет plasma-workspace (6 5 5) (breeze kglobalacceld knighttime kpipewire kscreen kscreenlocker kwin layer-shell-qt libkscreen libksysguard libplasma plasma-activities plasma-activities-stats plasma-nm plasma-pa plasma-workspace-wallpapers plasma5support))
    (пакет plasma-workspace-wallpapers (6 5 5) ())
    (пакет plasma5support (6 5 5) (libksysguard plasma-activities))
    (пакет polkit-kde-agent (6 5 5) ())
    (пакет powerdevil (6 5 5) (kscreen layer-shell-qt libkscreen libplasma plasma-activities plasma-workspace))
    (пакет print-manager (6 5 5) (libplasma))
    (пакет qqc2-breeze-style (6 5 5) ())
    (пакет spectacle (6 5 5) (kpipewire layer-shell-qt))
    (пакет system-settings (6 5 5) (plasma-activities plasma-activities-stats plasma-workspace))
    (пакет wacomtablet (6 5 5) (libplasma plasma5support))
    (пакет xdg-desktop-portal-kde (6 5 5) (libplasma))
    ()))
