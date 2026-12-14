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
EXE ?= build/vyshnia-m0
SRC = src/vyshnia_m0.lpr src/vy_frame.pas src/vy_out.pas src/vy_scene.pas

.PHONY: all run selftest installer-replay installer-selftest-331 clean

all: $(EXE)

$(EXE): $(SRC)
	mkdir -p build
	$(FPC) $(FPCFLAGS) -FUbuild -Fusrc -o$(EXE) src/vyshnia_m0.lpr

run: $(EXE)
	$(EXE)

selftest: $(EXE) build/vy-install-selftest build/install-steps-selftest
	$(EXE) --selftest
	build/vy-install-selftest --selftest
	build/install-steps-selftest --selftest
	$(MAKE) installer-replay

installer-replay: build/vy-install-selftest
	build/vy-install-selftest --replay src/scenarios/installer-no-profile.replay
	build/vy-install-selftest --replay src/scenarios/installer-verified-profile.replay

installer-selftest-331:
	@test -n "$(FPC_TRUNK)" || (echo "FPC_TRUNK must point to FPC trunk 3.3.1" >&2; exit 2)
	@test "$($(FPC_TRUNK) -iV)" = "3.3.1" || (echo "Expected FPC 3.3.1, got $($(FPC_TRUNK) -iV)" >&2; exit 2)
	mkdir -p build
	$(FPC_TRUNK) $(FPCFLAGS) -FUbuild -Fusrc -obuild/vy-install-selftest src/vy_install_selftest.lpr
	$(FPC_TRUNK) $(FPCFLAGS) -FUbuild -Fusrc -obuild/install-steps-selftest tests/wsm_install_steps_selftest.lpr
	build/vy-install-selftest --selftest
	build/install-steps-selftest --selftest
	$(MAKE) installer-replay

build/install-steps-selftest: tests/wsm_install_steps_selftest.lpr src/wsm_install_steps.pas
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -obuild/install-steps-selftest tests/wsm_install_steps_selftest.lpr

build/vy-install-selftest: src/vy_install_selftest.lpr src/vy_install.pas src/vy_install_view.pas src/vy_install_shell.pas
	mkdir -p build
	$(FPC) $(FPCFLAGS) -Fu./src -obuild/vy-install-selftest src/vy_install_selftest.lpr

clean:
	rm -rf build
