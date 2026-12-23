#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
#
# K6: приймальня VirtIO-blk у QEMU. Завантажує справжній образ ядра (OVMF + TCG) із
# тимчасовими дисками й перевіряє маркери серіалу та вміст диска на хості.
#
#   bash kernel/qemu-virtio-blk.sh <wsm-k0-uefi.img> <каталог-артефактів> <wsm_k6_disk> <wsm_komora_tool>
#
# Змінні: OVMF_CODE, OVMF_VARS (типово Debian/Ubuntu `ovmf`), QEMU (типово qemu-system-x86_64).
#
# Сценарії (кожен це окремий запуск ядра; образ ядра відкрито лише на читання, snapshot):
#   scratch    диск із кадром WSMB "WSM-K6 SCRATCH INITIAL": init, читання, кадр, ЗАПИС,
#              читання назад; потім ХОСТ сам розбирає файл диска й бачить "...WRITTEN".
#   foreign    диск без кадру WSMB: init і читання проходять, запису НЕМАЄ, сектор 0 не змінився.
#   readonly   той самий scratch-диск, але read-only=on: пристрій пропонує RO, ядро відмовляє
#              і живе далі.
#   absent     без VirtIO: status=absent, а стіл усе одно піднявся.
#
# Це доводить поведінку емульованого пристрою QEMU, а не фізичного заліза.
set -euo pipefail

IMAGE="${1:?usage: qemu-virtio-blk.sh IMAGE OUTDIR DISKTOOL KOMORATOOL}"
OUT="${2:?usage: qemu-virtio-blk.sh IMAGE OUTDIR DISKTOOL KOMORATOOL}"
DISKTOOL="${3:?usage: qemu-virtio-blk.sh IMAGE OUTDIR DISKTOOL KOMORATOOL}"
KOMORA_TOOL="${4:?usage: qemu-virtio-blk.sh IMAGE OUTDIR DISKTOOL KOMORATOOL}"
QEMU="${QEMU:-qemu-system-x86_64}"
OVMF_CODE="${OVMF_CODE:-/usr/share/OVMF/OVMF_CODE_4M.fd}"
OVMF_VARS="${OVMF_VARS:-/usr/share/OVMF/OVMF_VARS_4M.fd}"
LIMIT="${K6_TIMEOUT:-120}"

[[ -s "$IMAGE" ]] || { echo "K6-QEMU-FAIL: no kernel image: $IMAGE" >&2; exit 1; }
[[ -x "$DISKTOOL" ]] || { echo "K6-QEMU-FAIL: no disk tool: $DISKTOOL" >&2; exit 1; }
[[ -x "$KOMORA_TOOL" ]] || { echo "K5-QEMU-FAIL: no Komora tool: $KOMORA_TOOL" >&2; exit 1; }
[[ -r "$OVMF_CODE" && -r "$OVMF_VARS" ]] || { echo "K6-QEMU-FAIL: OVMF not found" >&2; exit 1; }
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

# run <сценарій> <файл-диска|-> <додаткові параметри пристрою>
# Завершує QEMU, щойно ядро надрукувало останній маркер проби (або вичерпано LIMIT).
run() {
  local name="$1" disk="$2" device_opts="$3"
  local log="$OUT/$name.serial.txt" vars="$OUT/$name.vars.fd" pid
  cp "$OVMF_VARS" "$vars"
  : > "$log"
  # Keep OVMF's static GOP mode table at Full HD via an 8-MiB VGA framebuffer.
  local args=(-machine q35 -accel tcg -cpu qemu64 -m 1024 -display none -vga none -device VGA,vgamem_mb=8,edid=on,xres=1920,yres=1080
    -drive "if=pflash,unit=0,format=raw,readonly=on,file=$OVMF_CODE"
    -drive "if=pflash,unit=1,format=raw,file=$vars"
    -drive "format=raw,file=$IMAGE,snapshot=on"
    -serial "file:$log" -no-reboot)
  if [[ "$disk" != "-" ]]; then
    args+=(-drive "if=none,id=k6disk,format=raw,file=$disk$device_opts"
      -device "virtio-blk-pci,drive=k6disk,disable-legacy=on")
  fi
  printf '%q ' "$QEMU" "${args[@]}" > "$OUT/$name.qemu.command"
  "$QEMU" "${args[@]}" > "$OUT/$name.qemu.stdout" 2> "$OUT/$name.qemu.stderr" &
  pid=$!
  wait_for "$name" "$pid" "$log" 'WSM-K5 KOMORA status='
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

# ---- scratch ----
"$DISKTOOL" make "$OUT/scratch.disk"
run scratch "$OUT/scratch.disk" ""
need scratch 'WSM-K1 EXCEPTIONS=READY' 'kernel reached exception handlers before the probe'
need scratch 'WSM-K2 NULL=guarded' 'page zero is not mapped: a nil access faults'
need_koi8u scratch 'WSM-K6 WINDOW line=Диск 00:03.0: читання, запис$' 'the line the System window shows names the disk and what was proven'
need scratch 'WSM-K6 VIRTIO-BLK found pci=00:0[0-9a-f]\.0' 'virtio-blk found by PCI discovery'
need scratch 'WSM-K6 VIRTIO-BLK mmio pml4=[0-9]+ common=0x[0-9a-f]{16} notify=0x[0-9a-f]{16} mult=[0-9]+' 'BAR regions mapped and reported'
need scratch 'WSM-K6 VIRTIO-BLK INIT=PASS features=0x0000000200000000|WSM-K6 VIRTIO-BLK INIT=PASS features=0x0000000100000200' 'VERSION_1|FLUSH negotiated, nothing else'
need scratch 'WSM-K6 VIRTIO-BLK READ=PASS' 'sector 0 read through the virtqueue'
need scratch 'WSM-K6 VIRTIO-BLK FRAME=PASS len=22 text=WSM-K6 SCRATCH INITIAL' 'sector 0 is a valid WSMB frame with the expected payload'
need scratch 'WSM-K6 VIRTIO-BLK WRITE=PASS READBACK=PASS' 'write + flush + read back through the device'
need scratch 'WSM-K1 INPUT=READY' 'kernel continued to the input loop after the probe'
need_koi8u scratch 'WSM-K6 DISKS disk=[0-9] sectors=2048 name=VirtIO 00:03\.0$' 'the VirtIO disk reports the disposable QEMU image capacity'
need scratch 'WSM-K6 DISKWIN disk=[0-9] sector=0 row=5 text=0010: 57 53 4D 2D 4B 36 20 53 43 52 41 54 43 48 20 57 \|WSM-K6 SCRATCH W\|' 'the Disks window shows sector 0 as written by the probe'
need scratch 'WSM-K6 VIRTIO-BLK READ-LBA1=PASS' 'the kernel reads and verifies data beyond sector zero'
never scratch 'WSM-EXCEPTION' 'no CPU exception'
"$DISKTOOL" verify "$OUT/scratch.disk" 'WSM-K6 SCRATCH WRITTEN' > "$OUT/scratch.host-verify.txt" \
  && pass "scratch: host re-reads the disk file and sees the written frame" \
  || fail "scratch: host re-read of the disk file"

# ---- foreign (чужий диск: запис заборонено) ----
"$DISKTOOL" make-raw "$OUT/foreign.disk"
cp "$OUT/foreign.disk" "$OUT/foreign.disk.before"
run foreign "$OUT/foreign.disk" ""
need foreign 'WSM-K6 VIRTIO-BLK INIT=PASS' 'init on a non-WSM disk'
need foreign 'WSM-K6 VIRTIO-BLK READ=PASS' 'raw read works'
need foreign 'WSM-K6 VIRTIO-BLK FRAME=NONE' 'no WSMB frame is reported'
need_koi8u foreign 'WSM-K6 WINDOW line=Диск 00:03.0: без кадру WSMB$' 'window line claims no frame and no write'
never foreign 'WSM-K6 VIRTIO-BLK WRITE=(PASS|FAIL)' 'kernel never attempted a write'
"$DISKTOOL" same "$OUT/foreign.disk" "$OUT/foreign.disk.before" > "$OUT/foreign.host-verify.txt" \
  && pass "foreign: disk file is byte-identical in sector 0" \
  || fail "foreign: sector 0 changed"
cmp -s "$OUT/foreign.disk" "$OUT/foreign.disk.before" \
  && pass "foreign: whole disk file is untouched" \
  || fail "foreign: disk file changed"

# ---- readonly ----
"$DISKTOOL" make "$OUT/readonly.disk"
cp "$OUT/readonly.disk" "$OUT/readonly.disk.before"
run readonly "$OUT/readonly.disk" ",readonly=on"
need readonly 'WSM-K6 VIRTIO-BLK INIT=FAIL blk=11' 'read-only device refused (vbeReadOnly)'
need_koi8u readonly 'WSM-K6 WINDOW line=Диск 00:03.0: збій$' 'window line reports the failure'
never readonly 'WSM-K6 VIRTIO-BLK (READ|WRITE)=' 'no I/O on a refused device'
need readonly 'WSM-K1 INPUT=READY' 'kernel continued after a refused device'
cmp -s "$OUT/readonly.disk" "$OUT/readonly.disk.before" \
  && pass "readonly: disk file is untouched" || fail "readonly: disk file changed"

# ---- absent ----
run absent - ""
need absent 'WSM-K6 VIRTIO-BLK status=absent' 'no virtio-blk: reported absent'
need_koi8u absent 'WSM-K6 WINDOW line=Диск: VirtIO немає$' 'window line says there is no virtio disk'
never absent 'WSM-K6 VIRTIO-BLK (found|mmio|INIT)' 'no device activity without a device'
need absent 'WSM-K1 INPUT=READY' 'kernel continued without a device'


# ---- Komora: the kernel must mount the real image read-only ----
"$KOMORA_TOOL" make "$OUT/komora.disk" > "$OUT/komora.make.txt"
cp "$OUT/komora.disk" "$OUT/komora.disk.before"
run komora "$OUT/komora.disk" ""
need komora 'WSM-K6 VIRTIO-BLK INIT=PASS' 'VirtIO initialized for the Komora image'
need komora 'WSM-K6 VIRTIO-BLK FRAME=NONE' 'Komora is not mistaken for a WSMB sector frame'
need komora 'WSM-K5 KOMORA status=opened generation=3 rings=3' 'kernel opened Komora and verified its latest generation and all rings'
need komora 'WSM-K1 INPUT=READY' 'kernel continued to input after Komora verification'
never komora 'WSM-EXCEPTION' 'no CPU exception while opening Komora'
never komora 'WSM-K6 VIRTIO-BLK WRITE=' 'kernel did not write to the Komora image'
cmp -s "$OUT/komora.disk" "$OUT/komora.disk.before" \
  && pass "komora: whole filesystem image stayed byte-identical" \
  || fail "komora: read-only kernel probe changed the image"

# ---- state: ядро пише нове покоління, і воно переживає перезапуск ----
"$KOMORA_TOOL" make-state "$OUT/state.disk"
run state "$OUT/state.disk" ""
need state 'WSM-K5 KOMORA boots=1' 'first boot committed a new generation'
cp "$OUT/state.serial.txt" "$OUT/state-first.serial.txt"
run state "$OUT/state.disk" ""
need state 'WSM-K5 KOMORA status=opened generation=3 ' 'second boot opened the generations the first one wrote (boots and home)'
need state 'WSM-K5 FILES count=1' 'the home file is still there'
need state 'WSM-K5 KOMORA boots=2' 'the counter survived the reboot'
never state 'WSM-EXCEPTION' 'no CPU exception while writing Komora'

# ---- settings: перетягнутий значок лишається на місці після перезапуску ----
# Один запуск із монітором: вказівник стартує в (480,270) полотна 960x540.
drive_boot() {
  local name="$1" disk="$2" script="$3"
  local log="$OUT/$name.serial.txt" vars="$OUT/$name.vars.fd" sock="$OUT/$name.mon" pid waited=0
  cp "$OVMF_VARS" "$vars"; : > "$log"; rm -f "$sock"
  "$QEMU" -machine q35,vmport=off -accel tcg -cpu qemu64 -m 1024 -display none -vga none \
    -device VGA,vgamem_mb=8,edid=on,xres=1920,yres=1080 \
    -drive "if=pflash,unit=0,format=raw,readonly=on,file=$OVMF_CODE" \
    -drive "if=pflash,unit=1,format=raw,file=$vars" \
    -drive "format=raw,file=$IMAGE,snapshot=on" \
    -drive "if=none,id=k6disk,format=raw,file=$disk" \
    -device "virtio-blk-pci,drive=k6disk,disable-legacy=on" \
    -monitor "unix:$sock,server,nowait" -serial "file:$log" -no-reboot \
    > "$OUT/$name.qemu.stdout" 2> "$OUT/$name.qemu.stderr" &
  pid=$!
  until grep -aqF 'WSM-K1 LOOP=READY' "$log" 2>/dev/null; do
    kill -0 "$pid" 2>/dev/null || break
    sleep 1; waited=$((waited + 1)); [[ $waited -lt $LIMIT ]] || break
  done
  sleep 2
  "$script" "$sock"
  sleep 5
  kill "$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
  tr -d '\000' < "$log" > "$log.clean" && mv "$log.clean" "$log"
}
hmp() { printf '%s\n' "$2" | socat - "UNIX-CONNECT:$1" > /dev/null; sleep 1; }
# Рух миші з очікуванням, доки ядро повідомить нову точку: швидкі пакети PS/2 губляться.
goto() {
  local sock="$1" log="$2" px="$3" py="$4" tx="$5" ty="$6" dx dy waited
  while (( px != tx || py != ty )); do
    dx=$((tx - px)); dy=$((ty - py))
    (( dx > 100 )) && dx=100; (( dx < -100 )) && dx=-100
    (( dy > 100 )) && dy=100; (( dy < -100 )) && dy=-100
    hmp "$sock" "mouse_move $dx $dy 0"
    px=$((px + dx)); py=$((py + dy))
    waited=0
    until grep -aqF "WSM-K1 MOUSE x=$px y=$py" "$log" || [[ $waited -ge 20 ]]; do
      sleep 1; waited=$((waited + 1))
    done
  done
}
# Значок Командера (913,36) -> (613,336).
drag_icon() {
  goto "$1" "$OUT/settings-first.serial.txt" 480 270 913 36
  hmp "$1" 'mouse_button 1'
  goto "$1" "$OUT/settings-first.serial.txt" 913 36 613 336
  hmp "$1" 'mouse_button 0'
}
open_moved_icon() {
  goto "$1" "$OUT/settings-second.serial.txt" 480 270 613 336
  printf 'mouse_button 1\nmouse_button 0\nmouse_button 1\nmouse_button 0\n' | socat - "UNIX-CONNECT:$1" > /dev/null
}
"$KOMORA_TOOL" make-state "$OUT/settings.disk"
drive_boot settings-first "$OUT/settings.disk" drag_icon
need settings-first 'WSM-K5 SETTINGS saved bytes=' 'moving an icon was written to Komora'
never settings-first 'WSM-K5 SETTINGS save=fail' 'no write failure'
drive_boot settings-second "$OUT/settings.disk" open_moved_icon
need settings-second 'WSM-K5 SETTINGS loaded bytes=' 'settings were read back after the reboot'
need settings-second 'WSM-WM OPENED id=' 'the icon opens at its new place'
never settings-second 'WSM-EXCEPTION' 'no CPU exception'

echo "K6_QEMU_FAILURES=$failures"
if [[ $failures -eq 0 ]]; then
  echo "K6_QEMU_VIRTIO_BLK=PASS"
else
  echo "K6_QEMU_VIRTIO_BLK=FAIL"
  exit 1
fi
