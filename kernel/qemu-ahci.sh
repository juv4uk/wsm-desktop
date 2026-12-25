#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
#
# K6: приймальня AHCI (SATA) у QEMU. Завантажує справжній образ ядра (OVMF + TCG)
# з тимчасовими дисками й перевіряє маркери серіалу та те, що файли дисків не змінились.
#
#   bash kernel/qemu-ahci.sh <wsm-k0-uefi.img> <каталог-артефактів> <шлях-до-wsm_k6_disk> <шлях-до-wsm_komora_tool>
#
# Змінні: OVMF_CODE, OVMF_VARS (типово Debian/Ubuntu `ovmf`), QEMU (типово qemu-system-x86_64).
#
# Сценарії (кожен це окремий запуск ядра; образ ядра відкрито лише на читання, snapshot):
#   active     q35 має вбудований AHCI. Образ ядра на порту 0, диск зі кадром WSMB на іншому порту.
#              Режим active (гіпервізор видно): IDENTIFY і читання сектора 0 на кожному диску,
#              кадр "WSM-K6 SCRATCH INITIAL" розпізнано, файл диска побайтово той самий.
#   inventory  те саме, але `-cpu qemu64,-hypervisor`: ядро вважає машину фізичною. Лише огляд
#              регістрів: жодного IDENTIFY, жодного читання, жодних записів у регістри портів.
#              Це шлях, яким ядро піде на справжньому H170.
#   foreign    диск без кадру WSMB: читання проходить, кадру немає, файл не змінився.
#   store      диск стану «Комори» на SATA, VirtIO немає: два запуски поспіль, лічильник
#              запусків росте 1 -> 2 (WRITE DMA EXT і FLUSH CACHE EXT), диск змінився.
#   absent     машина без AHCI (q35,sata=off, образ ядра на NVMe): status=absent, стіл піднявся.
#
# Це доводить поведінку емульованого контролера QEMU, а не фізичного заліза.
set -euo pipefail

IMAGE="${1:?usage: qemu-ahci.sh IMAGE OUTDIR DISKTOOL}"
OUT="${2:?usage: qemu-ahci.sh IMAGE OUTDIR DISKTOOL}"
DISKTOOL="${3:?usage: qemu-ahci.sh IMAGE OUTDIR DISKTOOL}"
QEMU="${QEMU:-qemu-system-x86_64}"
OVMF_CODE="${OVMF_CODE:-/usr/share/OVMF/OVMF_CODE_4M.fd}"
OVMF_VARS="${OVMF_VARS:-/usr/share/OVMF/OVMF_VARS_4M.fd}"
LIMIT="${K6_TIMEOUT:-120}"

[[ -s "$IMAGE" ]] || { echo "K6-AHCI-QEMU-FAIL: no kernel image: $IMAGE" >&2; exit 1; }
[[ -x "$DISKTOOL" ]] || { echo "K6-AHCI-QEMU-FAIL: no disk tool: $DISKTOOL" >&2; exit 1; }
KOMORATOOL="${4:?usage: qemu-ahci.sh IMAGE OUTDIR DISKTOOL KOMORATOOL}"
[[ -x "$KOMORATOOL" ]] || { echo "K6-AHCI-QEMU-FAIL: no komora tool: $KOMORATOOL" >&2; exit 1; }
[[ -r "$OVMF_CODE" && -r "$OVMF_VARS" ]] || { echo "K6-AHCI-QEMU-FAIL: OVMF not found" >&2; exit 1; }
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

# run <сценарій> <файл-диска|-> <cpu> <machine> <boot: ahci|nvme>
run() {
  local name="$1" disk="$2" cpu="$3" machine="$4" boot="$5"
  local log="$OUT/$name.serial.txt" vars="$OUT/$name.vars.fd" pid
  cp "$OVMF_VARS" "$vars"
  : > "$log"
  # Keep OVMF's static GOP mode table at Full HD via an 8-MiB VGA framebuffer.
  local args=(-machine "$machine" -accel tcg -cpu "$cpu" -m 1024 -display none -vga none -device VGA,vgamem_mb=8,edid=on,xres=1920,yres=1080
    -drive "if=pflash,unit=0,format=raw,readonly=on,file=$OVMF_CODE"
    -drive "if=pflash,unit=1,format=raw,file=$vars"
    -serial "file:$log" -no-reboot)
  if [[ "$boot" == nvme ]]; then
    args+=(-drive "if=none,id=k6boot,format=raw,file=$IMAGE,snapshot=on"
      -device "nvme,drive=k6boot,serial=k6boot")
  else
    args+=(-drive "format=raw,file=$IMAGE,snapshot=on")
  fi
  if [[ "$disk" != "-" ]]; then
    args+=(-drive "if=none,id=k6disk,format=raw,file=$disk"
      -device "ide-hd,drive=k6disk,bus=ide.2")
  fi
  printf '%q ' "$QEMU" "${args[@]}" > "$OUT/$name.qemu.command"
  "$QEMU" "${args[@]}" > "$OUT/$name.qemu.stdout" 2> "$OUT/$name.qemu.stderr" &
  pid=$!
  wait_for "$name" "$pid" "$log" 'WSM-K6 AHCI status=(done|absent|skip|fail)'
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

# ---- active ----
"$DISKTOOL" make "$OUT/active.disk"
cp "$OUT/active.disk" "$OUT/active.disk.before"
run active "$OUT/active.disk" qemu64 q35 ahci
need active 'WSM-K1 EXCEPTIONS=READY' 'kernel reached exception handlers before the probe'
need active 'WSM-K6 AHCI mode=active reason=hypervisor' 'hypervisor seen: active mode chosen'
need active 'WSM-K6 AHCI found pci=00:1f\.2 abar=0x[0-9a-f]{16} vs=0x[0-9a-f]{8} ports=[0-9]+ slots=[0-9]+ s64=[01] ae=[01] sata=2 controllers=1 readonly=1' 'ICH9 AHCI found by class code; two SATA disks seen'
need active 'WSM-K6 AHCI port=0 det=3 ipm=1 sig=0x00000101 kind=sata' 'port 0: ATA signature'
need active 'WSM-K6 AHCI port=2 det=3 ipm=1 sig=0x00000101 kind=sata' 'port 2: ATA signature'
need active 'WSM-K6 AHCI port=0 IDENTIFY=PASS sectors=[0-9]+ model=QEMU HARDDISK' 'IDENTIFY on the boot image port'
need active 'WSM-K6 AHCI port=2 IDENTIFY=PASS sectors=[0-9]+ model=QEMU HARDDISK' 'IDENTIFY on the scratch port'
need active 'WSM-K6 AHCI port=0 READ=PASS' 'sector 0 read on the boot image (READ DMA EXT)'
need active 'WSM-K6 AHCI port=0 FRAME=NONE' 'the boot image sector 0 is not a WSMB frame'
need active 'WSM-K6 AHCI port=2 READ=PASS' 'sector 0 read on the scratch disk'
need active 'WSM-K6 AHCI port=2 FRAME=PASS len=22 text=WSM-K6 SCRATCH INITIAL' 'scratch disk carries the expected WSMB frame'
need active 'WSM-K6 AHCI status=done disks=2 read=2' 'both disks counted'
need_koi8u active 'WSM-K6 WINDOW line=SATA 00:1f\.2: диск 2, читання$' 'the line the System window shows names the controller and what was proven'
need active 'WSM-K1 INPUT=READY' 'kernel continued to the input loop after the probe'
need_koi8u active 'WSM-K6 DISKS disk=0 sectors=[0-9]+ name=SATA 00:1f\.2 порт 0$' 'the boot disk is listed for the Disks window'
need_koi8u active 'WSM-K6 DISKS disk=1 sectors=[0-9]+ name=SATA 00:1f\.2 порт 2$' 'the scratch disk is listed'
need active 'WSM-K6 DISKWIN disk=0 sector=1 row=4 text=0000: 45 46 49 20 50 41 52 54' 'the Disks window shows the GPT header (EFI PART) from sector 1'
need active 'WSM-K6 DISKWIN disk=1 sector=0 row=4 text=0000: 57 53 4D 42 01 00 00 00 16 00 00 00 .*\|WSMB' 'the Disks window shows the WSMB frame of the scratch disk'
never_koi8u active 'байтів нема' 'no disk read failed in the Disks window'
never active 'WSM-EXCEPTION' 'no CPU exception'
never active 'AHCI port=[0-9]+ (IDENTIFY|READ)=FAIL' 'no failed command'
cmp -s "$OUT/active.disk" "$OUT/active.disk.before" \
  && pass "active: scratch disk file is byte-identical (nothing was written)" \
  || fail "active: scratch disk file changed"

# ---- inventory (ядро вважає машину фізичною) ----
"$DISKTOOL" make "$OUT/inventory.disk"
cp "$OUT/inventory.disk" "$OUT/inventory.disk.before"
run inventory "$OUT/inventory.disk" qemu64,-hypervisor q35 ahci
need inventory 'WSM-K6 AHCI mode=inventory reason=physical' 'no hypervisor bit: inventory mode chosen'
need inventory 'WSM-K6 AHCI found pci=00:1f\.2 .* sata=2 controllers=1 readonly=1' 'controller and disks seen by register reads only'
need inventory 'WSM-K6 AHCI port=0 det=3 ipm=1 sig=0x00000101 kind=sata' 'port 0 described from registers'
need inventory 'WSM-K6 AHCI port=2 det=3 ipm=1 sig=0x00000101 kind=sata' 'port 2 described from registers'
need inventory 'WSM-K6 AHCI status=done disks=2 read=0' 'nothing was read'
need_koi8u inventory 'WSM-K6 WINDOW line=SATA 00:1f\.2: дисків 2 \(огляд\)$' 'window line says inventory only'
never inventory 'AHCI port=[0-9]+ (IDENTIFY|READ|FRAME)' 'no command was issued to any disk'
need inventory 'WSM-K1 INPUT=READY' 'kernel continued after the inventory'
need inventory 'WSM-K6 DISKS count=0' 'on a physical machine the Disks window has nothing to read'
never inventory 'WSM-EXCEPTION' 'no CPU exception'
cmp -s "$OUT/inventory.disk" "$OUT/inventory.disk.before" \
  && pass "inventory: disk file is byte-identical" || fail "inventory: disk file changed"

# ---- foreign (диск без кадру WSMB) ----
"$DISKTOOL" make-raw "$OUT/foreign.disk"
cp "$OUT/foreign.disk" "$OUT/foreign.disk.before"
run foreign "$OUT/foreign.disk" qemu64 q35 ahci
need foreign 'WSM-K6 AHCI port=2 READ=PASS' 'raw read of a non-WSM disk'
need foreign 'WSM-K6 AHCI port=2 FRAME=NONE' 'no WSMB frame reported'
need foreign 'WSM-K6 AHCI status=done disks=2 read=2' 'disks read, no frame needed'
cmp -s "$OUT/foreign.disk" "$OUT/foreign.disk.before" \
  && pass "foreign: disk file is byte-identical" || fail "foreign: disk file changed"

# ---- store (налаштування й лічильник на SATA-диску) ----
"$KOMORATOOL" make-state "$OUT/store.disk" 16
cp "$OUT/store.disk" "$OUT/store.disk.before"
run store1 "$OUT/store.disk" qemu64 q35 ahci
need store1 'WSM-K5 KOMORA sata port=2 generation=[0-9]+ rings=[0-9]+' 'the store volume is found on the SATA disk'
need store1 'WSM-K5 KOMORA boots=1' 'first boot is counted'
need store1 'WSM-K5 FILES count=1' 'the first boot creates the home package'
never store1 'KOMORA write=fail' 'the commit succeeded'
never store1 'WSM-EXCEPTION' 'no CPU exception'
cmp -s "$OUT/store.disk" "$OUT/store.disk.before" \
  && fail "store1: disk file did not change" || pass "store1: the disk was written"
run store2 "$OUT/store.disk" qemu64 q35 ahci
need store2 'WSM-K5 KOMORA boots=2' 'the count survived a reboot'
need store2 'WSM-K5 FILES count=1' 'the home file survived a reboot'
never store2 'KOMORA write=fail' 'the second commit succeeded'
# Фізична машина той самий диск не відкриває й не змінює.
cp "$OUT/store.disk" "$OUT/store.disk.before"
run store-physical "$OUT/store.disk" qemu64,-hypervisor q35 ahci
never store-physical 'WSM-K5 KOMORA (sata|boots)' 'no store is opened on a physical machine'
cmp -s "$OUT/store.disk" "$OUT/store.disk.before" \
  && pass "store-physical: disk file is byte-identical" || fail "store-physical: disk file changed"

# ---- absent ----
run absent - qemu64 q35,sata=off nvme
need absent 'WSM-K6 AHCI status=absent' 'no AHCI controller: reported absent'
need_koi8u absent 'WSM-K6 WINDOW line=SATA: контролера немає$' 'window line says there is no SATA controller'
never absent 'WSM-K6 AHCI (found|mode|port)' 'no controller activity without a controller'
need absent 'WSM-K1 INPUT=READY' 'kernel continued without a controller'

echo "K6_AHCI_QEMU_FAILURES=$failures"
if [[ $failures -eq 0 ]]; then
  echo "K6_QEMU_AHCI=PASS"
else
  echo "K6_QEMU_AHCI=FAIL"
  exit 1
fi
