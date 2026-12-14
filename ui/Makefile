# SPDX-License-Identifier: LicenseRef-Volnist
#
# Ядро єдиної UI-системи WSM, віха M0 (#948). Потрібен лише Free Pascal 3.2+,
# без LCL і без залежностей від віконної системи.
#
#   make          зібрати ui/build/vyshnia-m0
#   make run      показати еталонну сцену в терміналі
#   make selftest перевірки відсікання й формату

FPC ?= fpc
FPCFLAGS ?= -Mobjfpc -Sh -O2 -vewn
EXE ?= build/vyshnia-m0
SRC = src/vyshnia_m0.lpr src/vy_frame.pas src/vy_out.pas src/vy_scene.pas

.PHONY: all run selftest clean

all: $(EXE)

$(EXE): $(SRC)
	mkdir -p build
	$(FPC) $(FPCFLAGS) -FUbuild -Fusrc -o$(EXE) src/vyshnia_m0.lpr

run: $(EXE)
	$(EXE)

selftest: $(EXE) build/vy-install-selftest build/install-steps-selftest
	$(EXE) --selftest
	build/vy-install-selftest --selftest
	build/install-steps-selftest

build/install-steps-selftest: tests/wsm_install_steps_selftest.lpr src/wsm_install_steps.pas
	$(FPC) $(FPCFLAGS) -Fu./src -obuild/install-steps-selftest tests/wsm_install_steps_selftest.lpr

build/vy-install-selftest: src/vy_install_selftest.lpr src/vy_install.pas src/vy_install_view.pas
	$(FPC) $(FPCFLAGS) -Fu./src -obuild/vy-install-selftest src/vy_install_selftest.lpr

clean:
	rm -rf build
