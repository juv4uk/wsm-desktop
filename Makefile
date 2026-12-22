# SPDX-License-Identifier: LicenseRef-VOLNOSTI

GUIX ?= guix
PRODUCT ?= free
FPC ?= fpc
FPC_COMPILER ?=
FPC_RTL ?=
FPC_SYSTEM_OUT ?= build/fpc-system



.PHONY: fpc-system check-driver-profiles check check-tests-reachable check-ci-policy check-channels check-guix-eval check-compatibility-eval describe-compatibility-lock build-compatibility-system check-docs check-doc-ownership check-regression-register  check-hardware-schema check-validation-protocols check-hardware-providers check-minimal-system check-uefi-preboot-policy check-system vm-system vm-system-serial describe-lock check-locked-system check-profiles check-hygiene  check-makefile check-observation check-profiles-matrix check-state check-syntax check-tui check-licences check-temp-paths check-test-registration check-readme-stage check-ci-parity check-no-sleep-readiness check-ci-failure-visibility check-tests check-gp107-reference check-release-docs check-branch-freshness check-narinfo check-bazar-workflow check-package-version check-lean-closure check-fpc-package check-fpc-classify check-fpc-partition check-fpc-profile check-fpc-preflight check-fpc-cli check-fpc-manifest check-wasi-target check-wasi-capabilities check-wasi-smoke check-wasi-smoke-fixture check-wasi-workflow check-github-action-pins check-wasi-imports check-fpc-wasi-workflow check-fpc-pe-exports check-ui-m0 check-ui-font check-ui-net check-os-layer check-kernel-path check-no-legacy-python-runtime check-koi8u-names check-encoding-identifiers check-fpc-encoding-policy icons check-apt-sources check-kernel-clock check-encoding-maps check-koi8u-display check-encoding-tree

# Active-system assembly without Guix: native Pascal tools, host UI and the
# freestanding UEFI kernel. See docs/FPC-ONLY-BUILD.md for the two FPC inputs.
fpc-system:
	FPC="$(FPC)" FPC_COMPILER="$(FPC_COMPILER)" FPC_RTL="$(FPC_RTL)" \
		bash scripts/build-fpc-system.sh "$(FPC_SYSTEM_OUT)"

check:check-kernel-clock check-apt-sources check-branch-freshness check-narinfo check-fpc-package check-wasi-workflow check-github-action-pins check-gates-wired check-wasi-smoke check-wasi-imports check-ui-m0 check-ui-font check-ui-net check-os-layer check-kernel-path check-koi8u-names check-encoding-identifiers check-fpc-encoding-policy check-encoding-maps check-koi8u-display check-encoding-tree check-koi8u-tree check-lf-line-endings check-comment-nesting check-python-budget check-codepage-declared check-os-boundary check-channel-auth check-ecosystem-pins check-tests-reachable

# Досяжність тестів: `tests/` не покривав жоден сторож. Три сусіди тримають
# свої ділянки (make-selftest-executed — цілі *-selftest, ui-selftest-referenced
# — ui/tests/*.lpr, check-scripts-referenced — scripts/check-*.sh), а новий
# tests/test-*.sh, якого ніхто не кличе, компілювався й мовчав. Сторож вимагає,
# щоб кожен tests/*.sh був досяжний із рядка `run:` якогось workflow; борг — у
# tests/tests-unwired.txt, і реєстр може лише коротшати.
check-tests-reachable:
	sh tests/tests-reachable-from-ci.sh
	sh tests/tests-reachable-from-ci.sh --selftest

check-kernel-clock:
	$(MAKE) --no-print-directory kernel-clock-source-policy
# Ратчет літералів (check-koi8u-literals) і конвертер UTF-8 -> KOI8-U
# (check-koi8u-converter) знято після міграції 2026-12-21: дерево вже UTF-8,
# тож ратчет стеріг протилежне тому, що треба, а конвертер у зворотний бік
# суперечив би scripts/check-koi8u-display.sh. Див.
# docs/encoding/RUNNER-ENCODING.md.
# Вказівка власника: назв російської кодової таблиці в дереві не має бути ніде.
# Єдина таблиця, яку ми тримаємо, - KOI8-U (RFC 2319, CP21866).
check-koi8u-names:
	sh scripts/check-koi8u-names.sh

# Сім сторожів, які бігли лише в CI: локальний `make check` був зелений, коли
# в дереві вже була вада. Кожен із них біжить без аргументів і без мережі, тож
# місце їм тут, а не тільки в раннері (пара: tests/test-ci-gates-in-make-check.sh).
check-koi8u-tree:
	sh scripts/check-koi8u-tree.sh

check-lf-line-endings:
	sh scripts/check-lf-line-endings.sh

check-comment-nesting:
	sh scripts/check-pascal-comment-nesting.sh
	sh tests/test-pascal-comment-nesting.sh

check-python-budget:
	sh scripts/check-python-budget.sh

check-codepage-declared:
	sh scripts/check-codepage-declared.sh

check-os-boundary:
	sh scripts/check-os-boundary.sh
	sh tests/test-os-boundary.sh

check-channel-auth:
	sh scripts/check-channel-auth.sh

check-ecosystem-pins:
	sh scripts/check-ecosystem-pins.sh --offline
	sh tests/test-ecosystem-pins.sh

check-encoding-identifiers:
	sh scripts/check-encoding-identifiers.sh
	sh tests/test-encoding-identifiers.sh

check-fpc-encoding-policy:
	sh tests/test-fpc-encoding-policy.sh

check-encoding-maps:
	sh scripts/check-encoding-maps.sh
	sh tests/test-encoding-map-guard.sh
	sh tests/test-koi8u-display-guard.sh

check-koi8u-display:
	sh scripts/check-koi8u-display.sh

check-encoding-tree:
	sh tests/test-migrate-koi8u-to-utf8.sh
	sh tests/test-encoding-tree-scan.sh
	sh scripts/check-encoding-tree.sh

kernel-clock-source-policy:
	bash tests/test-kernel-clock-source.sh

check-apt-sources:
	$(MAKE) --no-print-directory apt-sources-policy

apt-sources-policy:
	bash tests/test-apt-sources.sh














check-channels:
	@if test -f channels/compatibility.lock.scm; then \



# Manual, needs Guix: evaluates the Scheme without building anything.
# Not part of `check` on purpose - a contributor without Guix must still pass.
check-guix-eval:
	$(GUIX) time-machine -C channels.lock.scm -- repl -L . tests/guix/source-module-evaluation.scm
	$(GUIX) time-machine -C channels.lock.scm -L . -- system -L . build systems/minimal.scm --dry-run
	$(GUIX) time-machine -C channels.lock.scm -L . -- system -L . build systems/desktop.scm --dry-run
	$(MAKE) check-compatibility-eval
	$(GUIX) time-machine -C channels.lock.scm -L . -- home -L . build systems/home.scm --dry-run

# The opt-in Compatibility system configuration has its own authenticated Guix + Nonguix lock.
# It is not the retired live-ISO profile and does not participate in the FPC kernel image.
describe-compatibility-lock:
	$(GUIX) time-machine -C channels/compatibility.lock.scm -L . -- describe -f channels

check-compatibility-eval:
	$(GUIX) time-machine -C channels/compatibility.lock.scm -L . -- describe -f channels
	$(GUIX) time-machine -C channels/compatibility.lock.scm -L . -- system -L . build systems/compatibility.scm --dry-run

# This target builds a system derivation only; it does not create a live ISO or write to a disk.
build-compatibility-system:
	$(GUIX) time-machine -C channels/compatibility.lock.scm -L . -- system -L . build systems/compatibility.scm




check-branch-freshness:
	$(MAKE) -C tools/pascal wsm-branch-freshness-selftest



check-wasi-imports:
	$(MAKE) -C tools/pascal wsm-wasi-imports-selftest



check-wasi-workflow:
	bash tests/test-wasi-workflow.sh


check-github-action-pins:
	bash tests/test-github-action-pins.sh


check-gates-wired:
	bash tests/test-make-check-gates-wired.sh


check-wasi-smoke:
	sh tests/test-wasi-smoke.sh









check-fpc-package:
	bash tests/test_fpc_package_installer.sh



check-narinfo:
	$(MAKE) -C tools/pascal narinfo-selftest







check-system:
	$(GUIX) system build systems/minimal.scm

vm-system:
	$(GUIX) system vm systems/minimal.scm

vm-system-serial:
	$(GUIX) system vm --no-graphic systems/minimal.scm








describe-lock:
	$(GUIX) time-machine -C channels.lock.scm -- describe -f channels

check-locked-system:
	$(GUIX) time-machine -C channels.lock.scm -L . -- system -L . build systems/minimal.scm










# Keep `make check` aligned with unittest discovery used by CI.





# Перегенерувати ui/src/vy_icons_data.inc FPC-генератором. Запис лише за явним викликом.
icons:
	mkdir -p ui/build
	$(FPC) -Mobjfpc -Sh -O2 -vewn -FUui/build -Fitools/pascal -oui/build/wsm-gen-icons tools/pascal/wsm_gen_icons.pas
	ui/build/wsm-gen-icons --selftest
	ui/build/wsm-gen-icons

check-ui-m0:
	@$(if $(filter Linux,$(shell uname -s)),true,$(error check-ui-m0 requires Linux/WSL and a POSIX shell; run it from Linux or WSL))
	@command -v fpc >/dev/null 2>&1 || { printf '%s\n' 'check-ui-m0 requires FPC 3.3.1 on PATH (use the pinned package)' >&2; exit 2; }
	@fpc_version=$$(fpc -iV); test "$$fpc_version" = 3.3.1 || { printf 'check-ui-m0 requires FPC 3.3.1; found %s\n' "$$fpc_version" >&2; exit 2; }
	mkdir -p ui/build
	$(FPC) -Mobjfpc -Sh -O2 -vewn -FUui/build -Fitools/pascal -oui/build/wsm-gen-icons tools/pascal/wsm_gen_icons.pas
	ui/build/wsm-gen-icons --selftest
	ui/build/wsm-gen-icons --check --png ui/build/icons-preview.png
	bash scripts/test-icon-generator-cli.sh
	$(FPC) -B -Mobjfpc -Sh -O2 -vewn -FUui/build -Fuui/src -oui/build/vy-actions-selftest ui/tests/vy_actions_selftest.lpr
	ui/build/vy-actions-selftest --selftest
	mkdir -p ui/build/action-kernel
	$(FPC) -B -Mobjfpc -Sh -O2 -vewn -dWSM_KERNEL -FUui/build/action-kernel -Fuui/src -oui/build/action-kernel/vy-actions-selftest ui/tests/vy_actions_selftest.lpr
	ui/build/action-kernel/vy-actions-selftest --selftest
	fpc -Mobjfpc -Sh -O2 -vewn -FUui/build -Fuui/src -Futools/pascal -Futools/pascal/kistochka -oui/build/vyshnia-m0 ui/src/vyshnia_m0.lpr
	ui/build/vyshnia-m0 --selftest
	fpc -Mobjfpc -Sh -O2 -vewn -FUui/build -Fuui/src -oui/build/golden-selftest ui/tests/golden_selftest.lpr
	ui/build/golden-selftest ui/build/vyshnia-m0 ui ui/build/golden-tmp
	fpc -Mobjfpc -Sh -O2 -vewn -FUui/build -Fuui/src -oui/build/keyboard-selftest ui/tests/keyboard_field_replay_selftest.lpr
	ui/build/keyboard-selftest
	fpc -Mobjfpc -Sh -O2 -FUui/build -Fuui/src -oui/build/fb-render-selftest ui/tests/fb_render_selftest.lpr
	ui/build/fb-render-selftest
	fpc -Mobjfpc -Sh -O2 -vewn -FUui/build -Fuui/src -oui/build/ornament-selftest ui/tests/vy_ornament_selftest.lpr
	ui/build/ornament-selftest --selftest
	fpc -Mobjfpc -Sh -O2 -vewn -FUui/build -Fuui/src -oui/build/vy-proto-selftest ui/tests/vy_proto_selftest.lpr
	ui/build/vy-proto-selftest --selftest
	fpc -Mobjfpc -Sh -O2 -vewn -FUui/build -Fuui/src -oui/build/install-selftest ui/src/vy_install_selftest.lpr
	ui/build/install-selftest --selftest
	fpc -Mobjfpc -Sh -O2 -vewn -FUui/build -Fuui/src -oui/build/install-hw-selftest ui/tests/vy_install_hw_selftest.lpr
	ui/build/install-hw-selftest --selftest
	fpc -Mobjfpc -Sh -O2 -vewn -FUui/build -Fuui/src -oui/build/install-steps-selftest ui/tests/wsm_install_steps_selftest.lpr
	ui/build/install-steps-selftest --selftest
	fpc -Mobjfpc -Sh -O2 -vewn -FUui/build -Fuui/src -oui/build/fontdata-selftest ui/tests/vy_fontdata_selftest.lpr
	ui/build/fontdata-selftest
	fpc -Mobjfpc -Sh -O2 -vewn -FUui/build -Fuui/src -oui/build/hw-modules-selftest ui/tests/hw_modules_selftest.lpr
	ui/build/hw-modules-selftest
	fpc -Mobjfpc -Sh -O2 -vewn -FUui/build -Fuui/src -oui/build/frametime-selftest ui/tests/vy_frametime_selftest.lpr
	ui/build/frametime-selftest
	fpc -Mobjfpc -Sh -O2 -vewn -FUui/build -Fuui/src -oui/build/settings-selftest ui/tests/vy_settings_selftest.lpr
	ui/build/settings-selftest
	fpc -Mobjfpc -Sh -O2 -vewn -FUui/build -Fuui/tools -Fuui/src -oui/build/font-selftest ui/tools/font_selftest.lpr
	ui/build/font-selftest .
	fpc -Mobjfpc -Sh -O2 -vewn -FUui/build -Fuui/src -Fuui/tools -oui/build/vy-fontgen-selftest ui/tests/fontgen_selftest.lpr
	ui/build/vy-fontgen-selftest
	fpc -Mobjfpc -Sh -O2 -vewn -FUui/build -Fuui/src -oui/build/vy-cmd-selftest ui/tests/vy_cmd_selftest.lpr
	ui/build/vy-cmd-selftest
	fpc -Mobjfpc -Sh -O2 -vewn -FUui/build -Fuui/src -oui/build/vy-star-selftest ui/tests/vy_star_selftest.lpr
	ui/build/vy-star-selftest --selftest
	fpc -Mobjfpc -Sh -O2 -FUui/build -Fuui/src -oui/build/vy-seed-selftest ui/tests/vy_seed_selftest.lpr
	ui/build/vy-seed-selftest --selftest
	fpc -Mobjfpc -Sh -O2 -FUui/build -Fuui/src -oui/build/vy-replay-selftest ui/tests/vy_replay_selftest.lpr
	ui/build/vy-replay-selftest --selftest
	fpc -Mobjfpc -Sh -O2 -FUui/build -Fuui/src -oui/build/vy-scene-selftest ui/tests/vy_scene_selftest.lpr
	ui/build/vy-scene-selftest --selftest
	fpc -Mobjfpc -Sh -O2 -FUui/build -Fuui/src -oui/build/vy-fm-selftest ui/tests/vy_fm_selftest.lpr
	ui/build/vy-fm-selftest --selftest
	fpc -Mobjfpc -Sh -O2 -FUui/build -Fuui/src -oui/build/vy-fm-memfs-selftest ui/tests/vy_fm_memfs_selftest.lpr
	ui/build/vy-fm-memfs-selftest --selftest
	fpc -Mobjfpc -Sh -O2 -FUui/build -Fuui/src -oui/build/vy-fm-memfs2-selftest ui/tests/vy_fm_memfs2_selftest.lpr
	ui/build/vy-fm-memfs2-selftest --selftest
	fpc -Mobjfpc -Sh -O2 -FUui/build -Fuui/src -oui/build/vy-events-selftest ui/tests/vy_events_selftest.lpr
	ui/build/vy-events-selftest --selftest
	fpc -Mobjfpc -Sh -O2 -FUui/build -Fuui/src -oui/build/vy-wm-selftest ui/tests/vy_wm_selftest.lpr
	ui/build/vy-wm-selftest --selftest
	fpc -Mobjfpc -Sh -O2 -FUui/build -Fuui/src -oui/build/vy-wm-geom-selftest ui/tests/vy_wm_geom_selftest.lpr
	ui/build/vy-wm-geom-selftest --selftest
	fpc -Mobjfpc -Sh -O2 -FUui/build -Fuui/src -oui/build/vy-wm-title-selftest ui/tests/vy_wm_title_selftest.lpr
	ui/build/vy-wm-title-selftest --selftest
	fpc -Mobjfpc -Sh -O2 -FUui/build -Fuui/src -oui/build/vy-text-utf8-selftest ui/tests/vy_text_utf8_selftest.lpr
	ui/build/vy-text-utf8-selftest --selftest
	fpc -Mobjfpc -Sh -O2 -FUui/build -Fuui/src -oui/build/vy-text-fittext-selftest ui/tests/vy_text_fittext_selftest.lpr
	ui/build/vy-text-fittext-selftest --selftest
	fpc -Mobjfpc -Sh -O2 -vewn -FUui/build -Fuui/src -oui/build/vy-text-metrics-selftest ui/tests/vy_text_metrics_selftest.lpr
	ui/build/vy-text-metrics-selftest --selftest
	$(FPC) -Mobjfpc -Sh -O2 -vewn -FUui/build -Fuui/src -oui/build/vy-text-koi8u-selftest ui/tests/vy_text_koi8u_selftest.lpr
	ui/build/vy-text-koi8u-selftest
	fpc -Mobjfpc -Sh -O2 -FUui/build -Fuui/src -oui/build/vy-ctrl-selftest ui/tests/vy_ctrl_selftest.lpr
	ui/build/vy-ctrl-selftest --selftest
	fpc -Mobjfpc -Sh -O2 -FUui/build -Fuui/src -oui/build/vy-frame-selftest ui/tests/vy_frame_selftest.lpr
	ui/build/vy-frame-selftest --selftest
	fpc -Mobjfpc -Sh -O2 -FUui/build -Fuui/src -oui/build/vy-input-selftest ui/tests/vy_input_selftest.lpr
	ui/build/vy-input-selftest --selftest
	fpc -Mobjfpc -Sh -O2 -FUui/build -Fuui/src -oui/build/vy-sysinfo-selftest ui/tests/vy_sysinfo_selftest.lpr
	ui/build/vy-sysinfo-selftest --selftest
	fpc -Mobjfpc -Sh -O2 -FUui/build -Fuui/src -oui/build/vy-core-selftest ui/tests/vy_core_selftest.lpr
	ui/build/vy-core-selftest --selftest
	fpc -Mobjfpc -Sh -O2 -FUui/build -Fuui/src -oui/build/vy-shepherd-selftest ui/tests/vy_shepherd_selftest.lpr
	ui/build/vy-shepherd-selftest --selftest
	fpc -Mobjfpc -Sh -O2 -FUui/build -Fuui/src -oui/build/vy-out-selftest ui/tests/vy_out_selftest.lpr
	ui/build/vy-out-selftest --selftest
	fpc -Mobjfpc -Sh -O2 -FUui/build -Fuui/src -oui/build/vy-proc-selftest ui/tests/vy_proc_selftest.lpr
	ui/build/vy-proc-selftest --selftest
	fpc -Mobjfpc -Sh -O2 -FUui/build -Fuui/src -oui/build/vy-realfs-selftest ui/tests/vy_realfs_selftest.lpr
	ui/build/vy-realfs-selftest --selftest
	fpc -Mobjfpc -Sh -O2 -vewn -FUui/build -Fuui/src -oui/build/vy-desk-packages-selftest ui/tests/vy_desk_packages_selftest.lpr
	ui/build/vy-desk-packages-selftest --selftest

check-ui-font:
	mkdir -p ui/build
	fpc -Mobjfpc -Sh -O2 -vewn -FUui/build -Fuui/tools -Fuui/src -oui/build/font-selftest ui/tools/font_selftest.lpr
	ui/build/font-selftest .

check-ui-net:
	mkdir -p ui/build
	fpc -Mobjfpc -Sh -O2 -vewn -FUui/build -Fuui/src -oui/build/vy-net-selftest ui/tests/vy_net_selftest.lpr
	ui/build/vy-net-selftest

check-os-layer:
	$(MAKE) -C ui check-os-layer

check-kernel-path:
	$(MAKE) -C ui check-kernel-path
