# SPDX-License-Identifier: LicenseRef-Volnist
#
# Ядро єдиної UI-системи WSM, віха M0 (#948). Потрібен лише Free Pascal 3.2+,
# без LCL і без залежностей від віконної системи.
#
#   make          зібрати ui/build/vyshnia-m0
#   make run      показати еталонну сцену в терміналі
#   make selftest перевірки відсікання й формату

FPC ?= fpc
FPC_TRUNK ?=
FPCFLAGS ?= -Mobjfpc -Sh -O2 -vewn
FPC331FLAGS ?= -Sd -Sh -O2 -vewn
FPC331_DIR = build/fpc-331
EXE ?= build/vyshnia-m0
SRC = src/vyshnia_m0.lpr src/vy_frame.pas src/vy_out.pas src/vy_scene.pas

.PHONY: all run selftest installer-replay installer-steps-selftest installer-hw-selftest installer-selftest-331 clean

all: $(EXE)

$(EXE): $(SRC)
	mkdir -p build
	$(FPC) $(FPCFLAGS) -FUbuild -Fusrc -o$(EXE) src/vyshnia_m0.lpr

run: $(EXE)
	$(EXE)

selftest: $(EXE) build/vy-install-selftest build/vy-install-steps-selftest build/vy-install-hw-selftest
	$(EXE) --selftest
	build/vy-install-selftest --selftest
	$(MAKE) installer-steps-selftest
	$(MAKE) installer-hw-selftest
	$(MAKE) installer-replay

installer-replay: build/vy-install-selftest
	build/vy-install-selftest --replay no-profile
	build/vy-install-selftest --replay verified-profile
	build/vy-install-selftest --replay no-report
	build/vy-install-selftest --replay disk-mismatch

installer-steps-selftest: build/vy-install-steps-selftest
	build/vy-install-steps-selftest

installer-hw-selftest: build/vy-install-hw-selftest
	build/vy-install-hw-selftest --selftest

installer-selftest-331:
	@test -n "$(FPC_TRUNK)" || (echo "FPC_TRUNK must point to the pinned FPC trunk 3.3.1 compiler" >&2; exit 2)
	@test -x "$(FPC_TRUNK)" || (echo "FPC_TRUNK is not an executable: $(FPC_TRUNK)" >&2; exit 2)
	@actual="$$($(FPC_TRUNK) -iV)"; \
	  test "$$actual" = "3.3.1" || { echo "Expected FPC 3.3.1, got $$actual" >&2; exit 2; }
	mkdir -p $(FPC331_DIR)/units
	$(FPC_TRUNK) $(FPC331FLAGS) -FU$(FPC331_DIR)/units -FE$(FPC331_DIR) -Fusrc -o$(FPC331_DIR)/vyshnia-m0 src/vyshnia_m0.lpr
	$(FPC_TRUNK) $(FPC331FLAGS) -FU$(FPC331_DIR)/units -FE$(FPC331_DIR) -Fusrc -o$(FPC331_DIR)/vy-install-selftest src/vy_install_selftest.lpr
	$(FPC_TRUNK) $(FPC331FLAGS) -FU$(FPC331_DIR)/units -FE$(FPC331_DIR) -Fusrc -o$(FPC331_DIR)/vy-install-steps-selftest tests/wsm_install_steps_selftest.lpr
	$(FPC_TRUNK) $(FPC331FLAGS) -FU$(FPC331_DIR)/units -FE$(FPC331_DIR) -Fusrc -o$(FPC331_DIR)/vy-install-hw-selftest tests/vy_install_hw_selftest.lpr
	$(FPC331_DIR)/vyshnia-m0 --selftest
	$(FPC331_DIR)/vy-install-selftest --selftest
	$(FPC331_DIR)/vy-install-steps-selftest
	$(FPC331_DIR)/vy-install-hw-selftest --selftest
	$(FPC331_DIR)/vy-install-selftest --replay no-profile
	$(FPC331_DIR)/vy-install-selftest --replay verified-profile
	$(FPC331_DIR)/vy-install-selftest --replay no-report
	$(FPC331_DIR)/vy-install-selftest --replay disk-mismatch

build/vy-install-selftest: src/vy_install_selftest.lpr src/vy_install.pas src/vy_install_hw.pas src/vy_install_dlg.pas src/vy_install_view.pas src/vy_install_shell.pas
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -obuild/vy-install-selftest src/vy_install_selftest.lpr

build/vy-install-steps-selftest: tests/wsm_install_steps_selftest.lpr src/vy_install_dlg.pas src/vy_install_hw.pas src/vy_install.pas src/vy_ctrl.pas src/vy_wm.pas
	mkdir -p build
	$(FPC) $(FPCFLAGS) -FUbuild -Fu./src -obuild/vy-install-steps-selftest tests/wsm_install_steps_selftest.lpr

build/vy-install-hw-selftest: tests/vy_install_hw_selftest.lpr src/vy_install_dlg.pas src/vy_install_hw.pas src/vy_install.pas src/vy_ctrl.pas src/vy_wm.pas
	mkdir -p build
	$(FPC) $(FPCFLAGS) -FUbuild -Fu./src -obuild/vy-install-hw-selftest tests/vy_install_hw_selftest.lpr

clean:
	rm -rf build
