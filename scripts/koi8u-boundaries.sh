#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Меж╕ KOI8-U: одне м╕сце, де записано, як╕ файли НЕ перекодовуються.
# Джерело ╕стини - docs/encoding/ENCODING-STANDARD.md: KOI8-U перший виб╕р,
# UTF-8 - останн╕й вар╕ант, коли символу нема╓ в KOI8-U або зовн╕шн╕й формат
# прямо вимага╓ UTF-8. Цей список - саме друга причина.
#
# Використовують: scripts/koi8u-convert.sh (що перекодовувати) ╕
# scripts/check-koi8u-push.sh (що не судити). Тримайте його одним.
koi8u_boundary_path() {
  case "$1" in
    .github/*|*.json|*.yml|*.yaml) return 0 ;;
    LICENSE*|LICENSES/*) return 0 ;;
    scripts/koi8u-convert.sh) return 0 ;;
    tools/pascal/wsm_pascal_ua*.pas) return 0 ;;
    tools/pascal/wsm_latynka.pas|tools/pascal/latunka*.pas) return 0 ;;
    tools/pascal/wsm_gen_uk_ide.pas) return 0 ;;
    tools/pascal/wsm_fpc_diagnostics_selftest.pas) return 0 ;;
    ui/fonts/studies/*) return 0 ;;
    tools/pascal/kistochka/compat/codegen/kernel_for_global_counter.pas) return 0 ;;
    tools/pascal/kistochka/compat/codegen/kernel_shortstring_copy.pas) return 0 ;;
  esac
  return 1
}
