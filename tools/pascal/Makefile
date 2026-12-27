# SPDX-License-Identifier: LicenseRef-VOLNOSTI
#
# FPC is invoked with -Mfpc and -Sh; джерела самі тримають {$mode fpc}{$H+}
# (objfpc лишився тільки у фікстурах kistochka/compat), а -Sh тримає H+
# (ANSI strings) для файлів без директиви: без нього JSON-складач тихо
# обрізає на першому байті понад 127.
#
# Two targets, one source tree:
#   make          native binaries (x86_64-linux) - what the installer ships
#   make wasi     wasm32-wasip1 modules           - what the ecosystem shares
#
# The WASI target needs FPC 3.3.1 or newer with the wasip1 cross compiler.
# FPC 3.2.2 does not provide this cross compiler; this is a toolchain requirement.

FPC ?= fpc
FPCFLAGS ?= -Mfpc -Sh -O2 -vewn
# Еталон FPC у диференційних фікстурах іде з тими самими $(FPCFLAGS): у
# кожній фікстурі своя {$mode …}, тож -M на командному рядку режим не змінює.
# Виміряно в CI 27.12: п'ять комбінацій -Mobjfpc/-Mfpc дали той самий провал
# kernel_utf8_literal, а з тими самими прапорцями він проходив на abc44b8 —
# отже, причина була в байті літерала, а не в режимі. Фікстуру зроблено
# незалежною від цього (перевіряє лише вказівник), тож CODEGEN_FPCFLAGS
# просто дорівнює FPCFLAGS.
CODEGEN_FPCFLAGS ?= $(FPCFLAGS)
# -FcUTF8: кодова сторінка AnsiString-літералів. Кісточка тримає 24
# повідомлення в PAnsiChar-сталях; без цього прапорця FPC 3.2.2 зашиває їх
# через системну сторінку й під LC_ALL=C дає '?' замість українського тексту,
# а tests/module_pool_limit.sh шукає саме текст.
KISTOCHKA_FPCFLAGS ?= -Mfpc -Sh -O2 -vewn -FcUTF8
# Самотести й grammar-check Кісточки - теж FPC mode: джерела в {$mode fpc},
# тож прапорці не вмикають ObjFPC.
KISTOCHKA_TEST_FPCFLAGS ?= -Mfpc -Sh -O2 -vewn
BAZAR_CACHE_INDEX ?=
TARGETS = wsm-hwcheck wsm-classify wsm-partition wsm-profile wsm-preflight wsm-install bazar

# wasip1, not `wasi`: the target was renamed upstream in 2025 to leave room for
# wasip2, and `-T wasi` now fails with "doesn't support target wasm32-wasi".
WASIFPC ?= ppcrosswasm32
# -dWSM_WASI is what makes the WASI configuration a real configuration. Without
# it the {$ifdef WSM_WASI} guards in wsm_classify.pas, wsm_partition.pas and
# wsm_profile.pas are excluded from *both* builds: `make wasi` would compile the
# argv branch, the module would import args_get, and wasi-capabilities.json would
# describe a configuration nothing produces. The native target passes no -d, so it
# keeps argv[1].
WASIFLAGS ?= -Twasip1 -Pwasm32 -Mfpc -Sh -Xe -XX -k--gc-sections -O2 -vewn -dWSM_WASI
WASITARGETS = $(TARGETS:%=%.wasm)
NARINFO_BINARY = ../../build/fpc/wsm-narinfo-to-release-urls

all: $(TARGETS)

wsm-hwcheck: wsm_hwcheck.pas
	$(FPC) $(FPCFLAGS) -owsm-hwcheck wsm_hwcheck.pas

wsm-classify: wsm_classify.pas wsm_utf8_locale.pas
	$(FPC) $(FPCFLAGS) -owsm-classify wsm_classify.pas

wsm-partition: wsm_partition.pas wsm_utf8_locale.pas
	$(FPC) $(FPCFLAGS) -owsm-partition wsm_partition.pas

# Класифікація кожного Integer в активному Pascal-корпусі (issue #3414).
# У {$mode fpc} Integer — 16 біт, у {$mode objfpc} — 32; компілятор мовчить.
# Вхід — перелік відстежуваних файлів: git ls-files … | sort | ./wsm-integer-inventory
# -FcUTF8: українські назви ролей і типів у виводі мусять бути UTF-8, а не '?'.
wsm-integer-inventory: wsm_integer_inventory.pas
	$(FPC) $(FPCFLAGS) -FcUTF8 -owsm-integer-inventory wsm_integer_inventory.pas

bazar: bazar.pas bazar_build.pas bazar_hardware.pas bazar_system_decl.pas bazar_system_build.pas bazar_system_profile.pas bazar_selftest.pas bazar_cpu_build.pas bazar_cpu_isa.pas wsm_utf8_locale.pas bazar_nar.pas bazar_sha256.pas bazar_dependencies.pas bazar_narinfo.pas bazar_guix_signature.pas bazar_trust_store.pas bazar_trust.pas bazar_trust_bridge.pas bazar_manager.pas bazar_system_manifest.pas bazar_system_interface.pas bazar_system_hwfmt.pas bazar_system_generation.pas bazar_kistochka_build.pas bazar_system_config.pas ../../ui/src/vy_card.pas bazar_install_plan.pas bazar_system_image.pas wsm_install_system.pas wsm_gpt_image.pas wsm_fat32.pas wsm_esp_image.pas wsm_komora_write.pas wsm_komora_image.pas wsm_komora_read.pas wsm_komora_build.pas wsm_komora_walk.pas wsm_komora_types.pas wsm_sha256.pas
	$(FPC) $(FPCFLAGS) -Fu../../ui/src -obazar bazar.pas
bazar-sign: bazar_sign.pas bazar_guix_signature.pas bazar_narinfo.pas bazar_sha256.pas
	$(FPC) $(FPCFLAGS) -obazar-sign bazar_sign.pas

# Канонічний маніфест покоління системи Bazar.
# Маніфесту потрібна лише граматика ID пакета (vy_package_id), не картка пакета.
bazar-manifest: bazar_manifest_tool.pas bazar_manifest.pas bazar_nar.pas bazar_sha256.pas bazar_narinfo.pas ../../ui/src/vy_package_id.pas
	$(FPC) $(FPCFLAGS) -Fu../../ui/src -obazar-manifest bazar_manifest_tool.pas

bazar-manifest-selftest: bazar_manifest_selftest.pas bazar_manifest.pas ../../ui/src/vy_package_id.pas
	$(FPC) $(FPCFLAGS) -Fu../../ui/src -obazar-manifest-selftest bazar_manifest_selftest.pas
	./bazar-manifest-selftest

# Граматика ID пакета: чиста перевірка рядка, без LCL і без картки.
bazar-package-id-selftest: bazar_package_id_selftest.pas ../../ui/src/vy_package_id.pas
	$(FPC) $(FPCFLAGS) -Fu../../ui/src -obazar-package-id-selftest bazar_package_id_selftest.pas
	./bazar-package-id-selftest
bazar-source-selftest: bazar_source_selftest.pas bazar_source.pas bazar_xz.pas bazar_crc.pas bazar_manifest.pas bazar_manager.pas bazar_nar.pas bazar_sha256.pas bazar_dependencies.pas bazar_narinfo.pas bazar_narinfo_render.pas bazar_guix_signature.pas bazar_trust_store.pas bazar_trust.pas bazar_trust_bridge.pas ../../ui/src/vy_card.pas
	$(FPC) $(FPCFLAGS) -Fu../../ui/src -obazar-source-selftest bazar_source_selftest.pas
	./bazar-source-selftest

bazar-xz-selftest: bazar_xz_selftest.pas bazar_xz.pas bazar_crc.pas bazar_xz_fixtures.inc bazar_sha256.pas
	$(FPC) $(FPCFLAGS) -obazar-xz-selftest bazar_xz_selftest.pas
	./bazar-xz-selftest

bazar-source: bazar_source_tool.pas bazar_source.pas bazar_xz.pas bazar_crc.pas bazar_manifest.pas bazar_manager.pas bazar_nar.pas bazar_sha256.pas bazar_dependencies.pas bazar_narinfo.pas bazar_guix_signature.pas bazar_trust_store.pas bazar_trust.pas bazar_trust_bridge.pas ../../ui/src/vy_card.pas
	$(FPC) $(FPCFLAGS) -Fu../../ui/src -obazar-source bazar_source_tool.pas

# Збірка системи з декларації (ADR 0049, крок 1): декларація -> усі пакети з
# джерел у сховище -> NAR, narinfo, index.txt і system.manifest у теці кешу.
# Самотест справді збирає крихітний пакет FPC і перевіряє кеш bazar-source.
bazar-system-build-selftest: bazar_system_build_selftest.pas bazar_system_build.pas bazar_system_decl.pas bazar_system_manifest.pas bazar_system_interface.pas bazar_system_hwfmt.pas bazar_build.pas bazar_cpu_build.pas bazar_cpu_isa.pas bazar_manager.pas bazar_nar.pas bazar_sha256.pas bazar_dependencies.pas bazar_narinfo.pas bazar_narinfo_render.pas bazar_guix_signature.pas bazar_trust_store.pas bazar_trust.pas bazar_trust_bridge.pas wsm_utf8_locale.pas ../../ui/src/vy_card.pas ../../ui/src/vy_package_id.pas bazar-source
	$(FPC) $(FPCFLAGS) -Fu../../ui/src -obazar-system-build-selftest bazar_system_build_selftest.pas
	WSM_REQUIRE_FPC=1 FPC=$(FPC) ./bazar-system-build-selftest


wsm-gpt-image-selftest: wsm_gpt_image_selftest.pas wsm_gpt_image.pas bazar_sha256.pas
	$(FPC) $(FPCFLAGS) -owsm-gpt-image-selftest wsm_gpt_image_selftest.pas
	./wsm-gpt-image-selftest

wsm-sha256-selftest: wsm_sha256_selftest.pas wsm_sha256.pas bazar_sha256.pas
	$(FPC) $(FPCFLAGS) -owsm-sha256-selftest wsm_sha256_selftest.pas
	./wsm-sha256-selftest

wsm-komora-types-selftest: wsm_komora_types_selftest.pas wsm_komora_types.pas wsm_sha256.pas bazar_sha256.pas
	$(FPC) $(FPCFLAGS) -owsm-komora-types-selftest wsm_komora_types_selftest.pas
	./wsm-komora-types-selftest

wsm-komora-selftest: wsm_komora_selftest.pas wsm_komora_read.pas wsm_komora_build.pas wsm_komora_walk.pas wsm_komora_fixture.pas wsm_komora_types.pas wsm_sha256.pas
	$(FPC) $(FPCFLAGS) -owsm-komora-selftest wsm_komora_selftest.pas
	./wsm-komora-selftest

wsm-komora: wsm_komora_tool.pas wsm_komora_read.pas wsm_komora_build.pas wsm_komora_walk.pas wsm_komora_fixture.pas wsm_komora_write.pas wsm_komora_image.pas wsm_komora_types.pas wsm_sha256.pas wsm_gpt_image.pas wsm_komora_cache.pas bazar_source.pas bazar_xz.pas bazar_crc.pas bazar_manifest.pas bazar_manager.pas bazar_nar.pas bazar_sha256.pas bazar_dependencies.pas bazar_narinfo.pas bazar_guix_signature.pas bazar_trust_store.pas bazar_trust.pas bazar_trust_bridge.pas ../../ui/src/vy_card.pas
	$(FPC) $(FPCFLAGS) -Fu../../ui/src -owsm-komora wsm_komora_tool.pas

wsm-komora-write-selftest: wsm_komora_write_selftest.pas wsm_komora_read.pas wsm_komora_build.pas wsm_komora_walk.pas wsm_komora_fixture.pas wsm_komora_write.pas wsm_komora_image.pas wsm_komora_types.pas wsm_sha256.pas wsm_gpt_image.pas
	$(FPC) $(FPCFLAGS) -owsm-komora-write-selftest wsm_komora_write_selftest.pas
	./wsm-komora-write-selftest

wsm-komora-commit-selftest: wsm_komora_commit_selftest.pas wsm_komora_commit.pas wsm_komora_read.pas wsm_komora_write.pas wsm_komora_walk.pas wsm_komora_types.pas wsm_sha256.pas
	$(FPC) $(FPCFLAGS) -owsm-komora-commit-selftest wsm_komora_commit_selftest.pas
	./wsm-komora-commit-selftest

wsm-fat32-selftest: wsm_fat32_selftest.pas wsm_fat32.pas bazar_sha256.pas
	$(FPC) $(FPCFLAGS) -owsm-fat32-selftest wsm_fat32_selftest.pas
	./wsm-fat32-selftest

wsm-gpt-image: wsm_gpt_image_tool.pas wsm_gpt_image.pas wsm_fat32.pas wsm_esp_image.pas bazar_sha256.pas
	$(FPC) $(FPCFLAGS) -owsm-gpt-image wsm_gpt_image_tool.pas
bazar-install-plan-selftest: bazar_install_plan_selftest.pas bazar_install_plan.pas bazar_sha256.pas
	$(FPC) $(FPCFLAGS) -obazar-install-plan-selftest bazar_install_plan_selftest.pas
	./bazar-install-plan-selftest

# Образ системи з покоління (ADR 0049, #3530): план із system.manifest, згода, запис
# у тимчасовий образ. Нічого поза TMP не чіпає.
bazar-system-image-selftest: bazar_system_image_selftest.pas bazar_system_image.pas bazar_install_plan.pas bazar_system_manifest.pas bazar_system_hwfmt.pas bazar_sha256.pas bazar_nar.pas bazar_narinfo.pas wsm_install_system.pas ../../ui/src/vy_card.pas
	$(FPC) $(FPCFLAGS) -Fu../../ui/src -obazar-system-image-selftest bazar_system_image_selftest.pas
	./bazar-system-image-selftest

bazar-hex-selftest: bazar_hex_selftest.pas bazar_hex.pas
	$(FPC) $(FPCFLAGS) -obazar-hex-selftest bazar_hex_selftest.pas
	./bazar-hex-selftest

bazar-cpu-isa-selftest: bazar_cpu_isa_selftest.pas bazar_cpu_isa.pas
	$(FPC) $(FPCFLAGS) -obazar-cpu-isa-selftest bazar_cpu_isa_selftest.pas
	./bazar-cpu-isa-selftest

# Блок "реальний компілятор" бере fpc зі змінної FPC або з PATH; без нього SKIP,
# а WSM_REQUIRE_FPC=1 робить відсутність компілятора помилкою.
bazar-cpu-build-selftest: bazar_cpu_build_selftest.pas bazar_cpu_build.pas bazar_sha256.pas bazar_nar.pas
	$(FPC) $(FPCFLAGS) -obazar-cpu-build-selftest bazar_cpu_build_selftest.pas
	WSM_REQUIRE_FPC=1 FPC=$(FPC) ./bazar-cpu-build-selftest

# H3: збирає baseline (SSE2) і v3 (AVX2) hot-loop з FPC -al, перевіряє машинний код
# через objdump, запускає v3 лише коли спільний ISA хоста >= v3. Потрібні fpc і objdump.
wsm-cpu-bench: wsm_cpu_bench.pas wsm_cpu_bench_child.pas bazar_cpu_build.pas bazar_cpu_isa.pas bazar_nar.pas bazar_sha256.pas
	$(FPC) $(FPCFLAGS) -owsm-cpu-bench wsm_cpu_bench.pas

wsm-cpu-bench-selftest: wsm-cpu-bench
	./wsm-cpu-bench --selftest --fpc $(FPC)

wsm-profile: wsm_profile.pas wsm_utf8_locale.pas
	$(FPC) $(FPCFLAGS) -owsm-profile wsm_profile.pas

wsm-preflight: wsm_preflight.pas
	$(FPC) $(FPCFLAGS) -owsm-preflight wsm_preflight.pas

install-selftest: wsm-install wsm_install_selftest.pas
	$(FPC) $(FPCFLAGS) -owsm-install-selftest wsm_install_selftest.pas
	./wsm-install-selftest ./wsm-install

wsm-install: wsm_install.pas wsm_utf8_locale.pas
	$(FPC) $(FPCFLAGS) -owsm-install wsm_install.pas

# Локальний звіт про відставання гілки; читає лише наявні Git refs.
bazar-sha256-selftest: bazar_sha256_selftest.pas bazar_sha256.pas
	$(FPC) $(FPCFLAGS) -obazar-sha256-selftest bazar_sha256_selftest.pas
	./bazar-sha256-selftest

bazar-nar-selftest: bazar_nar_selftest.pas bazar_nar.pas bazar_sha256.pas
	$(FPC) $(FPCFLAGS) -obazar-nar-selftest bazar_nar_selftest.pas
	./bazar-nar-selftest

bazar-guix-signature-selftest: bazar_guix_signature_selftest.pas bazar_guix_signature.pas bazar_sha256.pas bazar_nar.pas
	$(FPC) $(FPCFLAGS) -obazar-guix-signature-selftest bazar_guix_signature_selftest.pas
bazar-sign-selftest: bazar_guix_signature_sign_selftest.pas bazar_guix_signature.pas bazar_narinfo.pas bazar_sha256.pas
	$(FPC) $(FPCFLAGS) -obazar-sign-selftest bazar_guix_signature_sign_selftest.pas
	./bazar-sign-selftest

bazar-trust-selftest: bazar_trust_store_selftest.pas bazar_trust_store.pas bazar_nar.pas bazar_sha256.pas
	$(FPC) $(FPCFLAGS) -obazar-trust-selftest bazar_trust_store_selftest.pas
	./bazar-trust-selftest

bazar-trust-level-selftest: bazar_trust_selftest.pas bazar_trust.pas
	$(FPC) $(FPCFLAGS) -obazar-trust-level-selftest bazar_trust_selftest.pas
	./bazar-trust-level-selftest

bazar-trust-bridge-selftest: bazar_trust_bridge_selftest.pas bazar_trust_bridge.pas bazar_trust.pas
	$(FPC) $(FPCFLAGS) -obazar-trust-bridge-selftest bazar_trust_bridge_selftest.pas
	./bazar-trust-bridge-selftest

wsm-partition-selftest: wsm_partition.pas
	$(FPC) $(FPCFLAGS) -owsm-partition wsm_partition.pas
	./wsm-partition --selftest

wsm-classify-selftest: wsm_classify.pas ../../tests/fixtures/hardware/denys-gx3211-observed.json
	$(FPC) $(FPCFLAGS) -owsm-classify wsm_classify.pas
	./wsm-classify --selftest
	@set -eu; report=$$(mktemp); trap 'rm -f "$$report"' EXIT; \
	  ./wsm-classify ../../tests/fixtures/hardware/denys-gx3211-observed.json > "$$report"; \
	  grep -q '"CERTIFIED":0' "$$report"; \
	  grep -q '"subsystem":"graphics","level":"UNKNOWN"' "$$report"; \
	  grep -q '"subsystem":"input","level":"UNKNOWN"' "$$report"; \
	  echo 'C-SKY fixture: CERTIFIED=0, graphics=UNKNOWN, input=UNKNOWN'

# Самотест чистих функцій wsm-hwcheck (CategoryOf, JsonEscape, ArchitectureName):
# жодного читання sysfs, тож він проходить і без PCI-шини.
wsm-hwcheck-selftest: wsm_hwcheck.pas
	$(FPC) $(FPCFLAGS) -owsm-hwcheck wsm_hwcheck.pas
	./wsm-hwcheck --selftest

# Самотест чистих функцій WASI-гілки wsm-preflight (IsMountPoint, CheckIsa):
# жодного читання диска, /proc і середовища. Збирається з -dWSM_WASI, бо
# перевіряє саме цю гілку, і з -dWSM_SELFTEST - символом, якого не визначає
# жодне з двох збирань, що їх описує wasi-capabilities.json. Тому самотест не
# додає ні нативній, ні WASI-конфігурації жодного імпорту.
wsm-preflight-selftest: wsm_preflight.pas
	$(FPC) $(FPCFLAGS) -dWSM_WASI -dWSM_SELFTEST -owsm-preflight-selftest wsm_preflight.pas
	./wsm-preflight-selftest --selftest

bazar-dependencies-selftest: bazar_dependencies_selftest.pas bazar_dependencies.pas ../../ui/src/vy_card.pas
	$(FPC) $(FPCFLAGS) -Fu../../ui/src -obazar-dependencies-selftest bazar_dependencies_selftest.pas
	./bazar-dependencies-selftest

bazar-manager-gc-selftest: bazar_manager_gc_selftest.pas bazar_manager.pas bazar_nar.pas bazar_sha256.pas bazar_dependencies.pas bazar_narinfo.pas bazar_guix_signature.pas bazar_trust_store.pas bazar_trust.pas bazar_trust_bridge.pas ../../ui/src/vy_card.pas
	$(FPC) $(FPCFLAGS) -Fu../../ui/src -obazar-manager-gc-selftest bazar_manager_gc_selftest.pas
	./bazar-manager-gc-selftest

bazar-manager-list-selftest: bazar_manager_list_selftest.pas bazar_manager.pas bazar_nar.pas bazar_sha256.pas bazar_dependencies.pas bazar_narinfo.pas bazar_guix_signature.pas bazar_trust_store.pas bazar_trust.pas bazar_trust_bridge.pas ../../ui/src/vy_card.pas
	$(FPC) $(FPCFLAGS) -Fu../../ui/src -obazar-manager-list-selftest bazar_manager_list_selftest.pas
	./bazar-manager-list-selftest

# Детермінований опис покоління: реальний index.txt береться з bazar-cache.
bazar-system-manifest-selftest: bazar_system_manifest_selftest.pas bazar_system_manifest.pas bazar_system_hwfmt.pas bazar_system_config.pas ../../ui/src/vy_card.pas
	$(FPC) $(FPCFLAGS) -Fu../../ui/src -obazar-system-manifest-selftest bazar_system_manifest_selftest.pas
	@if [ -n "$(BAZAR_CACHE_INDEX)" ]; then \
	  ./bazar-system-manifest-selftest "$(BAZAR_CACHE_INDEX)"; \
	else \
	  ./bazar-system-manifest-selftest; \
	fi

# Декларація системи (bazar/system.wsm, ADR 0049): розбір, порядок ключів, відмови.
bazar-system-decl-selftest: bazar_system_decl_selftest.pas bazar_system_decl.pas bazar_system_manifest.pas bazar_system_hwfmt.pas ../../ui/src/vy_card.pas
	$(FPC) $(FPCFLAGS) -Fu../../ui/src -obazar-system-decl-selftest bazar_system_decl_selftest.pas
	./bazar-system-decl-selftest

# Профіль заліза машини (hardware.manifest, ADR 0050, крок 1; #3531): проба з
# фікстур /proc/cpuinfo, розбір, канонічний запис, відмови. Решта джерел —
# тимчасові файли /sys, /etc і звіту ядра, тож хост не потрібен.
bazar-hardware-selftest: bazar_hardware_selftest.pas bazar_hardware.pas bazar_cpu_isa.pas ../../ui/src/vy_card.pas
	$(FPC) $(FPCFLAGS) -Fu../../ui/src -obazar-hardware-selftest bazar_hardware_selftest.pas
	./bazar-hardware-selftest
# Інтерфейс покоління (ADR 0050, п.4): блок interface.* і його digest.
bazar-system-interface-selftest: bazar_system_interface_selftest.pas bazar_system_interface.pas bazar_system_manifest.pas bazar_system_config.pas bazar_sha256.pas ../../ui/src/vy_card.pas
	$(FPC) $(FPCFLAGS) -Fu../../ui/src -obazar-system-interface-selftest bazar_system_interface_selftest.pas
	./bazar-system-interface-selftest

# Драйвер як окремий пакет покоління (ADR 0050, крок 4; #3531): декларація з
# device.N/driver.N збирає драйвер із його теки в сховище та кеш, зламаний
# драйвер і справжній drivers/xhci (модулі в дереві ядра) відмовляють із
# причиною. Самотест справді кличе FPC.
.PHONY: bazar-driver-package-selftest
bazar-driver-package-selftest: bazar_driver_package_selftest.pas bazar_system_build.pas bazar_system_decl.pas bazar_system_manifest.pas bazar_system_interface.pas bazar_system_hwfmt.pas bazar_build.pas bazar_cpu_build.pas bazar_cpu_isa.pas bazar_manager.pas bazar_nar.pas bazar_sha256.pas bazar_dependencies.pas bazar_narinfo.pas bazar_narinfo_render.pas bazar_guix_signature.pas bazar_trust_store.pas bazar_trust.pas bazar_trust_bridge.pas wsm_utf8_locale.pas ../../ui/src/vy_card.pas ../../ui/src/vy_package_id.pas
	$(FPC) $(FPCFLAGS) -Fu../../ui/src -obazar-driver-package-selftest bazar_driver_package_selftest.pas
	WSM_REQUIRE_FPC=1 FPC=$(FPC) ./bazar-driver-package-selftest

# Залізо в декларації (ADR 0050): заявлений рівень CPU проти класу машини.
bazar-system-hw-selftest: bazar_system_hw_selftest.pas bazar_system_hw.pas bazar_cpu_isa.pas
	$(FPC) $(FPCFLAGS) -obazar-system-hw-selftest bazar_system_hw_selftest.pas
	./bazar-system-hw-selftest
# Активація покоління: профіль із симлінками на пакети активного покоління.
bazar-system-profile-selftest: bazar_system_profile_selftest.pas bazar_system_profile.pas bazar_system_generation.pas bazar_system_manifest.pas bazar_system_hwfmt.pas bazar_system_config.pas ../../ui/src/vy_card.pas
	$(FPC) $(FPCFLAGS) -Fu../../ui/src -obazar-system-profile-selftest bazar_system_profile_selftest.pas
	./bazar-system-profile-selftest

# Кісточка як бекенд збірки Bazar: розпізнавання компілятора й відмови.
bazar-kistochka-build-selftest: bazar_kistochka_build_selftest.pas bazar_kistochka_build.pas bazar_cpu_build.pas
	$(FPC) $(FPCFLAGS) -obazar-kistochka-build-selftest bazar_kistochka_build_selftest.pas
	./bazar-kistochka-build-selftest

# Покоління системи: збереження, перемикання, відкат у тимчасовому каталозі.
bazar-system-generation-selftest: bazar_system_generation_selftest.pas bazar_system_generation.pas
	$(FPC) $(FPCFLAGS) -obazar-system-generation-selftest bazar_system_generation_selftest.pas
	./bazar-system-generation-selftest

# Типові налаштування покоління (ADR 0049, крок 5): декларація, канонічний
# блок, config-digest, читання активного покоління й недоторканість
# /var/lib/vyshnia/settings.conf при відкаті.
bazar-system-config-selftest: bazar_system_config_selftest.pas bazar_system_config.pas bazar_system_manifest.pas bazar_system_hwfmt.pas bazar_system_generation.pas ../../ui/src/vy_card.pas
	$(FPC) $(FPCFLAGS) -Fu../../ui/src -obazar-system-config-selftest bazar_system_config_selftest.pas
	./bazar-system-config-selftest

bazar-narinfo-selftest: bazar_narinfo_selftest.pas bazar_narinfo.pas
	$(FPC) $(FPCFLAGS) -obazar-narinfo-selftest bazar_narinfo_selftest.pas
	./bazar-narinfo-selftest

bazar-narinfo-render-selftest: bazar_narinfo_render_selftest.pas bazar_narinfo_render.pas bazar_narinfo.pas bazar_nar.pas bazar_sha256.pas
	$(FPC) $(FPCFLAGS) -obazar-narinfo-render-selftest bazar_narinfo_render_selftest.pas
	./bazar-narinfo-render-selftest

repro-compare: wsm_repro_compare.pas bazar_sha256.pas
	$(FPC) $(FPCFLAGS) -owsw-repro-compare wsm_repro_compare.pas

.PHONY: latunka-selftest
latunka-selftest: latunka.pas latunka_selftest.pas
	$(FPC) $(FPCFLAGS) -Fu. -olatunka-selftest-bin latunka_selftest.pas
	./latunka-selftest-bin

.PHONY: apchxi-selftest
apchxi-selftest: apchxi.pas apchxi_selftest.pas
	$(FPC) $(FPCFLAGS) -Fu. -oapchxi-selftest-bin apchxi_selftest.pas
	./apchxi-selftest-bin

# Профіль текстового подання: єдине джерело машинних ID (#2411, вказівка
# власника - увесь текст системи Unicode, UTF-8).
latynka-selftest: wsm_latynka.pas
	$(FPC) $(FPCFLAGS) -owsw-latynka wsm_latynka.pas
	./wsw-latynka --selftest

wsm-gen-vyshneva-theme-selftest: wsm_gen_vyshneva_theme.pas
	$(FPC) $(FPCFLAGS) -owsm-gen-vyshneva-theme wsm_gen_vyshneva_theme.pas
	./wsm-gen-vyshneva-theme --check

profile-slug-selftest: wsm_profile_slug.pas
	$(FPC) $(FPCFLAGS) -owsw-profile-slug wsm_profile_slug.pas
	@set -e; d=$$(mktemp -d); trap 'rm -rf "$$d"' EXIT; \
	mkdir -p "$$d/vendor/model"; \
	printf '{"profile":{"slug":"vendor/model"}}' > "$$d/ok.json"; \
	printf '{"profile":{"slug":"wrong/slug"}}' > "$$d/bad.json"; \
	[ -z "$$(./wsw-profile-slug "$$d/ok.json" "$$d/vendor/model" "$$d")" ] || { echo 'збіг slug відхилено'; exit 1; }; \
	./wsw-profile-slug "$$d/bad.json" "$$d/vendor/model" "$$d" | grep -q 'does not match' || { echo 'розбіжність slug пропущено'; exit 1; }; \
	./wsw-profile-slug "$$d/ok.json" "$$d/nope" "$$d" | grep -q 'outside the profiles root' || { echo 'неіснуючу теку пропущено'; exit 1; }
	@echo "slug доказів: 3 випадки пройдено"

pascal-subset-selftest: wsm_pascal_subset.pas
	$(FPC) $(FPCFLAGS) -owsw-pascal-subset wsm_pascal_subset.pas
	./wsw-pascal-subset ../../ui/src pascal-subset-baseline.txt

profile-problems-selftest: wsm_profile_problems.pas
	$(FPC) $(FPCFLAGS) -owsw-profile-problems wsm_profile_problems.pas
	@set -e; \
	ok='{"verified_functions":[{"status":"pass"}],"artifacts":[{"path":"a.json","kind":"wsm-hwcheck-report"}]}'; \
	np='{"verified_functions":[{"status":"not-assessed"}],"artifacts":[{"path":"a.json","kind":"wsm-hwcheck-report"}]}'; \
	dup='{"verified_functions":[{"status":"pass"}],"artifacts":[{"path":"a.json","kind":"wsm-hwcheck-report"},{"path":"a.json","kind":"x"}]}'; \
	two='{"verified_functions":[{"status":"pass"}],"artifacts":[{"path":"a.json","kind":"wsm-hwcheck-report"},{"path":"b.json","kind":"wsm-hwcheck-report"}]}'; \
	chk() { echo "$$1" > /tmp/pp.json; ./wsw-profile-problems /tmp/pp.json; }; \
	[ "$$(chk "$$ok")" = "OK" ] || { echo 'валідні докази не прийнято'; exit 1; }; \
	chk "$$np"  | grep -q 'no function passed' || { echo 'гіпотезу не відхилено'; exit 1; }; \
	chk "$$dup" | grep -q 'duplicate artifact path' || { echo 'дубль шляху не відхилено'; exit 1; }; \
	chk "$$two" | grep -q 'exactly one wsm-hwcheck-report' || { echo 'два звіти не відхилено'; exit 1; }; \
	echo "докази: 4 випадки пройдено"

app-contract-selftest: wsm_app_contract.pas
	$(FPC) $(FPCFLAGS) -owsw-app-contract wsm_app_contract.pas
	./wsw-app-contract ../../ui/src app-frame-baseline.txt

artifact-hash-selftest: wsm_artifact_hash.pas bazar_sha256.pas
	$(FPC) $(FPCFLAGS) -owsw-artifact-hash wsm_artifact_hash.pas
	@set -e; d=$$(mktemp -d); trap 'rm -rf "$$d"' EXIT; \
	printf 'вміст' > "$$d/a.json"; \
	h=$$(sha256sum "$$d/a.json" | cut -d' ' -f1); \
	printf '{"artifacts":[{"path":"a.json","sha256":"%s"}]}' "$$h" > "$$d/ok.json"; \
	[ "$$(./wsw-artifact-hash "$$d/ok.json" "$$d")" = "OK" ] || { echo 'правильний хеш не прийнято'; exit 1; }; \
	printf '{"artifacts":[{"path":"a.json","sha256":"%064d"}]}' 0 > "$$d/bad.json"; \
	./wsw-artifact-hash "$$d/bad.json" "$$d" | grep -q 'sha256 mismatch' || { echo 'підміну не помічено'; exit 1; }; \
	printf '{"artifacts":[{"path":"nope.json","sha256":"%s"}]}' "$$h" > "$$d/miss.json"; \
	./wsw-artifact-hash "$$d/miss.json" "$$d" | grep -q 'missing on disk' || { echo 'відсутність не помічено'; exit 1; }; \
	echo "звірка байтів: 3 випадки пройдено"

safe-path-selftest: wsm_safe_path.pas
	$(FPC) $(FPCFLAGS) -owsw-safe-path wsm_safe_path.pas
	@set -e; \
	[ -z "$$(./wsw-safe-path evidence.json x)" ] || { echo 'безпечний шлях відхилено'; exit 1; }; \
	[ -z "$$(./wsw-safe-path a/b/c.json x)" ] || { echo 'вкладений шлях відхилено'; exit 1; }; \
	./wsw-safe-path /etc/passwd x | grep -q 'not a safe' || { echo 'абсолютний шлях пропущено'; exit 1; }; \
	./wsw-safe-path ../x x | grep -q 'not a safe' || { echo 'траверсал пропущено'; exit 1; }; \
	./wsw-safe-path a//b x | grep -q 'not a safe' || { echo 'порожня частка пропущена'; exit 1; }; \
	./wsw-safe-path a/b/ x | grep -q 'not a safe' || { echo 'хвостовий слеш пропущено'; exit 1; }; \
	echo "перевірка шляхів: 6 випадків пройдено"

validate-selection-selftest: wsm_validate_selection.pas
	$(FPC) $(FPCFLAGS) -owsw-validate-selection wsm_validate_selection.pas
	@set -e; \
	ok='{"disk":"/dev/sda","hostname":"wsm","username":"root","root_label":"WSM","efi_label":"EFI","locale":"uk_UA.UTF-8","timezone":"Europe/Kyiv"}'; \
	bad='{"disk":"sda","hostname":"wsm","username":"root","root_label":"WSM","efi_label":"EFI","locale":"uk_UA.UTF-8","timezone":"Europe/Kyiv"}'; \
	loc='{"disk":"/dev/sda","hostname":"wsm","username":"root","root_label":"WSM","efi_label":"EFI","locale":"u_UA.UTF-8","timezone":"Europe/Kyiv"}'; \
	col='{"disk":"/dev/sda","hostname":"wsm","username":"root","root_label":"WSM","efi_label":"WSM","locale":"uk_UA.UTF-8","timezone":"Europe/Kyiv"}'; \
	check() { echo "$$1" > /tmp/sel.json; ./wsw-validate-selection /tmp/sel.json; }; \
	[ "$$(check "$$ok")" = "OK" ] || { echo 'валідний вибір не пройшов'; exit 1; }; \
	check "$$bad" | grep -q 'selection.disk' || { echo 'диск не відхилено'; exit 1; }; \
	check "$$loc" | grep -q 'selection.locale' || { echo 'локаль не відхилено'; exit 1; }; \
	check "$$col" | grep -q 'selection.label_collision' || { echo 'збіг міток не відхилено'; exit 1; }; \
	echo "перевірка вибору: 4 випадки пройдено"

build-plan-selftest: wsm_build_plan.pas wsm_canonical.pas bazar_sha256.pas
	$(FPC) $(FPCFLAGS) -owsw-build-plan wsm_build_plan.pas
	for f in ../../tests/fixtures/hardware/*.json; do \
	  ./wsw-build-plan $$f > /dev/null || exit 1; \
	done
	@echo "план складено для всіх фікстур"

summarize-report-selftest: wsm_summarize_report.pas wsm_canonical.pas
	$(FPC) $(FPCFLAGS) -owsw-summarize-report wsm_summarize_report.pas
	@echo "звіт: $$(./wsw-summarize-report ../../tests/fixtures/hardware/complete-machine.json | head -1)"

canonical-json-selftest: wsm_canonical_json.pas
	$(FPC) $(FPCFLAGS) -owsm-canonical-json wsm_canonical_json.pas
	./wsm-canonical-json --selftest

wsm-pascal-sources: wsm_pascal_sources.pas
	$(FPC) $(FPCFLAGS) -owsm-pascal-sources wsm_pascal_sources.pas

# Українська проєкція ALGO v2.0. Самотест також створює реальний
# FPC-вхідний файл: перевіряємо не лише текст перекладача, а й компіляцію
# його результату тим самим FPC, який використовує система.
wsm-gen-uk-ide: wsm_gen_uk_ide.pas
	$(FPC) $(FPCFLAGS) -owsm-gen-uk-ide wsm_gen_uk_ide.pas

wsm-uk-ide-selftest: wsm-gen-uk-ide ../../ui/fp/uk-ide.tsv ../../ui/fp/uk-ide.sed
	./wsm-gen-uk-ide --selftest ../../ui/fp/uk-ide.tsv ../../ui/fp/uk-ide.sed

wsm-pascal-ua-selftest: wsm_pascal_ua_selftest.pas wsm_pascal_ua.pas
	$(FPC) $(FPCFLAGS) -Fu. -owsm-pascal-ua-selftest wsm_pascal_ua_selftest.pas
	./wsm-pascal-ua-selftest
	$(FPC) $(FPCFLAGS) -owsm-pascal-ua-smoke wsm_pascal_ua_smoke.generated.pas
	./wsm-pascal-ua-smoke

wsm-branch-freshness: wsm_branch_freshness.pas
	$(FPC) $(FPCFLAGS) -owsm-branch-freshness wsm_branch_freshness.pas

wsm-branch-freshness-selftest: wsm-branch-freshness
	./wsm-branch-freshness --selftest

# Нативний FPC-перетворювач narinfo для Release assets; без Python і мережі.
narinfo-tool: $(NARINFO_BINARY)

$(NARINFO_BINARY): wsm_narinfo_to_release_urls.pas
	mkdir -p ../../build/fpc
	$(FPC) $(FPCFLAGS) -FU../../build/fpc -FE../../build/fpc -o$@ $<

narinfo-selftest: narinfo-tool
	$(NARINFO_BINARY) --selftest

# FPC parser for WebAssembly Core Module import declarations.
wsm-wasi-imports-selftest: wsm_wasi_imports_check.pas wasi-capabilities.json
	mkdir -p ../../build/fpc
	$(FPC) $(FPCFLAGS) -FU../../build/fpc -FE../../build/fpc -o../../build/fpc/wsm_wasi_imports_check wsm_wasi_imports_check.pas
	../../build/fpc/wsm_wasi_imports_check --selftest

wsm-wasi-imports-check: wsm-wasi-imports-selftest

# Free Vision Unicode target. Only FPC 3.3.1 ships the UDrivers/UViews/UApp
# units; Guix's 3.2.2 has the single-byte FV units and cannot build this UI.
# Deliberately NOT part of `all': a contributor with 3.2.2 must still build the
# six readers, and a missing Unicode toolchain must not look like a failed
# release. Pass FPC explicitly, e.g. make FPC=/path/to/fpc-3.3.1/bin/fpc wsm-tui.
wsm-tui: wsm_tui_fv.pas
	$(FPC) $(FPCFLAGS) -owsm-tui wsm_tui_fv.pas

# The WASI build is deliberately a separate target, not part of `all':
# a host without the cross compiler must still be able to build the installer,
# and a failed cross build must not look like a failed release.
wasi: $(WASITARGETS)

%.wasm: %.pas
	$(WASIFPC) $(WASIFLAGS) -o$@ $<

# The first WASI smoke. wsm-partition is the cheapest target in the tree: it
# reads no files at all, so it needs no --dir and no filesystem capability.
# The expectation is a byte-exact fixture, not a description: the witness tool
# compares bytes, and a trailing newline is a difference.
WASI_SMOKE_INPUT = --disk /dev/nvme0n1 --size 1000204886016 --firmware uefi --ack /dev/nvme0n1

# Enforce the declaration before running anything: an undeclared import is a
# defect, and a module that cannot be parsed is a failure - not "no imports".
wasi-imports: wsm-partition.wasm wsm-wasi-imports-check
	../../build/fpc/wsm_wasi_imports_check --module wsm-partition.wasm --name wsm-partition --manifest wasi-capabilities.json --exact

# wsm-profile became a witness by taking its evidence bundle on stdin instead of
# argv[1]; its declared WASI imports are fd_read, fd_write and proc_exit. The
# declaration is enforced against the module `make wasi` actually produced - a
# declaration nobody compares is a comment.
wasi-imports-profile: wsm-profile.wasm wsm-wasi-imports-check
	../../build/fpc/wsm_wasi_imports_check --module wsm-profile.wasm --name wsm-profile --manifest wasi-capabilities.json --exact

# wsm-preflight became the first collector: it takes PATH, uid, the mount table
# and the cpuinfo flags on stdin instead of from the environment, geteuid and
# /proc, so its WASI imports are fd_read, fd_write, path_filestat_get and
# proc_exit - a collector's set, not a witness's. The check is exact for the
# same reason as the others: a module that quietly kept environ_get would import
# more than the collector allows, and only an exact comparison says so.
wasi-imports-preflight: wsm-preflight.wasm wsm-wasi-imports-check
	../../build/fpc/wsm_wasi_imports_check --module wsm-preflight.wasm --name wsm-preflight --manifest wasi-capabilities.json --exact

# wsm-install was blocked on TProcess, and the honest conversion was not to
# find a tier that admits a spawn - neither does - but to stop spawning in the
# WASI configuration: the module emits the exact command sequence the native
# build would run, with executed:false, and the host decides whether to execute
# it. That leaves fd_read, fd_write and proc_exit, the witness set exactly. The
# check is exact for the same reason as the others: a module that quietly kept
# args_get, path_filestat_get or the Process unit would import more than the
# witness tier allows, and only an exact comparison says so.
wasi-imports-install: wsm-install.wasm wsm-wasi-imports-check
	../../build/fpc/wsm_wasi_imports_check --module wsm-install.wasm --name wsm-install --manifest wasi-capabilities.json --exact

# Every enforced declaration at once. A smoke needs a byte-exact expected
# fixture and the repository's own vy_wasm/vy_wasi runner. Other readers use
# different stdin shapes, so their fixtures remain separate when added.
wasi-imports-all: wasi-imports wasi-imports-profile wasi-imports-preflight \
                  wasi-imports-install

# Both firmware paths, because the installer supports both and a fixture for
# only one of them would let the other branch rot unnoticed.
WASI_SMOKE_BIOS_INPUT = --disk /dev/nvme0n1 --size 1000204886016 --firmware bios --ack /dev/nvme0n1

# Host launcher for the same interpreter and WASI host used by the kernel.
wsm-wasi-run: wsm_wasi_run.pas ../../ui/src/vy_wasm_types.pas ../../ui/src/vy_wasm_load.pas ../../ui/src/vy_wasm_arith.pas ../../ui/src/vy_wasm_exec.pas ../../ui/src/vy_wasm.pas ../../ui/src/vy_wasi.pas wsm_wasi_files.pas wsm_wasi_sandbox.pas
	mkdir -p ../../build/fpc
	$(FPC) $(FPCFLAGS) -Fu. -Fu../../ui/src -FU../../build/fpc -FE../../build/fpc \
	  -o../../build/fpc/wsm_wasi_run wsm_wasi_run.pas

# Each WASI build reads one options line from guest stdin. The smoke wrapper
# materializes that byte stream and passes it to the internal FPC runner.
wasi-smoke: wasi-smoke-uefi wasi-smoke-bios

wasi-smoke-uefi: wasi-imports wsm-wasi-run
	bash ../../scripts/wasi-smoke.sh \
	  --module wsm-partition.wasm \
	  --expect expected/wsm-partition-uefi.json \
	  --runner ../../build/fpc/wsm_wasi_run \
	  --stdin-text "$(WASI_SMOKE_INPUT)"

wasi-smoke-bios: wasi-imports wsm-wasi-run
	bash ../../scripts/wasi-smoke.sh \
	  --module wsm-partition.wasm \
	  --expect expected/wsm-partition-bios.json \
	  --runner ../../build/fpc/wsm_wasi_run \
	  --stdin-text "$(WASI_SMOKE_BIOS_INPUT)"

clean: clean-extra-1 clean-extra-2
	rm -f latunka-selftest-bin apchxi-selftest-bin $(TARGETS) bazar-sign $(WASITARGETS) wsm-tui wsm-branch-freshness bazar-sha256-selftest wsm-komora-types-selftest bazar-manifest bazar-manifest-selftest bazar-package-id-selftest wsm-gen-vyshneva-theme bazar-guix-signature-selftest bazar-sign-selftest bazar-nar-selftest bazar-trust-selftest bazar-manager-gc-selftest bazar-manager-list-selftest bazar-narinfo-render-selftest wsm-preflight-selftest wsm-gen-uk-ide wsm-pascal-ua-selftest wsm-pascal-ua-smoke wsm_pascal_ua_smoke.generated.pas $(NARINFO_BINARY) ../../build/fpc/wsm_narinfo_to_release_urls.o ../../build/fpc/wsm_narinfo_to_release_urls.ppu ../../build/fpc/wsm_wasi_imports_check.o ../../build/fpc/wsm_wasi_imports_check.ppu wsm-sha256-selftest wsm-komora-selftest wsm-komora wsm-komora-write-selftest wsm-komora-commit-selftest *.o *.ppu wsm-gpt-image-selftest wsm-fat32-selftest wsm-gpt-image bazar-system-manifest-selftest bazar-system-generation-selftest bazar-system-config-selftest bazar-kistochka-build-selftest bazar-system-decl-selftest bazar-system-build-selftest bazar-system-image-selftest bazar-system-profile-selftest bazar-hardware-selftest bazar-system-interface-selftest

.PHONY: all bazar-sign wsm-wasi-run wasi wasi-imports wasi-imports-profile wasi-imports-preflight \
        wasi-imports-install wasi-imports-all wsm-wasi-imports-selftest wsm-wasi-imports-check wasi-smoke wasi-smoke-uefi wasi-smoke-bios \
        wsm-branch-freshness wsm-branch-freshness-selftest bazar-sha256-selftest bazar-manifest bazar-manifest-selftest bazar-package-id-selftest wsm-gen-vyshneva-theme bazar-guix-signature-selftest bazar-sign-selftest bazar-nar-selftest bazar-trust-selftest bazar-manager-gc-selftest bazar-manager-list-selftest wsm-hwcheck-selftest wsm-preflight-selftest wsm-pascal-ua-selftest wsm-gen-uk-ide wsm-uk-ide-selftest narinfo-tool narinfo-selftest bazar-narinfo-render-selftest wsm-gen-vyshneva-theme-selftest apchxi-selftest bazar-system-manifest-selftest bazar-system-generation-selftest bazar-system-config-selftest bazar-kistochka-build-selftest bazar-system-decl-selftest clean
clean-extra-1:
	rm -f apchxi-selftest-bin $(TARGETS) bazar-sign $(WASITARGETS) wsm-tui wsm-branch-freshness bazar-sha256-selftest wsm-komora-types-selftest bazar-manifest bazar-manifest-selftest bazar-install-plan-selftest wsm-gen-vyshneva-theme bazar-guix-signature-selftest bazar-sign-selftest bazar-nar-selftest bazar-trust-selftest bazar-manager-gc-selftest bazar-manager-list-selftest bazar-narinfo-render-selftest wsm-preflight-selftest wsm-gen-uk-ide wsm-pascal-ua-selftest wsm-pascal-ua-smoke wsm_pascal_ua_smoke.generated.pas $(NARINFO_BINARY) ../../build/fpc/wsm_narinfo_to_release_urls.o ../../build/fpc/wsm_narinfo_to_release_urls.ppu ../../build/fpc/wsm_wasi_imports_check.o ../../build/fpc/wsm_wasi_imports_check.ppu *.o *.ppu wsm-gpt-image-selftest wsm-fat32-selftest wsm-gpt-image
	rm -f apchxi-selftest-bin $(TARGETS) bazar-sign $(WASITARGETS) wsm-tui wsm-branch-freshness bazar-sha256-selftest wsm-komora-types-selftest bazar-manifest bazar-manifest-selftest bazar-install-plan-selftest bazar-cpu-isa-selftest bazar-cpu-build-selftest bazar-source-selftest bazar-xz-selftest bazar-source wsm-gen-vyshneva-theme bazar-guix-signature-selftest bazar-sign-selftest bazar-nar-selftest bazar-trust-selftest bazar-manager-gc-selftest bazar-manager-list-selftest bazar-narinfo-render-selftest wsm-preflight-selftest wsm-gen-uk-ide wsm-pascal-ua-selftest wsm-pascal-ua-smoke wsm_pascal_ua_smoke.generated.pas $(NARINFO_BINARY) ../../build/fpc/wsm_narinfo_to_release_urls.o ../../build/fpc/wsm_narinfo_to_release_urls.ppu ../../build/fpc/wsm_wasi_imports_check.o ../../build/fpc/wsm_wasi_imports_check.ppu *.o *.ppu wsm-gpt-image-selftest wsm-fat32-selftest wsm-gpt-image
	rm -f apchxi-selftest-bin $(TARGETS) bazar-sign $(WASITARGETS) wsm-tui wsm-branch-freshness bazar-sha256-selftest wsm-komora-types-selftest bazar-manifest bazar-manifest-selftest bazar-install-plan-selftest bazar-cpu-isa-selftest bazar-cpu-build-selftest wsm-cpu-bench bazar-source-selftest bazar-xz-selftest bazar-source wsm-gen-vyshneva-theme bazar-guix-signature-selftest bazar-sign-selftest bazar-nar-selftest bazar-trust-selftest bazar-manager-gc-selftest bazar-manager-list-selftest bazar-narinfo-render-selftest wsm-preflight-selftest wsm-gen-uk-ide wsm-pascal-ua-selftest wsm-pascal-ua-smoke wsm_pascal_ua_smoke.generated.pas $(NARINFO_BINARY) ../../build/fpc/wsm_narinfo_to_release_urls.o ../../build/fpc/wsm_narinfo_to_release_urls.ppu ../../build/fpc/wsm_wasi_imports_check.o ../../build/fpc/wsm_wasi_imports_check.ppu *.o *.ppu wsm-gpt-image-selftest wsm-gpt-image wsm-fat32-selftest
	rm -f latunka-selftest-bin $(TARGETS) bazar-sign $(WASITARGETS) wsm-tui wsm-branch-freshness bazar-sha256-selftest wsm-komora-types-selftest bazar-manifest bazar-manifest-selftest bazar-package-id-selftest wsm-gen-vyshneva-theme bazar-guix-signature-selftest bazar-sign-selftest bazar-nar-selftest bazar-trust-selftest bazar-manager-gc-selftest bazar-manager-list-selftest bazar-narinfo-render-selftest wsm-preflight-selftest wsm-gen-uk-ide wsm-pascal-ua-selftest wsm-pascal-ua-smoke wsm_pascal_ua_smoke.generated.pas $(NARINFO_BINARY) ../../build/fpc/wsm_narinfo_to_release_urls.o ../../build/fpc/wsm_narinfo_to_release_urls.ppu ../../build/fpc/wsm_wasi_imports_check.o ../../build/fpc/wsm_wasi_imports_check.ppu wsm-sha256-selftest wsm-komora-selftest wsm-komora *.o *.ppu wsm-gpt-image-selftest wsm-fat32-selftest wsm-gpt-image

.PHONY: all bazar-sign wasi wasi-imports wasi-imports-profile wasi-imports-preflight \
        wasi-imports-install wasi-imports-all wsm-wasi-imports-selftest wsm-wasi-imports-check wasi-smoke wasi-smoke-uefi wasi-smoke-bios \
        wsm-branch-freshness wsm-branch-freshness-selftest bazar-sha256-selftest bazar-manifest bazar-manifest-selftest bazar-package-id-selftest wsm-gen-vyshneva-theme bazar-guix-signature-selftest bazar-sign-selftest bazar-nar-selftest bazar-trust-selftest bazar-manager-gc-selftest bazar-manager-list-selftest wsm-hwcheck-selftest wsm-preflight-selftest wsm-pascal-ua-selftest wsm-gen-uk-ide wsm-uk-ide-selftest narinfo-tool narinfo-selftest bazar-narinfo-render-selftest wsm-gen-vyshneva-theme-selftest clean
clean-extra-2:
	rm -f $(TARGETS) bazar-sign $(WASITARGETS) wsm-tui wsm-branch-freshness bazar-sha256-selftest wsm-komora-types-selftest wsm-sha256-selftest wsm-komora-selftest wsm-komora wsm-komora-write-selftest bazar-manifest bazar-manifest-selftest bazar-install-plan-selftest wsm-gen-vyshneva-theme bazar-guix-signature-selftest bazar-sign-selftest bazar-nar-selftest bazar-trust-selftest bazar-manager-gc-selftest bazar-manager-list-selftest bazar-narinfo-render-selftest wsm-preflight-selftest wsm-gen-uk-ide wsm-pascal-ua-selftest wsm-pascal-ua-smoke wsm_pascal_ua_smoke.generated.pas $(NARINFO_BINARY) ../../build/fpc/wsm_narinfo_to_release_urls.o ../../build/fpc/wsm_narinfo_to_release_urls.ppu ../../build/fpc/wsm_wasi_imports_check.o ../../build/fpc/wsm_wasi_imports_check.ppu *.o *.ppu wsm-gpt-image-selftest wsm-fat32-selftest wsm-gpt-image
	rm -f $(TARGETS) bazar-sign $(WASITARGETS) wsm-tui wsm-branch-freshness bazar-sha256-selftest wsm-komora-types-selftest wsm-sha256-selftest wsm-komora-selftest wsm-komora wsm-komora-write-selftest bazar-manifest bazar-manifest-selftest bazar-install-plan-selftest bazar-cpu-isa-selftest bazar-cpu-build-selftest bazar-source-selftest bazar-xz-selftest bazar-source wsm-gen-vyshneva-theme bazar-guix-signature-selftest bazar-sign-selftest bazar-nar-selftest bazar-trust-selftest bazar-manager-gc-selftest bazar-manager-list-selftest bazar-narinfo-render-selftest wsm-preflight-selftest wsm-gen-uk-ide wsm-pascal-ua-selftest wsm-pascal-ua-smoke wsm_pascal_ua_smoke.generated.pas $(NARINFO_BINARY) ../../build/fpc/wsm_narinfo_to_release_urls.o ../../build/fpc/wsm_narinfo_to_release_urls.ppu ../../build/fpc/wsm_wasi_imports_check.o ../../build/fpc/wsm_wasi_imports_check.ppu *.o *.ppu wsm-gpt-image-selftest wsm-fat32-selftest wsm-gpt-image
	rm -f $(TARGETS) bazar-sign $(WASITARGETS) wsm-tui wsm-branch-freshness bazar-sha256-selftest wsm-komora-types-selftest wsm-sha256-selftest wsm-komora-selftest wsm-komora wsm-komora-write-selftest bazar-manifest bazar-manifest-selftest bazar-install-plan-selftest bazar-cpu-isa-selftest bazar-cpu-build-selftest wsm-cpu-bench bazar-source-selftest bazar-xz-selftest bazar-source wsm-gen-vyshneva-theme bazar-guix-signature-selftest bazar-sign-selftest bazar-nar-selftest bazar-trust-selftest bazar-manager-gc-selftest bazar-manager-list-selftest bazar-narinfo-render-selftest wsm-preflight-selftest wsm-gen-uk-ide wsm-pascal-ua-selftest wsm-pascal-ua-smoke wsm_pascal_ua_smoke.generated.pas $(NARINFO_BINARY) ../../build/fpc/wsm_narinfo_to_release_urls.o ../../build/fpc/wsm_narinfo_to_release_urls.ppu ../../build/fpc/wsm_wasi_imports_check.o ../../build/fpc/wsm_wasi_imports_check.ppu *.o *.ppu wsm-gpt-image-selftest wsm-gpt-image wsm-fat32-selftest

.PHONY: all bazar-sign wasi wasi-imports wasi-imports-profile wasi-imports-preflight \
        wasi-imports-install wasi-imports-all wsm-wasi-imports-selftest wsm-wasi-imports-check wasi-smoke wasi-smoke-uefi wasi-smoke-bios \
        wsm-branch-freshness wsm-branch-freshness-selftest bazar-sha256-selftest bazar-manifest bazar-manifest-selftest bazar-install-plan-selftest bazar-cpu-isa-selftest bazar-cpu-build-selftest bazar-source-selftest bazar-xz-selftest bazar-source wsm-gen-vyshneva-theme bazar-guix-signature-selftest bazar-sign-selftest bazar-nar-selftest bazar-trust-selftest bazar-manager-gc-selftest bazar-manager-list-selftest wsm-hwcheck-selftest wsm-preflight-selftest wsm-pascal-ua-selftest wsm-gen-uk-ide wsm-uk-ide-selftest narinfo-tool narinfo-selftest bazar-narinfo-render-selftest wsm-gen-vyshneva-theme-selftest clean

# Один запис кешу bazar: narinfo для пакета й перенесення NAR.
bazar-cache: bazar_cache.pas bazar_narinfo_render.pas bazar_narinfo.pas bazar_sha256.pas
	$(FPC) $(FPCFLAGS) -obazar-cache bazar_cache.pas

wsm-canonical-selftest: wsm_canonical_selftest.pas wsm_canonical.pas
	$(FPC) $(FPCFLAGS) -owsm-canonical-selftest wsm_canonical_selftest.pas
	./wsm-canonical-selftest

bazar-narinfo-route-selftest: bazar_narinfo_route_selftest.pas bazar_narinfo_route.pas
	$(FPC) $(FPCFLAGS) -obazar-narinfo-route-selftest bazar_narinfo_route_selftest.pas
	./bazar-narinfo-route-selftest

KISTOCHKA_SIZE_FLAGS ?= -CX -XX -Xs
KISTOCHKA_DDC_TRUSTED_BACKEND ?=
KISTOCHKA_DDC_CONFIG_DIR ?= $(PPC_CONFIG_PATH)
KISTOCHKA_DDC_CANDIDATE ?=
KISTOCHKA_DDC_TRUST_RECORD ?=
KISTOCHKA_DDC_FLAGS ?= $(KISTOCHKA_FPCFLAGS) $(KISTOCHKA_SIZE_FLAGS)

kistochka-corpus-bench: kistochka/kistochka.lpr $(wildcard kistochka/*.pas kistochka/*.inc kistochka/compat/*.pas)
	mkdir -p ../../build/fpc/kistochka-test
	$(FPC) $(KISTOCHKA_FPCFLAGS) $(KISTOCHKA_SIZE_FLAGS) -Fukistochka -FU../../build/fpc/kistochka-test -FE../../build/fpc/kistochka-test -okistochka kistochka/kistochka.lpr
	sh kistochka/tests/corpus_bench.sh ../../build/fpc/kistochka-test/kistochka ../../kernel/src

# Ратчет покриття корпусу ядра: звіт тепер перевірка, а не лише вимір.
kistochka-kernel-ratchet: kistochka/kistochka.lpr kistochka/kistochka_kernel_report.pas $(wildcard kistochka/*.pas kistochka/*.inc kistochka/compat/*.pas)
	mkdir -p ../../build/fpc/kistochka-test
	$(FPC) $(FPCFLAGS) -Mfpc $(KISTOCHKA_SIZE_FLAGS) -Fukistochka -FU../../build/fpc/kistochka-test -FE../../build/fpc/kistochka-test -okistochka-kernel-report kistochka/kistochka_kernel_report.pas
	../../build/fpc/kistochka-test/kistochka-kernel-report ../../kernel/src ../../kernel ../../ui/src ../../tools/pascal > ../../build/fpc/kistochka-test/kernel-report.txt
	sh kistochka/tests/kernel_coverage_ratchet.sh kistochka/tests/kernel-coverage-baseline.txt ../../build/fpc/kistochka-test/kernel-report.txt
	sh kistochka/tests/kernel_coverage_ratchet_selftest.sh

wsm-rtlboot-wide-callbacks-selftest: wsm_rtlboot_wide_callbacks_selftest.pas tests/rtlboot-wide-callbacks/heapmgr.pas ../../kernel/src/wsm.rtlboot.pas ../../kernel/src/wsm.kheap.pas
	@test "$(shell $(FPC) -iV)" = "3.3.1" || { \
	  echo "ERROR: RTL wide-callback self-test requires pinned FPC 3.3.1 (found $(shell $(FPC) -iV))" >&2; \
	  exit 1; \
	}
	mkdir -p ../../build/fpc/kistochka-test
	$(FPC) $(FPCFLAGS) -Futests/rtlboot-wide-callbacks -Fu../../kernel/src -FU../../build/fpc/kistochka-test -FE../../build/fpc/kistochka-test -owide-callbacks wsm_rtlboot_wide_callbacks_selftest.pas
	../../build/fpc/kistochka-test/wide-callbacks

kistochka-selftest: kistochka/kistochka.lpr kistochka/tests/source_buffer_lifetime.sh $(wildcard kistochka/*.pas kistochka/*.inc kistochka/compat/*.pas)
	mkdir -p ../../build/fpc/kistochka-test
	sh kistochka/tests/grammar-diagrams.sh
	sh kistochka/tests/ast_names.sh
	sh kistochka/tests/readme-codegen-refs.sh
	$(FPC) $(KISTOCHKA_TEST_FPCFLAGS) $(KISTOCHKA_SIZE_FLAGS) -FU../../build/fpc/kistochka-test -FE../../build/fpc/kistochka-test -ogrammar-check kistochka/tests/grammar_check.lpr
	../../build/fpc/kistochka-test/grammar-check
	$(FPC) $(KISTOCHKA_TEST_FPCFLAGS) $(KISTOCHKA_SIZE_FLAGS) -Fukistochka -FU../../build/fpc/kistochka-test -FE../../build/fpc/kistochka-test -okistochka-symbols-selftest kistochka/kistochka_symbols_selftest.pas
	../../build/fpc/kistochka-test/kistochka-symbols-selftest
	$(FPC) $(KISTOCHKA_TEST_FPCFLAGS) $(KISTOCHKA_SIZE_FLAGS) -Fukistochka -FU../../build/fpc/kistochka-test -FE../../build/fpc/kistochka-test -okistochka-resolver-selftest kistochka/kistochka_resolver_selftest.pas
	../../build/fpc/kistochka-test/kistochka-resolver-selftest
	$(FPC) $(KISTOCHKA_TEST_FPCFLAGS) $(KISTOCHKA_SIZE_FLAGS) -Fukistochka -FU../../build/fpc/kistochka-test -FE../../build/fpc/kistochka-test -okistochka-expression-selftest kistochka/kistochka_expression_selftest.pas
	../../build/fpc/kistochka-test/kistochka-expression-selftest
	$(FPC) $(KISTOCHKA_TEST_FPCFLAGS) $(KISTOCHKA_SIZE_FLAGS) -Cr -Fukistochka -FU../../build/fpc/kistochka-test -FE../../build/fpc/kistochka-test -okistochka-ast-selftest kistochka/kistochka_ast_selftest.pas
	../../build/fpc/kistochka-test/kistochka-ast-selftest
	$(FPC) $(KISTOCHKA_TEST_FPCFLAGS) $(KISTOCHKA_SIZE_FLAGS) -Fukistochka -FU../../build/fpc/kistochka-test -FE../../build/fpc/kistochka-test -okistochka-lexer-selftest kistochka/kistochka_lexer_selftest.pas
	../../build/fpc/kistochka-test/kistochka-lexer-selftest
	$(FPC) $(KISTOCHKA_TEST_FPCFLAGS) $(KISTOCHKA_SIZE_FLAGS) -Fukistochka -FU../../build/fpc/kistochka-test -FE../../build/fpc/kistochka-test -okistochka-codegen-reuse-selftest kistochka/kistochka_codegen_reuse_selftest.pas
	../../build/fpc/kistochka-test/kistochka-codegen-reuse-selftest
	$(FPC) $(KISTOCHKA_TEST_FPCFLAGS) $(KISTOCHKA_SIZE_FLAGS) -Fukistochka -FU../../build/fpc/kistochka-test -FE../../build/fpc/kistochka-test -okistochka-selftest kistochka/kistochka_selftest.pas
	$(FPC) $(KISTOCHKA_FPCFLAGS) $(KISTOCHKA_SIZE_FLAGS) -Fukistochka -FU../../build/fpc/kistochka-test -FE../../build/fpc/kistochka-test -okistochka kistochka/kistochka.lpr
	sh kistochka/tests/module_pool_limit.sh ../../build/fpc/kistochka-test/kistochka $(FPC)
	sh kistochka/tests/include_bounds.sh ../../build/fpc/kistochka-test/kistochka
	sh kistochka/tests/source_buffer_lifetime.sh ../../build/fpc/kistochka-test/kistochka $(FPC)
	sh kistochka/tests/selfparse.sh ../../build/fpc/kistochka-test/kistochka kistochka/kistochka.lpr
	../../build/fpc/kistochka-test/kistochka-selftest
	@set -eu; \
	test_dir=$$(mktemp -d); trap 'rm -rf "$$test_dir"' EXIT; \
	printf '%s\n' 'program Smoke; begin end.' > "$$test_dir/valid.pas"; \
	../../build/fpc/kistochka-test/kistochka "$$test_dir/valid.pas" | grep -Fx 'Kistochka: syntax accepted'; \
	printf '%s\n' 'program AstSmoke; var A: LongInt; begin A := LongWord(1 + 2 * 3); end.' > "$$test_dir/ast.pas"; \
	../../build/fpc/kistochka-test/kistochka --ast "$$test_dir/ast.pas" > "$$test_dir/ast.out"; \
	grep -Fx 'Kistochka: syntax accepted' "$$test_dir/ast.out"; \
	grep -F 'AST nodes: ' "$$test_dir/ast.out"; \
	grep -F 'akProgram' "$$test_dir/ast.out"; \
	grep -F 'akExpression' "$$test_dir/ast.out"; \
	grep -F 'akBinaryExpression' "$$test_dir/ast.out"; \
	grep -F 'akCallExpression' "$$test_dir/ast.out"; \
	grep -F 'akNamedType' "$$test_dir/ast.out"; \
	printf '%s\n' 'program Broken; begin ? end.' > "$$test_dir/invalid.pas"; \
	if ../../build/fpc/kistochka-test/kistochka "$$test_dir/invalid.pas" > "$$test_dir/invalid.out" 2>&1; then \
	  echo 'Кісточка прийняла некоректний файл'; exit 1; \
	else rc=$$?; [ "$$rc" -eq 1 ] || { echo 'неправильний код відмови'; exit 1; }; fi; \
	grep -F 'Kistochka: відмова, код помилки ' "$$test_dir/invalid.out"; \
	if ../../build/fpc/kistochka-test/kistochka "$$test_dir/missing.pas" > "$$test_dir/missing.out" 2>&1; then \
	  echo 'Кісточка прийняла відсутній файл'; exit 1; \
	else rc=$$?; [ "$$rc" -eq 2 ] || { echo 'неправильний код для відсутнього файла'; exit 1; }; fi; \
	grep -F 'kistochka: не вдалося відкрити файл' "$$test_dir/missing.out"; \
	printf 'program CRLF;\r\nbegin\r\n  ?\r\nend.\r\n' > "$$test_dir/crlf.pas"; \
	if ../../build/fpc/kistochka-test/kistochka "$$test_dir/crlf.pas" > "$$test_dir/crlf.out" 2>&1; then \
	  echo 'Кісточка прийняла CRLF fixture з помилкою'; exit 1; \
	else rc=$$?; [ "$$rc" -eq 1 ] || { echo 'неправильний код для CRLF fixture'; exit 1; }; fi; \
	grep -F ', рядок 3, стовпець 3,' "$$test_dir/crlf.out"; \
	printf '%s' 'program Exact; begin end.' > "$$test_dir/exact.pas"; \
	exact_size=$$(wc -c < "$$test_dir/exact.pas"); \
	padding=$$((1048576 - exact_size)); \
	printf '%*s' "$$padding" '' >> "$$test_dir/exact.pas"; \
	test "$$(wc -c < "$$test_dir/exact.pas")" -eq 1048576; \
	../../build/fpc/kistochka-test/kistochka "$$test_dir/exact.pas" | grep -Fx 'Kistochka: syntax accepted'; \
	printf ' ' >> "$$test_dir/exact.pas"; \
	if ../../build/fpc/kistochka-test/kistochka "$$test_dir/exact.pas" > "$$test_dir/oversize.out" 2>&1; then \
	  echo 'Кісточка прийняла файл понад 1 MiB'; exit 1; \
	else rc=$$?; [ "$$rc" -eq 2 ] || { echo 'неправильний код для файла понад 1 MiB'; exit 1; }; fi; \
	grep -F 'файл більший за межу 1 MiB' "$$test_dir/oversize.out"; \
	for source in kistochka/compat/integer_arithmetic.pas kistochka/compat/control_flow.pas kistochka/compat/routine_call.pas kistochka/compat/type_casts.pas kistochka/compat/packed_types.pas kistochka/compat/empty_statements.pas kistochka/compat/unary_signs.pas kistochka/compat/initialized_variables.pas; do \
	  name=$$(basename "$$source" .pas); \
	  ../../build/fpc/kistochka-test/kistochka "$$source" | grep -Fx 'Kistochka: syntax accepted' >/dev/null || { echo "Кісточка відхилила subset fixture: $$source"; exit 1; }; \
	  $(FPC) $(FPCFLAGS) $(KISTOCHKA_SIZE_FLAGS) -FU../../build/fpc/kistochka-test -FE../../build/fpc/kistochka-test -o"../../build/fpc/kistochka-test/$$name" "$$source"; \
	  "../../build/fpc/kistochka-test/$$name"; \
	  echo "PASS: Kistochka accepted and FPC compiled/executed $$name"; \
	done; \
	excluded=kistochka/compat/excluded_single.pas; \
	excluded_name=$$(basename "$$excluded" .pas); \
	$(FPC) $(FPCFLAGS) $(KISTOCHKA_SIZE_FLAGS) -FU../../build/fpc/kistochka-test -FE../../build/fpc/kistochka-test -o"../../build/fpc/kistochka-test/$$excluded_name" "$$excluded"; \
	"../../build/fpc/kistochka-test/$$excluded_name"; \
	if ../../build/fpc/kistochka-test/kistochka -o "$$test_dir/excluded.elf" "$$excluded" > "$$test_dir/excluded.out" 2>&1; then \
	  echo 'Кісточка прийняла виключений тип'; exit 1; \
	else rc=$$?; [ "$$rc" -eq 1 ] || { echo 'неправильний код відмови для виключеного типу'; exit 1; }; fi; \
	grep -F 'Kistochka: коду не створено' "$$test_dir/excluded.out"; \
	echo 'PASS: FPC accepts the excluded type; Kistochka parses it but its code generator refuses'; \
	sed -e 's/{\x24CODEPAGE UTF8}//' ../../kernel/src/wsm.memmap.pas | grep -F -x -v -e '{$mode objfpc}' -e '{$J-}' -e '{$mode objfpc}{$J-}' -e '{$mode fpc}{$modeswitch out}{$modeswitch result}{$J-}' > "../../build/fpc/kistochka-test/wsm.memmap-fixture.pas"; \
	if grep -F -n 'CODEPAGE' "../../build/fpc/kistochka-test/wsm.memmap-fixture.pas"; then \
	  echo 'У wsm.memmap залишилися недозволені FPC-директиви'; exit 1; \
	fi; \
	if output=$$(../../build/fpc/kistochka-test/kistochka "../../build/fpc/kistochka-test/wsm.memmap-fixture.pas" 2>&1); then \
	  if [ "$$output" != 'Kistochka: syntax accepted' ]; then printf 'Unexpected Kistochka output for wsm.memmap: %s\n' "$$output"; exit 1; fi; \
	else rc=$$?; printf '%s\n' "$$output"; exit "$$rc"; fi; \
	echo 'PASS: Kistochka accepts the directive-free kernel memory-map module'; \
	if output=$$(../../build/fpc/kistochka-test/kistochka ../../kernel/src/wsm.gop_surface.pas 2>&1); then \
	  if [ "$$output" != 'Kistochka: syntax accepted' ]; then printf 'Unexpected Kistochka output for wsm.gop_surface: %s\n' "$$output"; exit 1; fi; \
	else rc=$$?; printf '%s\n' "$$output"; exit "$$rc"; fi; \
	echo 'PASS: Kistochka accepts wsm.gop_surface.pas with packed record'; \
	if output=$$(../../build/fpc/kistochka-test/kistochka ../../kernel/src/wsm.rtc.pas 2>&1); then \
	  if [ "$$output" != 'Kistochka: syntax accepted' ]; then printf 'Unexpected Kistochka output for wsm.rtc.pas: %s\n' "$$output"; exit 1; fi; \
	else rc=$$?; printf '%s\n' "$$output"; exit "$$rc"; fi; \
	echo 'PASS: Kistochka accepts wsm.rtc.pas with restricted Intel asm'; \
	if output=$$(../../build/fpc/kistochka-test/kistochka ../../kernel/src/wsm.input.pas 2>&1); then \
	  if [ "$$output" != 'Kistochka: syntax accepted' ]; then printf 'Unexpected Kistochka output for wsm.input.pas: %s\\n' "$$output"; exit 1; fi; \
	else rc=$$?; printf '%s\\n' "$$output"; exit "$$rc"; fi; \
	echo 'PASS: Kistochka accepts initialized-variable kernel unit wsm.input.pas'; \
	for source in ../../kernel/src/wsm.boot_desktop.pas ../../kernel/src/wsm.scene_bridge.pas; do \
	  output=$$(../../build/fpc/kistochka-test/kistochka "$$source" 2>&1) || { printf 'Kistochka rejected UTF-8 kernel unit: %s\n' "$$source"; printf '%s\n' "$$output"; exit 1; }; \
	  [ "$$output" = 'Kistochka: syntax accepted' ] || { printf 'Unexpected Kistochka output for %s: %s\n' "$$source" "$$output"; exit 1; }; \
	  echo "PASS: Kistochka accepts UTF-8 kernel unit $$source"; \
	done; \
	echo 'Kistochka kernel-source corpus:'; \
	accepted=0; total=0; \
	for source in ../../kernel/src/*.pas ../../kernel/src/*.lpr; do \
	  [ -f "$$source" ] || continue; \
	  total=$$((total + 1)); \
	  if output=$$(../../build/fpc/kistochka-test/kistochka "$$source" 2>&1); then \
	    accepted=$$((accepted + 1)); echo "PASS: $$source"; \
	  else \
	    echo "NOT_YET: $$source - $$output"; \
	  fi; \
	done; \
	echo "Kistochka kernel-source coverage: $$accepted/$$total"; \
	test "$$accepted" -ge 6

	sh kistochka/tests/corpus_bench_selftest.sh
	sh kistochka/tests/codegen_differential_selftest.sh
	# Еталон FPC у диференційних фікстурах іде з CODEGEN_FPCFLAGS (-Mobjfpc), а не
	# з $(FPCFLAGS): FPC 3.2.2 у FPC mode зашиває літерал 'Україна' у PAnsiChar
	# порожнім (kernel_utf8_literal чекає непорожній), а Кісточка тримає байти.
	# Другого -M у командному рядку не передаємо: -Mfpc у хвості давав той самий
	# провал. Знімати, коли фікстури стануть незалежними від цієї вади.
	sh kistochka/tests/codegen.sh ../../build/fpc/kistochka-test/kistochka $(FPC) kistochka/compat/codegen $(CODEGEN_FPCFLAGS)
	sh kistochka/tests/codegen.sh ../../build/fpc/kistochka-test/kistochka $(FPC) kistochka/compat/objfpc $(CODEGEN_FPCFLAGS)
	sh kistochka/tests/module_names.sh ../../build/fpc/kistochka-test/kistochka
	sh kistochka/tests/asm_forms.sh ../../build/fpc/kistochka-test/kistochka kistochka/compat/uefi
	sh kistochka/tests/uefi.sh ../../build/fpc/kistochka-test/kistochka kistochka/compat/uefi
	$(FPC) $(FPCFLAGS) -Mfpc $(KISTOCHKA_SIZE_FLAGS) -Fukistochka -FU../../build/fpc/kistochka-test -FE../../build/fpc/kistochka-test -okistochka-kernel-report kistochka/kistochka_kernel_report.pas
	../../build/fpc/kistochka-test/kistochka-kernel-report ../../kernel/src ../../kernel ../../ui/src ../../tools/pascal | tee ../../build/fpc/kistochka-test/kernel-report.txt
	sh kistochka/tests/kernel_coverage_ratchet.sh kistochka/tests/kernel-coverage-baseline.txt ../../build/fpc/kistochka-test/kernel-report.txt
	sh kistochka/tests/kernel_coverage_ratchet_selftest.sh
	sh kistochka/tests/selfbuild_report.sh ../../build/fpc/kistochka-test/kistochka-kernel-report ../../build/fpc/kistochka-test/kistochka kistochka
	sh kistochka/tests/selfbuild_report_selfhost.sh ../../build/fpc/kistochka-test/kistochka-kernel-report ../../build/fpc/kistochka-test/kistochka kistochka
	sh kistochka/tests/report_repeat.sh ../../build/fpc/kistochka-test/kistochka-kernel-report kistochka/tests/repeat_report
	sh kistochka/tests/selfbuild_stage_chain.sh ../../build/fpc/kistochka-test/kistochka kistochka $(FPC) $(FPCFLAGS)
	sh kistochka/tests/selfbuild_binary_match.sh ../../build/fpc/kistochka-test/kistochka ../../build/fpc/kistochka-test/kistochka-kernel-report kistochka

# DDC is separate from ordinary self-regeneration and remains not applicable
# until an explicitly reviewed trust record, trusted FPC toolchain, and
# candidate executable are provided.
kistochka-ddc:
	sh kistochka/tests/ddc_check.sh "$(FPC)" "$(KISTOCHKA_DDC_TRUSTED_BACKEND)" "$(KISTOCHKA_DDC_CONFIG_DIR)" "$(KISTOCHKA_DDC_CANDIDATE)" "$(KISTOCHKA_DDC_TRUST_RECORD)" kistochka "$(KISTOCHKA_DDC_FLAGS)"

kistochka-ddc-selftest:
	sh kistochka/tests/ddc_check_selftest.sh

.PHONY: kistochka-ddc kistochka-ddc-selftest kistochka-kernel-ratchet

# Відстань до самозбірки: скільком ВЛАСНИМ модулям Кісточка дає AST і образ.
# Міра простоти, а не швидкості: числа в tests/selfbuild-baseline.txt лише
# зростають, зменшення блокує kistochka-selftest.
kistochka-selfbuild-report: kistochka/kistochka.lpr kistochka/kistochka_kernel_report.pas
	mkdir -p ../../build/fpc/kistochka-test
	$(FPC) $(KISTOCHKA_FPCFLAGS) $(KISTOCHKA_SIZE_FLAGS) -Fukistochka -FU../../build/fpc/kistochka-test -FE../../build/fpc/kistochka-test -okistochka kistochka/kistochka.lpr
	$(FPC) $(FPCFLAGS) -Mfpc $(KISTOCHKA_SIZE_FLAGS) -Fukistochka -FU../../build/fpc/kistochka-test -FE../../build/fpc/kistochka-test -okistochka-kernel-report kistochka/kistochka_kernel_report.pas
	sh kistochka/tests/selfbuild_report.sh ../../build/fpc/kistochka-test/kistochka-kernel-report ../../build/fpc/kistochka-test/kistochka kistochka
	sh kistochka/tests/selfbuild_report_selfhost.sh ../../build/fpc/kistochka-test/kistochka-kernel-report ../../build/fpc/kistochka-test/kistochka kistochka
	sh kistochka/tests/selfbuild_binary_match.sh ../../build/fpc/kistochka-test/kistochka ../../build/fpc/kistochka-test/kistochka-kernel-report kistochka

fpc-diagnostics-selftest: wsm_fpc_diagnostics.pas wsm_fpc_diagnostics_selftest.pas
	$(FPC) $(FPCFLAGS) -owsw-fpc-diagnostics-selftest wsm_fpc_diagnostics_selftest.pas
	./wsw-fpc-diagnostics-selftest

wasi-sandbox-selftest: wsm_wasi_sandbox.pas wsm_wasi_sandbox_selftest.pas
	$(FPC) $(FPCFLAGS) -owsw-wasi-sandbox-selftest wsm_wasi_sandbox_selftest.pas
	./wsw-wasi-sandbox-selftest

wasi-files-selftest: wsm_wasi_files.pas wsm_wasi_files_selftest.pas wsm_wasi_sandbox.pas
	$(FPC) $(FPCFLAGS) -Fu../../ui/src -owsw-wasi-files-selftest wsm_wasi_files_selftest.pas
	./wsw-wasi-files-selftest

fpc-system-build-selftest: wsm_fpc_system_build_selftest.pas wsm_sens_package_model.pas
	$(FPC) $(FPCFLAGS) -owsw-fpc-system-build-selftest wsm_fpc_system_build_selftest.pas
	cd ../.. && tools/pascal/wsw-fpc-system-build-selftest

.PHONY: clean-extra-1 clean-extra-2

# MCP-сервер для Вишні в QEMU (екран, мишка, клавіші через QMP). Збирається й під Windows.
vyshnia-mcp: vyshnia_mcp.lpr
	$(FPC) $(FPCFLAGS) -Fu../../ui/src -ovyshnia_mcp vyshnia_mcp.lpr

vyshnia-mcp-selftest: vyshnia-mcp
	./vyshnia_mcp --selftest
