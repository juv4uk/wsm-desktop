# SPDX-License-Identifier: LicenseRef-Volnist
#
# Ядро єдиної UI-системи WSM, віха M0 (#948). Потрібен лише Free Pascal 3.2+,
# без LCL і без залежностей від віконної системи.
#
#   make          зібрати ui/build/vyshnia-m0
#   make run      показати еталонну сцену в терміналі
#   make selftest перевірки відсікання й формату
#   make installer-selftest зібрати модель інсталятора на FPC trunk 3.3.1

FPC ?= fpc
FPCFLAGS ?= -Mobjfpc -Sh -O2 -vewn
EXE ?= build/vyshnia-m0
FPC_TRUNK ?= fpc
FPC_TRUNK_VERSION ?= 3.3.1
INSTALLER_SELFTEST ?= build/inst_selftest
SRC = src/vyshnia_m0.lpr src/vy_frame.pas src/vy_out.pas src/vy_scene.pas

.PHONY: all run selftest installer-selftest clean

all: $(EXE)

$(EXE): $(SRC)
	mkdir -p build
	$(FPC) $(FPCFLAGS) -FUbuild -Fusrc -o$(EXE) src/vyshnia_m0.lpr

run: $(EXE)
	$(EXE)

selftest: $(EXE)
	$(EXE) --selftest


# Окремий pure-FPC test runner моделі інсталятора. Не входить у runtime
# оболонки, не використовує LCL і вимагає саме pinned FPC trunk 3.3.1.
installer-selftest:
	@actual="$($(FPC_TRUNK) -iV)"; \
	if [ "$actual" != "$(FPC_TRUNK_VERSION)" ]; then \
	  echo "Потрібен FPC $(FPC_TRUNK_VERSION), отримано $actual"; exit 2; \
	fi
	mkdir -p build
	$(FPC_TRUNK) -Mobjfpc -Sh -O2 -vewn -Fusrc -FUbuild -o$(INSTALLER_SELFTEST) src/inst_selftest.lpr
	$(INSTALLER_SELFTEST) --selftest
	$(INSTALLER_SELFTEST) --replay expected/installer-no-profile.replay > build/installer-no-profile.actual
	diff -u expected/installer-no-profile.txt build/installer-no-profile.actual
	$(INSTALLER_SELFTEST) --replay expected/installer-verified-profile.replay > build/installer-verified-profile.actual
	diff -u expected/installer-verified-profile.txt build/installer-verified-profile.actual

clean:
	rm -rf build
