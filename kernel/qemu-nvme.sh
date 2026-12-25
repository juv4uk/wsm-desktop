#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
#
# K6: приймальня NVMe у QEMU. Завантажує справжній образ ядра (OVMF + TCG) з тимчасовими
# дисками й перевіряє маркери серіалу та те, що файли дисків не змінились.
#
#   bash kernel/qemu-nvme.sh <wsm-k0-uefi.img> <каталог-артефактів> <шлях-до-wsm_k6_disk>
#
# Змінні: OVMF_CODE, OVMF_VARS (типово Debian/Ubuntu `ovmf`), QEMU (типово qemu-system-x86_64).
#
# Сценарії (кожен це окремий запуск ядра; образ ядра відкрито лише на читання, snapshot):
#   active     образ ядра на вбудованому AHCI q35, scratch-диск зі кадром WSMB на NVMe. Режим
#              active (гіпервізор видно): Identify, I/O-черги, читання сектора 0, кадр
#              "WSM-K6 SCRATCH INITIAL" розпізнано, файл диска побайтово той самий.
#   inventory  те саме, але `-cpu qemu64,-hypervisor`: ядро вважає машину фізичною. Лише огляд
#              регістрів: жодного Identify, жодного читання. Це шлях, яким ядро піде на H170.
#   foreign    диск без кадру WSMB: читання проходить, кадру немає, файл не змінився.
#   fourk      простір імен із 4096-байтовим сектором: відмова з кодом neSectorSize, а не
#              мовчазне читання, файл не змінився, ядро живе далі.
#   absent     машина без NVMe: status=absent, стіл піднявся.
#
# Це доводить поведінку емульованого контролера QEMU, а не фізичного Kingston.
set -euo pipefail

IMAGE="${1:?usage: qemu-nvme.sh IMAGE OUTDIR DISKTOOL}"
OUT="${2:?usage: qemu-nvme.sh IMAGE OUTDIR DISKTOOL}"
DISKTOOL="${3:?usage: qemu-nvme.sh IMAGE OUTDIR DISKTOOL}"
QEMU="${QEMU:-qemu-system-x86_64}"
OVMF_CODE="${OVMF_CODE:-/usr/share/OVMF/OVMF_CODE_4M.fd}"
OVMF_VARS="${OVMF_VARS:-/usr/share/OVMF/OVMF_VARS_4M.fd}"
LIMIT="${K6_TIMEOUT:-120}"

[[ -s "$IMAGE" ]] || { echo "K6-NVME-QEMU-FAIL: no kernel image: $IMAGE" >&2; exit 1; }
[[ -x "$DISKTOOL" ]] || { echo "K6-NVME-QEMU-FAIL: no disk tool: $DISKTOOL" >&2; exit 1; }
[[ -r "$OVMF_CODE" && -r "$OVMF_VARS" ]] || { echo "K6-NVME-QEMU-FAIL: OVMF not found" >&2; exit 1; }
mkdir -p "$OUT"
failures=0

fail() { echo "FAIL $*"; failures=$((failures + 1)); }
pass() { echo "PASS $*"; }

# Пауза після кінцевого маркера: скільки чекати, поки ядро дійде до циклу подій.
DRAIN="${K6_DRAIN:-30}"

# Маркер проби — це середина сцени, а не її кінець: звіт вікна ~Диски~ і решта рядків
# друкуються ПІСЛЯ нього. Фіксована пауза в 3 с обрізала їх під навантаженням TCG, і
# перевірки падали не там, де вада. Кінцевий маркер у ядра вже є: WSM-K1 LOOP=READY —
# його друкує останнім кожна сцена. Тому чекаємо його, а таймаут називаємо таймаутом,
# а не купою хибних провалів.
wait_for() {
  local name="$1" pid="$2" log="$3" marker="$4" waited=0
  until grep -aqE "$marker" "$log" 2>/dev/null; do
    kill -0 "$pid" 2>/dev/null || break
    sleep 1; waited=$((waited + 1))
    [[ $waited -lt $LIMIT ]] || break
  done
  if ! grep -aqE "$marker" "$log" 2>/dev/null; then
    fail "$name: kernel did not print '$marker' in ${LIMIT}s; the log is incomplete, so the checks below prove nothing"
  fi
  waited=0
  until grep -aqF 'WSM-K1 LOOP=READY' "$log" 2>/dev/null; do
    kill -0 "$pid" 2>/dev/null || break
    sleep 1; waited=$((waited + 1))
    if [[ $waited -ge $DRAIN ]]; then
      echo "NOTE $name: no WSM-K1 LOOP=READY in ${DRAIN}s; keeping the short pause" >&2
      break
    fi
  done
  # Останні байти серіала: QEMU дописує файл не тієї ж миті, що ядро друкує рядок.
  sleep 2
}

# run <сценарій> <файл-диска|-> <cpu> <додаткові параметри пристрою NVMe>
run() {
  local name="$1" disk="$2" cpu="$3" nvme_opts="$4"
  local log="$OUT/$name.serial.txt" vars="$OUT/$name.vars.fd" pid
  cp "$OVMF_VARS" "$vars"
  : > "$log"
  # Keep OVMF's static GOP mode table at Full HD via an 8-MiB VGA framebuffer.
  local args=(-machine q35 -accel tcg -cpu "$cpu" -m 1024 -display none -vga none -device VGA,vgamem_mb=8,edid=on,xres=1920,yres=1080
    -drive "if=pflash,unit=0,format=raw,readonly=on,file=$OVMF_CODE"
    -drive "if=pflash,unit=1,format=raw,file=$vars"
    -drive "format=raw,file=$IMAGE,snapshot=on"
    -serial "file:$log" -no-reboot)
  if [[ "$disk" != "-" ]]; then
    args+=(-drive "if=none,id=k6nv,format=raw,file=$disk"
      -device "nvme,drive=k6nv,serial=k6nvme$nvme_opts")
  fi
  printf '%q ' "$QEMU" "${args[@]}" > "$OUT/$name.qemu.command"
  "$QEMU" "${args[@]}" > "$OUT/$name.qemu.stdout" 2> "$OUT/$name.qemu.stderr" &
  pid=$!
  wait_for "$name" "$pid" "$log" 'WSM-K6 NVME status=(done|absent|skip|fail)'
  kill "$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
  tr -d '\000' < "$log" > "$log.clean" && mv "$log.clean" "$log"
  if grep -aqF 'WSM-K0 GOP width=1920 height=1080' "$log" &&
     grep -aqF 'WSM-K0 GOP full_hd=pass' "$log"; then
    pass "$name: exact Full HD GOP handoff"
  else
    fail "$name: exact Full HD GOP handoff is missing"
  fi
}

has() { grep -aqE -- "$2" "$OUT/$1.serial.txt"; }
need() { if has "$1" "$2"; then pass "$1: $3"; else fail "$1: $3 (pattern: $2)"; fi; }
never() { if has "$1" "$2"; then fail "$1: $3 (unexpected: $2)"; else pass "$1: $3"; fi; }

# Без цих рядків у журналі CI не видно, з яким кодом драйвер відмовив.
show_driver_lines() { grep -a 'WSM-K6 NVME' "$OUT/$1.serial.txt" | head -n 12 || true; }

has_koi8u() {
  # Script assertions and serial logs are both KOI8-U bytes.
  LC_ALL=C grep -aqE -- "$2" "$OUT/$1.serial.txt"
}
need_koi8u() {
  local rc=0
  has_koi8u "$1" "$2" || rc=$?
  if [[ $rc -eq 0 ]]; then pass "$1: $3"; else fail "$1: $3 (KOI8-U check status=$rc; pattern: $2)"; fi
}
never_koi8u() {
  local rc=0
  has_koi8u "$1" "$2" || rc=$?
  case "$rc" in
    0) fail "$1: $3 (unexpected KOI8-U pattern: $2)" ;;
    1) pass "$1: $3" ;;
    *) fail "$1: $3 (cannot evaluate KOI8-U pattern, status=$rc: $2)" ;;
  esac
}

# ---- active ----
"$DISKTOOL" make "$OUT/active.disk"
cp "$OUT/active.disk" "$OUT/active.disk.before"
run active "$OUT/active.disk" qemu64 ""
need active 'WSM-K1 EXCEPTIONS=READY' 'kernel reached exception handlers before the probe'
need active 'WSM-K6 NVME mode=active reason=hypervisor' 'hypervisor seen: active mode chosen'
need active 'WSM-K6 NVME found pci=00:[0-9a-f]{2}\.0 bar=0x[0-9a-f]{16} vs=0x0001[0-9a-f]{4} mqes=[0-9]+ dstrd=[0-9]+ to=[0-9]+ css=1 page4k=1 en=[01] rdy=[01] cfs=0 controllers=1 readonly=1' 'NVMe found by class code, registers described'
show_driver_lines active
need active 'WSM-K6 NVME IDENTIFY=PASS nsid=1 sectors=2048 model=QEMU NVMe Ctrl' 'Identify controller and namespace; serial number not printed'
never active 'WSM-K6 NVME .*k6nvme' 'the serial number is not printed'
need active 'WSM-K6 NVME READ=PASS' 'sector 0 read through the I/O queue'
need active 'WSM-K6 NVME FRAME=PASS len=22 text=WSM-K6 SCRATCH INITIAL' 'scratch disk carries the expected WSMB frame'
need active 'WSM-K6 NVME CLOSE=PASS' 'queues deleted and controller disabled'
need active 'WSM-K6 NVME status=done read=1' 'probe finished with one disk read'
need_koi8u active 'WSM-K6 WINDOW line=NVMe 00:[0-9a-f]{2}\.0: диск, читання$' 'the line the System window shows names the controller and what was proven'
need active 'WSM-K6 AHCI status=done disks=1 read=1' 'the AHCI probe still works alongside NVMe'
need active 'WSM-K1 INPUT=READY' 'kernel continued to the input loop after the probe'
need_koi8u active 'WSM-K6 DISKS disk=[0-9] sectors=2048 name=NVMe 00:[0-9a-f]{2}\.0$' 'the NVMe disk is listed for the Disks window'
need active 'WSM-K6 DISKWIN disk=[0-9] sector=0 row=4 text=0000: 57 53 4D 42 01 00 00 00 16 00 00 00 .*\|WSMB' 'the Disks window shows the WSMB frame header read from the NVMe disk'
need active 'WSM-K6 DISKWIN disk=0 sector=1 row=4 text=0000: 45 46 49 20 50 41 52 54' 'the Disks window shows the GPT header (EFI PART) from sector 1 of the boot disk'
need active 'WSM-K6 DISKWIN disk=[0-9] sector=2048 row=3 text=Сектор за межами диска$' 'a sector past the end is refused with a message, not read'
never_koi8u active 'байтів нема' 'no disk read failed in the Disks window'
never active 'NVME DISKREAD' 'no NVMe reopen failure'
never active 'WSM-EXCEPTION' 'no CPU exception'
never active 'NVME (IDENTIFY|READ)=FAIL' 'no failed command'
cmp -s "$OUT/active.disk" "$OUT/active.disk.before" \
  && pass "active: scratch disk file is byte-identical (nothing was written)" \
  || fail "active: scratch disk file changed"

# ---- inventory (ядро вважає машину фізичною) ----
"$DISKTOOL" make "$OUT/inventory.disk"
cp "$OUT/inventory.disk" "$OUT/inventory.disk.before"
run inventory "$OUT/inventory.disk" qemu64,-hypervisor ""
need inventory 'WSM-K6 NVME mode=inventory reason=physical' 'no hypervisor bit: inventory mode chosen'
need inventory 'WSM-K6 NVME found pci=00:[0-9a-f]{2}\.0 .* css=1 page4k=1 .* controllers=1 readonly=1' 'controller seen by register reads only'
need inventory 'WSM-K6 NVME status=done read=0' 'nothing was read'
need_koi8u inventory 'WSM-K6 WINDOW line=NVMe 00:[0-9a-f]{2}\.0: v1\.[0-9] \(огляд\)$' 'window line says inventory only and shows the version'
never inventory 'NVME (IDENTIFY|READ|FRAME|CLOSE)' 'no command was issued to the controller'
need inventory 'WSM-K1 INPUT=READY' 'kernel continued after the inventory'
need inventory 'WSM-K6 DISKS count=0' 'on a physical machine the Disks window has nothing to read'
need inventory 'WSM-K6 DISKWIN disk=[-0-9]+ sector=0 row=0 text=Дисків для читання нема$' 'the window says why there are no disks'
never inventory 'DISKWIN disk=[0-9] ' 'no sector was read'
never inventory 'WSM-EXCEPTION' 'no CPU exception'
cmp -s "$OUT/inventory.disk" "$OUT/inventory.disk.before" \
  && pass "inventory: disk file is byte-identical" || fail "inventory: disk file changed"

# ---- foreign (диск без кадру WSMB) ----
"$DISKTOOL" make-raw "$OUT/foreign.disk"
cp "$OUT/foreign.disk" "$OUT/foreign.disk.before"
run foreign "$OUT/foreign.disk" qemu64 ""
need foreign 'WSM-K6 NVME READ=PASS' 'raw read of a non-WSM disk'
need foreign 'WSM-K6 NVME FRAME=NONE' 'no WSMB frame reported'
need foreign 'WSM-K6 NVME status=done read=1' 'disk read, no frame needed'
cmp -s "$OUT/foreign.disk" "$OUT/foreign.disk.before" \
  && pass "foreign: disk file is byte-identical" || fail "foreign: disk file changed"

# ---- fourk (сектор 4096: відмова, не мовчазне читання) ----
"$DISKTOOL" make "$OUT/fourk.disk"
cp "$OUT/fourk.disk" "$OUT/fourk.disk.before"
run fourk "$OUT/fourk.disk" qemu64 ",logical_block_size=4096,physical_block_size=4096"
need fourk 'WSM-K6 NVME IDENTIFY=FAIL err=18 status=0' 'a 4096-byte sector namespace is refused with neSectorSize'
never fourk 'NVME (READ|FRAME)=' 'no read on a refused namespace'
need_koi8u fourk 'WSM-K6 WINDOW line=NVMe 00:[0-9a-f]{2}\.0: збій$' 'window line reports the failure'
need fourk 'WSM-K1 INPUT=READY' 'kernel continued after a refused namespace'
never fourk 'WSM-K6 DISKS disk=[0-9] sectors=[0-9]+ name=NVMe' 'a refused namespace is not offered to the window'
cmp -s "$OUT/fourk.disk" "$OUT/fourk.disk.before" \
  && pass "fourk: disk file is byte-identical" || fail "fourk: disk file changed"

# ---- absent ----
run absent - qemu64 ""
need absent 'WSM-K6 NVME status=absent' 'no NVMe controller: reported absent'
need_koi8u absent 'WSM-K6 WINDOW line=NVMe: контролера немає$' 'window line says there is no NVMe controller'
never absent 'WSM-K6 NVME (found|mode|IDENTIFY)' 'no controller activity without a controller'
need absent 'WSM-K1 INPUT=READY' 'kernel continued without a controller'

echo "K6_NVME_QEMU_FAILURES=$failures"
if [[ $failures -eq 0 ]]; then
  echo "K6_QEMU_NVME=PASS"
else
  echo "K6_QEMU_NVME=FAIL"
  exit 1
fi
