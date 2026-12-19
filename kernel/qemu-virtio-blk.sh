#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
#
# K6: приймальня VirtIO-blk у QEMU. Завантажу╓ справжн╕й образ ядра (OVMF + TCG) ╕з
# тимчасовими дисками й перев╕ря╓ маркери сер╕алу та вм╕ст диска на хост╕.
#
#   bash kernel/qemu-virtio-blk.sh <wsm-k0-uefi.img> <каталог-артефакт╕в> <шлях-до-wsm_k6_disk>
#
# Зм╕нн╕: OVMF_CODE, OVMF_VARS (типово Debian/Ubuntu `ovmf`), QEMU (типово qemu-system-x86_64).
#
# Сценар╕╖ (кожен це окремий запуск ядра; образ ядра в╕дкрито лише на читання, snapshot):
#   scratch    диск ╕з кадром WSMB "WSM-K6 SCRATCH INITIAL": init, читання, кадр, ЗАПИС,
#              читання назад; пот╕м ХОСТ сам розбира╓ файл диска й бачить "...WRITTEN".
#   foreign    диск без кадру WSMB: init ╕ читання проходять, запису НЕМА╢, сектор 0 не зм╕нився.
#   readonly   той самий scratch-диск, але read-only=on: пристр╕й пропону╓ RO, ядро в╕дмовля╓
#              ╕ живе дал╕.
#   absent     без VirtIO: status=absent, а ст╕л усе одно п╕днявся.
#
# Це доводить повед╕нку емульованого пристрою QEMU, а не ф╕зичного зал╕за.
set -euo pipefail

IMAGE="${1:?usage: qemu-virtio-blk.sh IMAGE OUTDIR DISKTOOL}"
OUT="${2:?usage: qemu-virtio-blk.sh IMAGE OUTDIR DISKTOOL}"
DISKTOOL="${3:?usage: qemu-virtio-blk.sh IMAGE OUTDIR DISKTOOL}"
QEMU="${QEMU:-qemu-system-x86_64}"
OVMF_CODE="${OVMF_CODE:-/usr/share/OVMF/OVMF_CODE_4M.fd}"
OVMF_VARS="${OVMF_VARS:-/usr/share/OVMF/OVMF_VARS_4M.fd}"
LIMIT="${K6_TIMEOUT:-120}"

[[ -s "$IMAGE" ]] || { echo "K6-QEMU-FAIL: no kernel image: $IMAGE" >&2; exit 1; }
[[ -x "$DISKTOOL" ]] || { echo "K6-QEMU-FAIL: no disk tool: $DISKTOOL" >&2; exit 1; }
[[ -r "$OVMF_CODE" && -r "$OVMF_VARS" ]] || { echo "K6-QEMU-FAIL: OVMF not found" >&2; exit 1; }
mkdir -p "$OUT"
failures=0

fail() { echo "FAIL $*"; failures=$((failures + 1)); }
pass() { echo "PASS $*"; }

# run <сценар╕й> <файл-диска|-> <додатков╕ параметри пристрою>
# Завершу╓ QEMU, щойно ядро надрукувало останн╕й маркер проби (або вичерпано LIMIT).
run() {
  local name="$1" disk="$2" device_opts="$3"
  local log="$OUT/$name.serial.txt" vars="$OUT/$name.vars.fd" pid
  cp "$OVMF_VARS" "$vars"
  : > "$log"
  local args=(-machine q35 -accel tcg -cpu qemu64 -m 1024 -display none -vga std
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
  local waited=0
  # Остання под╕я проби: або status=, або одна з к╕нцевих в╕дмов, або сам запис/пропуск запису.
  until grep -aqE 'WSM-K6 VIRTIO-BLK (status=|INIT=FAIL|READ=FAIL|FRAME=NONE|WRITE=)' "$log" 2>/dev/null; do
    kill -0 "$pid" 2>/dev/null || break
    sleep 1; waited=$((waited + 1))
    [[ $waited -lt $LIMIT ]] || break
  done
  # Дати ядру дописати рядок ╕ п╕днятися до циклу под╕й.
  sleep 3
  kill "$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
  tr -d '\000' < "$log" > "$log.clean" && mv "$log.clean" "$log"
}

has() { grep -aqE -- "$2" "$OUT/$1.serial.txt"; }
need() { if has "$1" "$2"; then pass "$1: $3"; else fail "$1: $3 (pattern: $2)"; fi; }
never() { if has "$1" "$2"; then fail "$1: $3 (unexpected: $2)"; else pass "$1: $3"; fi; }

has_koi8u() {
  local pattern
  pattern="$(printf '%s' "$2" | iconv -f UTF-8 -t KOI8-U)" || {
    echo "K6-QEMU-FAIL: cannot convert assertion to KOI8-U" >&2
    return 2
  }
  LC_ALL=C grep -aqE -- "$pattern" "$OUT/$1.serial.txt"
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
need_koi8u scratch 'WSM-K6 WINDOW line=Диск 00:03.0: читання, запис$' 'the line the System window shows names the disk and what was proven'
need scratch 'WSM-K6 VIRTIO-BLK found pci=00:0[0-9a-f]\.0' 'virtio-blk found by PCI discovery'
need scratch 'WSM-K6 VIRTIO-BLK mmio pml4=[0-9]+ common=0x[0-9a-f]{16} notify=0x[0-9a-f]{16} mult=[0-9]+' 'BAR regions mapped and reported'
need scratch 'WSM-K6 VIRTIO-BLK INIT=PASS features=0x0000000200000000|WSM-K6 VIRTIO-BLK INIT=PASS features=0x0000000100000200' 'VERSION_1|FLUSH negotiated, nothing else'
need scratch 'WSM-K6 VIRTIO-BLK READ=PASS' 'sector 0 read through the virtqueue'
need scratch 'WSM-K6 VIRTIO-BLK FRAME=PASS len=22 text=WSM-K6 SCRATCH INITIAL' 'sector 0 is a valid WSMB frame with the expected payload'
need scratch 'WSM-K6 VIRTIO-BLK WRITE=PASS READBACK=PASS' 'write + flush + read back through the device'
need scratch 'WSM-K1 INPUT=READY' 'kernel continued to the input loop after the probe'
need_koi8u scratch 'WSM-K6 DISKS disk=[0-9] sectors=1 name=VirtIO 00:03\.0, лише сектор 0$' 'the VirtIO disk is listed with its sector-0 limit'
need scratch 'WSM-K6 DISKWIN disk=[0-9] sector=0 row=5 text=0010: 57 53 4D 2D 4B 36 20 53 43 52 41 54 43 48 20 57 \|WSM-K6 SCRATCH W\|' 'the Disks window shows sector 0 as written by the probe'
never scratch 'DISKWIN disk=0 sector=1 row=[0-9]+ text=[0-9A-F]{4}: ' 'VirtIO (disk 0, registered first) shows no bytes of any sector past 0'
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
need_koi8u readonly 'WSM-K6 WINDOW line=Диск 00:03.0: зб╕й$' 'window line reports the failure'
never readonly 'WSM-K6 VIRTIO-BLK (READ|WRITE)=' 'no I/O on a refused device'
need readonly 'WSM-K1 INPUT=READY' 'kernel continued after a refused device'
cmp -s "$OUT/readonly.disk" "$OUT/readonly.disk.before" \
  && pass "readonly: disk file is untouched" || fail "readonly: disk file changed"

# ---- absent ----
run absent - ""
need absent 'WSM-K6 VIRTIO-BLK status=absent' 'no virtio-blk: reported absent'
need_koi8u absent 'WSM-K6 WINDOW line=Диск: VirtIO нема╓$' 'window line says there is no virtio disk'
never absent 'WSM-K6 VIRTIO-BLK (found|mmio|INIT)' 'no device activity without a device'
need absent 'WSM-K1 INPUT=READY' 'kernel continued without a device'

echo "K6_QEMU_FAILURES=$failures"
if [[ $failures -eq 0 ]]; then
  echo "K6_QEMU_VIRTIO_BLK=PASS"
else
  echo "K6_QEMU_VIRTIO_BLK=FAIL"
  exit 1
fi
