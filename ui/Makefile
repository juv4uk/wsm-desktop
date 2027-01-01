# SPDX-License-Identifier: LicenseRef-VOLNOSTI
#
# Ядро єдиної UI-системи WSM, віха M0 (#948). Потрібен лише Free Pascal 3.2+,
# без LCL і без залежностей від віконної системи.
#
#   make          зібрати ui/build/vyshnia-m0
#   make run      показати еталонну сцену в терміналі
#   make selftest перевірки відсікання й формату

FPC ?= fpc
# -Fu../tools/pascal/kistochka: редактор викликає kistochka_parser
# напряму (вбудована перевірка синтаксису в буфері, без процесу).
FPCFLAGS ?= -Mfpc -Sh -O2 -vewn -Fu../tools/pascal/kistochka
EXE ?= build/vyshnia-m0
# Усі модулі src, а не чотири: vyshnia_m0.lpr тягне близько 45 юнітів.
# З коротким списком правка будь-якого з них не перезбирала бінарник, і
# 'make run' запускав старий - "збирається одне, запускається інше".
# .inc теж потрібні: таблиці значків і орнаменту генеруються в них.
BAZAR_SRC = ../tools/pascal/bazar_manager.pas \
	../tools/pascal/bazar_nar.pas \
	../tools/pascal/bazar_sha256.pas \
	../tools/pascal/bazar_dependencies.pas \
	../tools/pascal/bazar_narinfo.pas \
	../tools/pascal/bazar_guix_signature.pas \
	../tools/pascal/bazar_trust_store.pas

SRC = $(wildcard src/*.pas src/*.inc) src/vyshnia_m0.lpr $(BAZAR_SRC)

.PHONY: all run selftest wasi-selftest wasi-rights-selftest wasm-bench clean check-kernel-path

all: $(EXE)

$(EXE): $(SRC)
	mkdir -p build
	$(FPC) $(FPCFLAGS) -FUbuild -Fusrc -Fu../tools/pascal -Fu../tools/pascal/kistochka -o$(EXE) src/vyshnia_m0.lpr

run: $(EXE)
	$(EXE)

selftest: build/install-text-selftest \
	build/view-selftest \
	build/oshost-selftest \
	build/wasi-selftest \
	build/wasi-rights-selftest \
	build/blit-selftest \
	build/ppm-selftest \
	build/install-evidence-selftest \
	build/install-pkgs-selftest \
	build/editor-selftest \
	build/editbuf-selftest \
	build/fpc-diag-selftest \
	build/editor-build-selftest \
	build/packages-selftest \
	build/services-selftest \
	build/app-selftest \
	build/desk-app-selftest \
	build/desk-input-selftest \
	build/krona-selftest \
	build/app-system-shortcut-selftest \
	build/cmd-model-selftest \
	build/scene-std-selftest \
	build/diski-selftest \
	build/faily-selftest \
	build/os-lines-selftest \
	$(EXE) \
	build/install-selftest \
	build/install-hw-selftest \
	build/install-steps-selftest \
	build/region-selftest \
	build/ornament-selftest \
	build/layout-selftest \
	build/cells-selftest \
	build/clock-selftest \
	build/galaxy-selftest \
	build/hwreport-selftest \
	build/fontdata-selftest \
	build/settings-selftest \
	build/actions-source-selftest \
	build/actions-bazar-selftest \
	build/text-encoding-render-selftest \
	build/system-icons-selftest \
	build/action-dispatch-selftest \
	build/actions-search-selftest \
	build/app-search-selftest \
	build/boot-report-selftest \
	build/drag-selftest \
	build/drop-selftest \
	build/easter-selftest \
	build/editor-actions-selftest \
	build/editor-close-selftest \
	build/editor-diag-goto-selftest \
	build/fittext-cells-selftest \
	build/icons-mask-selftest \
	build/icons-rhombic-selftest \
	build/icons-sanity-selftest \
	build/journal-selftest \
	build/place-selftest \
	build/space-selftest \
	build/text-draw-selftest \
	build/transfer-selftest \
	build/trash-selftest \
	build/wirth-selftest \
	build/action-search-window-selftest \
	build/hwprofile-selftest \
	build/hwsysfs-selftest \
	build/input-selftest \
	build/fb-selftest \
	build/x11-selftest \
	build/agent-selftest \
	build/icons-selftest \
	build/fm-selftest \
	build/plan-selftest
	$(EXE) --selftest
	build/install-selftest --selftest
	build/install-evidence-selftest --selftest
	build/install-pkgs-selftest --selftest
	build/editor-selftest --selftest
	build/editbuf-selftest
	build/fpc-diag-selftest --selftest
	build/editor-build-selftest --selftest
	build/app-selftest
	build/desk-app-selftest
	build/desk-input-selftest
	build/krona-selftest
	build/app-system-shortcut-selftest
	build/cmd-model-selftest
	build/scene-std-selftest
	build/services-selftest
	build/diski-selftest --check expected/diski-window.pbm
	build/faily-selftest --check expected/faily-window.pbm
	build/packages-selftest --selftest
	build/view-selftest --selftest
	build/oshost-selftest --selftest
	build/wasi-selftest --selftest
	build/wasi-rights-selftest --selftest
	build/os-lines-selftest --selftest
	build/blit-selftest --selftest
	build/ppm-selftest --selftest
	build/install-hw-selftest --selftest
	build/region-selftest --selftest
	build/ornament-selftest --selftest
	build/layout-selftest --selftest
	build/icons-selftest --selftest
	build/fm-selftest --selftest
	build/cells-selftest --selftest
	build/clock-selftest --selftest
	build/galaxy-selftest --selftest
	build/hwreport-selftest --selftest
	build/hwprofile-selftest --selftest
	build/hwsysfs-selftest --selftest
	build/input-selftest --selftest
	build/fb-selftest --selftest
	build/x11-selftest
	build/agent-selftest
	build/plan-selftest --selftest
	build/install-steps-selftest --selftest
	build/fontdata-selftest
	build/settings-selftest
	build/actions-source-selftest
	build/actions-bazar-selftest
	build/text-encoding-render-selftest --selftest
	build/system-icons-selftest
	build/action-dispatch-selftest
	build/actions-search-selftest
	build/app-search-selftest
	build/boot-report-selftest
	build/drag-selftest
	build/drop-selftest
	build/easter-selftest
	build/editor-actions-selftest
	build/editor-close-selftest
	build/editor-diag-goto-selftest
	build/fittext-cells-selftest
	build/icons-mask-selftest
	build/icons-rhombic-selftest
	build/icons-sanity-selftest
	build/journal-selftest
	build/place-selftest
	build/space-selftest
	build/text-draw-selftest --selftest
	build/transfer-selftest
	build/trash-selftest
	build/wirth-selftest
	build/action-search-window-selftest --selftest

build/hwreport-selftest: tests/vy_hw_report_selftest.lpr src/vy_hw_report.pas src/vy_mcp_host.pas ../tests/fixtures/hardware/denys-gx3211-observed.json
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -obuild/hwreport-selftest tests/vy_hw_report_selftest.lpr
build/fb-selftest: tests/vy_fb_selftest.lpr src/vy_fb.pas
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -obuild/fb-selftest tests/vy_fb_selftest.lpr

build/x11-selftest: tests/vy_x11_selftest.lpr src/vy_x11.pas src/vy_input.pas src/vy_fb.pas
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -obuild/x11-selftest tests/vy_x11_selftest.lpr

build/agent-selftest: tests/vy_agent_selftest.lpr src/vy_agent_host.pas src/vy_frame_png.pas src/vy_mcp_host.pas
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -obuild/agent-selftest tests/vy_agent_selftest.lpr

build/input-selftest: tests/vy_input_selftest.lpr src/vy_input.pas
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -obuild/input-selftest tests/vy_input_selftest.lpr

build/hwsysfs-selftest: tests/vy_hw_sysfs_selftest.lpr src/vy_hw_sysfs.pas
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -obuild/hwsysfs-selftest tests/vy_hw_sysfs_selftest.lpr

build/hwprofile-selftest: tests/vy_hw_profile_selftest.lpr src/vy_hw_profile.pas src/vy_mcp_host.pas
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -obuild/hwprofile-selftest tests/vy_hw_profile_selftest.lpr

build/galaxy-selftest: tests/vy_galaxy_selftest.lpr src/vy_galaxy.pas
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -obuild/galaxy-selftest tests/vy_galaxy_selftest.lpr

build/clock-selftest: tests/vy_clock_selftest.lpr src/vy_clock.pas
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -obuild/clock-selftest tests/vy_clock_selftest.lpr

build/cells-selftest: tests/vy_cells_selftest.lpr src/vy_cells.pas src/vy_cp437.inc
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -obuild/cells-selftest tests/vy_cells_selftest.lpr

build/layout-selftest: tests/vy_layout_selftest.lpr src/vy_layout.pas src/vy_events.pas
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -obuild/layout-selftest tests/vy_layout_selftest.lpr

build/region-selftest: tests/vy_region_selftest.lpr src/vy_region.pas
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -obuild/region-selftest tests/vy_region_selftest.lpr

build/ornament-selftest: tests/vy_ornament_selftest.lpr src/vy_ornament.pas src/vy_ornament_data.inc
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -obuild/ornament-selftest tests/vy_ornament_selftest.lpr

build/install-selftest: src/vy_install_selftest.lpr
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -obuild/install-selftest src/vy_install_selftest.lpr

build/install-hw-selftest: tests/vy_install_hw_selftest.lpr
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -obuild/install-hw-selftest tests/vy_install_hw_selftest.lpr

build/install-steps-selftest: tests/wsm_install_steps_selftest.lpr
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -obuild/install-steps-selftest tests/wsm_install_steps_selftest.lpr

build/fontdata-selftest: tests/vy_fontdata_selftest.lpr
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -obuild/fontdata-selftest tests/vy_fontdata_selftest.lpr

build/system-icons-selftest: tests/vy_system_icons_selftest.lpr $(SRC)
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -Fu../tools/pascal -obuild/system-icons-selftest tests/vy_system_icons_selftest.lpr

# Ще 22 самотести лежали в дереві без жодного запускача: ні в цьому
# Makefile, ні в workflow. Компілятор їх не бачив, тож «зелений CI» про них
# не казав нічого. Кожен перевірено локально перед тим, як додати сюди.
build/action-dispatch-selftest: tests/vy_action_dispatch_selftest.lpr $(SRC)
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -Fu../tools/pascal -obuild/action-dispatch-selftest tests/vy_action_dispatch_selftest.lpr

build/actions-search-selftest: tests/vy_actions_search_selftest.lpr $(SRC)
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -Fu../tools/pascal -obuild/actions-search-selftest tests/vy_actions_search_selftest.lpr

build/app-search-selftest: tests/vy_app_search_selftest.lpr $(SRC)
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -Fu../tools/pascal -obuild/app-search-selftest tests/vy_app_search_selftest.lpr

build/boot-report-selftest: tests/vy_boot_report_selftest.lpr $(SRC)
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -Fu../tools/pascal -obuild/boot-report-selftest tests/vy_boot_report_selftest.lpr

build/drag-selftest: tests/vy_drag_selftest.lpr $(SRC)
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -Fu../tools/pascal -obuild/drag-selftest tests/vy_drag_selftest.lpr

build/drop-selftest: tests/vy_drop_selftest.lpr $(SRC)
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -Fu../tools/pascal -obuild/drop-selftest tests/vy_drop_selftest.lpr

build/easter-selftest: tests/vy_easter_selftest.lpr $(SRC)
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -Fu../tools/pascal -obuild/easter-selftest tests/vy_easter_selftest.lpr

build/editor-actions-selftest: tests/vy_editor_actions_selftest.lpr $(SRC)
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -Fu../tools/pascal -obuild/editor-actions-selftest tests/vy_editor_actions_selftest.lpr

build/editor-close-selftest: tests/vy_editor_close_selftest.lpr $(SRC)
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -Fu../tools/pascal -obuild/editor-close-selftest tests/vy_editor_close_selftest.lpr

build/editor-diag-goto-selftest: tests/vy_editor_diag_goto_selftest.lpr $(SRC)
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -Fu../tools/pascal -obuild/editor-diag-goto-selftest tests/vy_editor_diag_goto_selftest.lpr

build/fittext-cells-selftest: tests/vy_fittext_cells_selftest.lpr $(SRC)
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -Fu../tools/pascal -obuild/fittext-cells-selftest tests/vy_fittext_cells_selftest.lpr

build/icons-mask-selftest: tests/vy_icons_mask_selftest.lpr $(SRC)
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -Fu../tools/pascal -obuild/icons-mask-selftest tests/vy_icons_mask_selftest.lpr

build/icons-rhombic-selftest: tests/vy_icons_rhombic_selftest.lpr $(SRC)
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -Fu../tools/pascal -obuild/icons-rhombic-selftest tests/vy_icons_rhombic_selftest.lpr

build/icons-sanity-selftest: tests/vy_icons_sanity_selftest.lpr $(SRC)
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -Fu../tools/pascal -obuild/icons-sanity-selftest tests/vy_icons_sanity_selftest.lpr

build/journal-selftest: tests/vy_journal_selftest.lpr $(SRC)
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -Fu../tools/pascal -obuild/journal-selftest tests/vy_journal_selftest.lpr

build/place-selftest: tests/vy_place_selftest.lpr $(SRC)
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -Fu../tools/pascal -obuild/place-selftest tests/vy_place_selftest.lpr

build/space-selftest: tests/vy_space_selftest.lpr $(SRC)
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -Fu../tools/pascal -obuild/space-selftest tests/vy_space_selftest.lpr

build/text-draw-selftest: tests/vy_text_draw_selftest.lpr $(SRC)
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -Fu../tools/pascal -obuild/text-draw-selftest tests/vy_text_draw_selftest.lpr

build/transfer-selftest: tests/vy_transfer_selftest.lpr $(SRC)
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -Fu../tools/pascal -obuild/transfer-selftest tests/vy_transfer_selftest.lpr

build/trash-selftest: tests/vy_trash_selftest.lpr $(SRC)
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -Fu../tools/pascal -obuild/trash-selftest tests/vy_trash_selftest.lpr

build/wirth-selftest: tests/vy_wirth_selftest.lpr $(SRC)
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -Fu../tools/pascal -obuild/wirth-selftest tests/vy_wirth_selftest.lpr

# Два самотести, які довго лежали в дереві й не запускались ніде: їх не було
# ні в цьому списку, ні в жодному workflow. Компілятор їх не кликав, тому
# «зелений CI» про них не казав нічого. 55 перевірок походження дій і 537
# перевірок рендерингу KOI8-U тепер біжать разом із рештою.
build/actions-source-selftest: tests/vy_actions_source_selftest.lpr src/vy_actions.pas
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -obuild/actions-source-selftest tests/vy_actions_source_selftest.lpr

build/actions-bazar-selftest: tests/vy_actions_bazar_selftest.lpr src/vy_actions_bazar.pas src/vy_actions.pas src/vy_app.pas
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -obuild/actions-bazar-selftest tests/vy_actions_bazar_selftest.lpr

build/text-encoding-render-selftest: tests/vy_text_encoding_render_selftest.lpr src/vy_text.pas src/vy_frame.pas src/vy_fontdata.pas
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -obuild/text-encoding-render-selftest tests/vy_text_encoding_render_selftest.lpr

build/settings-selftest: tests/vy_settings_selftest.lpr src/vy_settings.pas
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -obuild/settings-selftest tests/vy_settings_selftest.lpr

build/icons-selftest: tests/vy_icons_selftest.lpr src/vy_icons.pas src/vy_icons_data.inc src/vy_frame.pas
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -obuild/icons-selftest tests/vy_icons_selftest.lpr
build/fm-selftest: tests/vy_fm_selftest.lpr src/vy_fm.pas src/vy_fm_name.pas src/vy_fm_fs.pas
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -obuild/fm-selftest tests/vy_fm_selftest.lpr

build/blit-selftest: tests/vy_blit_selftest.lpr src/vy_blit.pas src/vy_frame.pas src/vy_region.pas
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -obuild/blit-selftest tests/vy_blit_selftest.lpr

build/ppm-selftest: tests/vy_ppm_selftest.lpr src/vy_ppm.pas src/vy_blit.pas src/vy_frame.pas src/vy_region.pas src/vy_os.pas src/vy_os_types.pas src/vy_os_host.pas
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -obuild/ppm-selftest tests/vy_ppm_selftest.lpr

clean:
	rm -rf build
	# Цілі самотестів компілюють без -FUbuild, тож .ppu і .o сипляться
	# просто в ui/. Без цього рядка 'make clean' не чистив нічого з них,
	# і застарілий .ppu лишався після зміни флагів або компілятора.
	rm -f *.ppu *.o *.a

build/plan-selftest: tests/vy_install_plan_selftest.lpr src/vy_install_plan.pas
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -obuild/plan-selftest tests/vy_install_plan_selftest.lpr

# Храповик шару K3 (#1326): кількість модулів ядра, що тягнуть SysUtils, може
# лише зменшуватись. Без нього наступний PR тихо поверне залежність, і
# міграція ніколи не завершиться - саме так цей репозиторій уже втрачав
# роботу.
#
# Рахує окремо ядро й межу шару: модулі *_host.pas - це і є місце, де SysUtils
# дозволений (vy_os_host, vy_install_host, vy_mcp_host), тож вони не з'їдають
# бюджет ядра. Доти тут стояло одне число на все, і 20.12 з ним стало 26 при
# межі 25 - гейт мовчки почервонів, бо `make check` не входить у CI.
# Скільки саме дозволено - у scripts/check-os-boundary.sh, там же причина.
# Шлях береться від самого Makefile, а не від поточної теки: інакше
# `make -f ui/Makefile check-os-layer` з кореня шукав би scripts поза
# репозиторієм.
check-os-layer:
	@sh $(dir $(lastword $(MAKEFILE_LIST)))../scripts/check-os-boundary.sh \
	  $(dir $(lastword $(MAKEFILE_LIST)))src

# Сторож має падати тоді, коли треба: шість випадків, серед них перевищення
# межі, модулі межі й порожня тека.
check-os-layer-guard:
	@sh $(dir $(lastword $(MAKEFILE_LIST)))../tests/test-os-boundary.sh

build/install-pkgs-selftest: tests/vy_install_pkgs_selftest.lpr src/vy_install_pkgs.pas src/vy_install_app.pas src/vy_install_dlg.pas src/vy_install_rules.pas
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -obuild/install-pkgs-selftest tests/vy_install_pkgs_selftest.lpr

build/install-evidence-selftest: tests/vy_install_app_selftest.lpr src/vy_install_app.pas
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -obuild/install-evidence-selftest tests/vy_install_app_selftest.lpr

build/oshost-selftest: tests/vy_os_host_selftest.lpr src/vy_os_host.pas
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -obuild/oshost-selftest tests/vy_os_host_selftest.lpr

build/wasi-selftest: tests/vy_wasi_selftest.lpr src/vy_wasi.pas src/vy_wasm_types.pas src/vy_wasm_load.pas src/vy_wasm_arith.pas src/vy_wasm_exec.pas src/vy_wasm.pas ../tools/pascal/wsm_wasi_sandbox.pas ../tools/pascal/wsm_wasi_files.pas
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -Fu../tools/pascal -FUbuild -obuild/wasi-selftest tests/vy_wasi_selftest.lpr

wasi-selftest: build/wasi-selftest
	build/wasi-selftest --selftest

# Вимірювальний інструмент рушія WASM (#2993): load / instantiate / execute /
# WASI fd_write, контрольні суми проти нативних FPC-відповідників. Це не
# самотест і не поріг часу: --check лише доводить, що два прогони поспіль
# дають той самий відбиток (суми й паливо), тож CI ловить зміну поведінки,
# а не швидкість машини.
build/wasm-bench: tests/vy_wasm_bench.lpr src/vy_wasm_types.pas src/vy_wasm_load.pas src/vy_wasm_arith.pas src/vy_wasm_exec.pas src/vy_wasm.pas src/vy_wasi.pas ../tools/pascal/wsm_wasi_sandbox.pas ../tools/pascal/wsm_wasi_files.pas
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -Fu../tools/pascal -FUbuild -obuild/wasm-bench tests/vy_wasm_bench.lpr

wasm-bench: build/wasm-bench
	build/wasm-bench --check

build/wasi-rights-selftest: tests/vy_wasi_rights_selftest.lpr src/vy_wasi.pas src/vy_card.pas src/vy_wasm_types.pas src/vy_wasm_load.pas src/vy_wasm_arith.pas src/vy_wasm_exec.pas src/vy_wasm.pas ../tools/pascal/wsm_wasi_sandbox.pas ../tools/pascal/wsm_wasi_files.pas
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -Fu../tools/pascal -FUbuild -obuild/wasi-rights-selftest tests/vy_wasi_rights_selftest.lpr

wasi-rights-selftest: build/wasi-rights-selftest
	build/wasi-rights-selftest --selftest

build/os-lines-selftest: tests/vy_os_lines_selftest.lpr src/vy_os.pas src/vy_os_types.pas src/vy_os_host.pas
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -obuild/os-lines-selftest tests/vy_os_lines_selftest.lpr

build/faily-selftest: tests/vy_faily_selftest.lpr src/vy_diski.pas src/vy_disk_view.pas src/vy_faily_view.pas src/vy_fat.pas src/vy_os.pas src/vy_os_types.pas ../tools/pascal/wsm_fat32.pas
	$(FPC) $(FPCFLAGS) -Fu./src -Fu../tools/pascal -FUbuild -obuild/faily-selftest tests/vy_faily_selftest.lpr

build/diski-selftest: tests/vy_diski_selftest.lpr src/vy_diski.pas src/vy_disk_view.pas src/vy_faily_view.pas src/vy_fat.pas src/vy_os.pas src/vy_os_types.pas
	$(FPC) $(FPCFLAGS) -Fu./src -Fu../tools/pascal -FUbuild -obuild/diski-selftest tests/vy_diski_selftest.lpr

# Чи можна зібрати стіл Вішні в ядрі. FPC-перевірка не блокує збірку:
# вона міряє відстань до мети й називає перешкоди поіменно. Коли
# список стане порожнім, місток можна кликати з KMain.
check-kernel-path: build/wsm-kernel-path-check
	build/wsm-kernel-path-check --selftest
	@build/wsm-kernel-path-check src vy_scene || true

# ADR 0043: у системному коді немає class. Кісточка збирає записи й процедури;
# хост-інструменти (tools/) під правило не підпадають. У kernel/ класів 0 назавжди,
# у ui/src їх не більше бази class-baseline.txt, і база лише зменшується.
check-no-class:
	@n=$$(grep -rEh '^[[:space:]]*T[A-Za-z0-9_]*[[:space:]]*=[[:space:]]*class\b' src | wc -l); \
	b=$$(sed -n 's/^class=//p' class-baseline.txt | tr -d '[:space:]'); \
	echo "class у ui/src: $$n (база $$b)"; \
	if [ "$$n" -gt "$$b" ]; then echo "::error::класів у ui/src стало більше за базу ($$n > $$b), ADR 0043"; exit 1; fi
	@if grep -rEq '=[[:space:]]*class\b' ../kernel --include='*.pas' --include='*.lpr'; then \
	  echo "::error::class у kernel/ заборонено (ADR 0043)"; grep -rEn '=[[:space:]]*class\b' ../kernel --include='*.pas' --include='*.lpr'; exit 1; fi
	@echo "class у kernel/: 0"

build/wsm-kernel-path-check: ../tools/pascal/wsm_kernel_path_check.pas
	mkdir -p build
	$(FPC) $(FPCFLAGS) -FUbuild -FEbuild -obuild/wsm-kernel-path-check ../tools/pascal/wsm_kernel_path_check.pas

build/editor-selftest: tests/vy_editor_selftest.lpr src/vy_editor.pas src/vy_editor_lex.pas src/vy_editor_host.pas \
	src/vy_editor_diagram.pas src/vy_editor_output.pas
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -obuild/editor-selftest tests/vy_editor_selftest.lpr

build/editbuf-selftest: tests/vy_editbuf_selftest.lpr src/vy_editbuf.pas src/vy_editfile.pas
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -obuild/editbuf-selftest tests/vy_editbuf_selftest.lpr

build/fpc-diag-selftest: tests/vy_fpc_diag_selftest.lpr src/vy_fpc_diag.pas
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -obuild/fpc-diag-selftest tests/vy_fpc_diag_selftest.lpr

build/editor-build-selftest: tests/vy_editor_build_selftest.lpr src/vy_editor.pas src/vy_editor_lex.pas src/vy_editor_host.pas src/vy_fpc_diag.pas \
	src/vy_editor_diagram.pas src/vy_editor_output.pas
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -obuild/editor-build-selftest tests/vy_editor_build_selftest.lpr

build/emoji-trunc-selftest: tests/vy_text_emoji_truncate_selftest.lpr src/vy_text.pas src/vy_frame.pas
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -obuild/emoji-trunc-selftest tests/vy_text_emoji_truncate_selftest.lpr

build/emoji-selftest: tests/vy_text_emoji_selftest.lpr src/vy_text.pas src/vy_frame.pas
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -obuild/emoji-selftest tests/vy_text_emoji_selftest.lpr

build/packages-selftest: tests/vy_packages_selftest.lpr $(wildcard src/*.pas src/*.inc)
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -obuild/packages-selftest tests/vy_packages_selftest.lpr

build/services-selftest: tests/vy_services_selftest.lpr src/vy_services_app.pas \
	src/vy_services_host.pas src/vy_network_app.pas src/vy_network_host.pas \
	src/vy_programs.pas src/vy_scene.pas
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -Fu../tools/pascal -FUbuild -obuild/services-selftest tests/vy_services_selftest.lpr

build/app-selftest: tests/vy_app_selftest.lpr $(wildcard src/*.pas src/*.inc)
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -Fu../tools/pascal -FUbuild -obuild/app-selftest tests/vy_app_selftest.lpr

build/desk-app-selftest: tests/vy_desk_app_selftest.lpr $(wildcard src/*.pas src/*.inc)
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -Fu../tools/pascal -FUbuild -obuild/desk-app-selftest tests/vy_desk_app_selftest.lpr

build/desk-input-selftest: tests/vy_desk_input_selftest.lpr src/vy_desk_app.pas src/vy_layout.pas src/vy_app.pas src/vy_krona.pas src/vy_actions.pas src/vy_action_dispatch.pas
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -FUbuild -obuild/desk-input-selftest tests/vy_desk_input_selftest.lpr

build/krona-selftest: tests/vy_krona_selftest.lpr src/vy_krona.pas src/vy_actions.pas src/vy_action_dispatch.pas
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -FUbuild -obuild/krona-selftest tests/vy_krona_selftest.lpr

build/app-system-shortcut-selftest: tests/vy_app_system_shortcut_selftest.lpr $(wildcard src/*.pas src/*.inc)
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -FUbuild -obuild/app-system-shortcut-selftest tests/vy_app_system_shortcut_selftest.lpr

build/cmd-model-selftest: tests/vy_cmd_model_selftest.lpr $(wildcard src/*.pas src/*.inc)
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -FUbuild -obuild/cmd-model-selftest tests/vy_cmd_model_selftest.lpr

build/scene-std-selftest: tests/vy_scene_std_selftest.lpr $(wildcard src/*.pas src/*.inc)
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -FUbuild -obuild/scene-std-selftest tests/vy_scene_std_selftest.lpr

build/view-selftest: tests/vy_install_view_selftest.lpr src/vy_install_view.pas
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -obuild/view-selftest tests/vy_install_view_selftest.lpr

build/install-text-selftest: tests/vy_install_text_selftest.lpr src/vy_install.pas
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -obuild/install-text-selftest tests/vy_install_text_selftest.lpr

build/action-search-window-selftest: tests/vy_action_search_window_selftest.lpr src/vy_action_search_window.pas src/vy_wm_core.pas src/vy_wm_windows.pas src/vy_wm_events.pas src/vy_wm_syswin.pas src/vy_core.pas src/vy_app.pas src/vy_actions_search.pas
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -Fu../tools/pascal -obuild/action-search-window-selftest tests/vy_action_search_window_selftest.lpr
