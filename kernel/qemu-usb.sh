#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
#
# K6 (#1329): приймальня USB-клавіатури й миші через xHCI у QEMU. Завантажує справжній
# образ ядра (OVMF + TCG) і подає ввід монітором QEMU.
#
#   bash kernel/qemu-usb.sh <wsm-k0-uefi.img> <каталог-артефактів>
#
# Змінні: OVMF_CODE, OVMF_VARS (типово Debian/Ubuntu `ovmf`), QEMU (типово qemu-system-x86_64).
#
# Сценарії:
#   active    xHCI з usb-kbd, usb-mouse і usb-storage, vmport=off (щоб миша була лише
#             відносна). Обидва HID налаштовані, накопичувач пропущено; клавіші, рух
#             униз-праворуч і кнопка доходять до стола; 200 натискань обертають кільця.
#   physical  `-cpu qemu64,-hypervisor`: ядро вважає машину фізичною й контролер не чіпає.
#   empty     xHCI без пристроїв: контролер піднявся, PS/2-клавіатура працює як раніше.
#   plug      на старті USB порожній; клавіатуру й мишу вставляють і виймають на ходу.
#
# USB_TRIAL_IMAGE=<образ, зібраний з WSM_USB_PHYSICAL=1> додає ще два, обидва на
# «фізичній» машині:
#   trial-inspect  нічого не натискати: лише огляд;
#   trial-drive    натиснути U в завантажувачі (USB-клавіатурою, ще через прошивку):
#                  ядро забирає контролер і клавіатура працює.
#
# Це доводить поведінку емульованого контролера QEMU, а не фізичного заліза.
set -euo pipefail

IMAGE="${1:?usage: qemu-usb.sh IMAGE OUTDIR}"
OUT="${2:?usage: qemu-usb.sh IMAGE OUTDIR}"
QEMU="${QEMU:-qemu-system-x86_64}"
OVMF_CODE="${OVMF_CODE:-/usr/share/OVMF/OVMF_CODE_4M.fd}"
OVMF_VARS="${OVMF_VARS:-/usr/share/OVMF/OVMF_VARS_4M.fd}"
BOOT_LIMIT="${USB_BOOT_TIMEOUT:-180}"
KEYS="${USB_KEYS:-200}"

[[ -s "$IMAGE" ]] || { echo "USB-QEMU-FAIL: no kernel image: $IMAGE" >&2; exit 1; }
[[ -r "$OVMF_CODE" && -r "$OVMF_VARS" ]] || { echo "USB-QEMU-FAIL: OVMF not found" >&2; exit 1; }
command -v socat >/dev/null 2>&1 || { echo "USB-QEMU-FAIL: socat is required" >&2; exit 1; }

mkdir -p "$OUT"
failures=0
fail() { echo "FAIL $*"; failures=$((failures + 1)); }
pass() { echo "PASS $*"; }

pid=""
log=""
sock=""
cleanup() { [[ -z "$pid" ]] || kill "$pid" 2>/dev/null || true; }
trap cleanup EXIT

# start <назва> <cpu> <машина> [параметри QEMU...]
start() {
  local name="$1" cpu="$2" machine="$3" waited=0
  shift 3
  log="$OUT/$name.serial.txt"
  sock="$OUT/$name.monitor.sock"
  cp "$OVMF_VARS" "$OUT/$name.vars.fd"
  : > "$log"
  rm -f "$sock"
  "$QEMU" -machine "$machine" -accel tcg -cpu "$cpu" -m 1024 -display none -vga none \
    -device "VGA,vgamem_mb=8,edid=on,xres=1920,yres=1080" \
    -drive "if=pflash,unit=0,format=raw,readonly=on,file=$OVMF_CODE" \
    -drive "if=pflash,unit=1,format=raw,file=$OUT/$name.vars.fd" \
    -drive "format=raw,file=$IMAGE,snapshot=on" \
    -serial "file:$log" -monitor "unix:$sock,server,nowait" -no-reboot "$@" \
    > "$OUT/$name.qemu.stdout" 2> "$OUT/$name.qemu.stderr" &
  pid=$!
  local pressed=0
  until grep -aqF 'WSM-K1 LOOP=READY' "$log" 2>/dev/null; do
    if [[ -n "${PRESS:-}" && $pressed -eq 0 ]] && grep -aqF 'USB TRIAL: press U' "$log" 2>/dev/null; then
      mon "sendkey $PRESS"
      pressed=1
    fi
    kill -0 "$pid" 2>/dev/null || break
    sleep 1
    waited=$((waited + 1))
    [[ $waited -lt $BOOT_LIMIT ]] || break
  done
  if ! grep -aqF 'WSM-K1 LOOP=READY' "$log" 2>/dev/null; then
    fail "$name: kernel did not reach the event loop"
    return 1
  fi
  sleep 1
}

stop() {
  kill "$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
  pid=""
}

mon() { printf '%s\n' "$1" | socat - "UNIX-CONNECT:$sock" > /dev/null 2>&1 || true; }

# wait_log <рядок> [секунд]
wait_log() {
  local waited=0 limit="${2:-20}"
  until grep -aqF "$1" "$log" 2>/dev/null; do
    sleep 1
    waited=$((waited + 1))
    [[ $waited -lt $limit ]] || return 1
  done
}

# expect <рядок> <що доводимо>
expect() {
  if wait_log "$1"; then pass "$2"; else fail "$2 (no '$1')"; fi
}

refuse() {
  if grep -aqF "$1" "$log"; then fail "$2 (found '$1')"; else pass "$2"; fi
}

truncate -s 1M "$OUT/usb-storage.img"
printf '\x55\xaa' | dd of="$OUT/usb-storage.img" bs=1 seek=510 conv=notrunc status=none
# Відомий початок сектора: його має показати вікно ~Диски~.
printf 'WSM-USB-STICK' | dd of="$OUT/usb-storage.img" conv=notrunc status=none

echo "== active"
if start active qemu64 q35,vmport=off \
    -device qemu-xhci,id=xhci \
    -drive "if=none,id=stick,format=raw,file=$OUT/usb-storage.img,snapshot=on" \
    -device usb-kbd,bus=xhci.0 -device usb-storage,bus=xhci.0,drive=stick \
    -device usb-mouse,bus=xhci.0; then
  expect 'kind=keyboard' "active: the USB keyboard is configured"
  expect 'kind=mouse' "active: the USB mouse is configured"
  expect 'WSM-K6 XHCI ACTIVE=PASS devices=2 skipped=1 portfail=0' \
    "active: two HID devices, the storage stick is skipped"
  expect 'sectors=2048 bytes=512 sig=55aa' "active: the storage stick is read, sector 0 included"
  expect 'sector=0 row=4 text=0000: 57 53 4D 2D 55 53 42 2D 53 54 49 43 4B' \
    "active: the disk window shows the first sector of the stick"

  mon 'sendkey a'
  expect 'WSM-K6 USB REPORT kind=keyboard' "active: a key arrives over USB"
  expect 'WSM-K1 KEY' "active: the key reaches the desktop"

  # Курсор стартує в центрі кадру стола (тут 960x540); додатні зсуви це праворуч і вниз.
  mon 'mouse_move 30 40'
  expect 'WSM-K6 USB REPORT kind=mouse' "active: motion arrives over USB"
  expect 'WSM-K1 MOUSE x=510 y=310' "active: the cursor moves right and down by the report"
  mon 'mouse_button 1'
  expect 'WSM-K1 BUTTON_DOWN' "active: the button press arrives"
  mon 'mouse_button 0'
  expect 'WSM-K1 BUTTON_UP' "active: the button release arrives"

  before=$(grep -ac 'WSM-K1 KEY' "$log" || true)
  for ((i = 0; i < KEYS; i++)); do
    mon 'sendkey a 20'
    sleep 0.12
  done
  sleep 5
  got=$(( $(grep -ac 'WSM-K1 KEY' "$log" || true) - before ))
  if [[ $got -eq $KEYS ]]; then
    pass "active: $KEYS key presses cross the ring wrap without loss"
  else
    fail "active: $got of $KEYS key presses arrived"
  fi
  refuse 'WSM-K6 USB TRANSFER=FAIL' "active: no transfer errors"
  refuse 'WSM-EXCEPTION' "active: no kernel exception"
fi
stop

echo "== hub"
# Клавіатура й накопичувач за хабом (порти 1.1 і 1.2), миша напряму.
if start hub qemu64 q35,vmport=off \
    -device qemu-xhci,id=xhci \
    -drive "if=none,id=stick,format=raw,file=$OUT/usb-storage.img,snapshot=on" \
    -device usb-hub,bus=xhci.0,port=1 \
    -device usb-kbd,bus=xhci.0,port=1.1 -device usb-storage,bus=xhci.0,port=1.2,drive=stick \
    -device usb-mouse,bus=xhci.0,port=2; then
  expect 'WSM-K6 USB HUB port=' "hub: the hub is configured"
  expect 'kind=keyboard route=1' "hub: the keyboard behind the hub is configured"
  expect 'sectors=2048 bytes=512 sig=55aa' "hub: the storage stick behind the hub is read"
  expect 'sector=0 row=4 text=0000: 57 53 4D 2D 55 53 42 2D 53 54 49 43 4B' \
    "hub: the disk window shows the first sector of the stick"
  expect 'WSM-K6 XHCI ACTIVE=PASS devices=2 skipped=1 portfail=0' \
    "hub: the hub itself is not counted as skipped"
  mon 'sendkey a'
  expect 'WSM-K6 USB REPORT kind=keyboard' "hub: a key arrives through the hub"
  expect 'WSM-K1 KEY' "hub: the key reaches the desktop"
  refuse 'WSM-K6 USB TRANSFER=FAIL' "hub: no transfer errors"
  refuse 'WSM-EXCEPTION' "hub: no kernel exception"
fi
stop

# wait_count <рядок> <скільки> — чекати, доки рядок з'явиться стільки разів.
wait_count() {
  local waited=0
  until [[ $(grep -acF "$1" "$log" || true) -ge $2 ]]; do
    sleep 1
    waited=$((waited + 1))
    [[ $waited -lt 20 ]] || return 1
  done
}

# plugged <рядок> <скільки разів> <що доводимо>
plugged() {
  if wait_count "$1" "$2"; then pass "$3"; else fail "$3 (no $2 x '$1')"; fi
}

echo "== plug"
if start plug qemu64 q35,vmport=off -device qemu-xhci,id=xhci; then
  expect 'WSM-K6 XHCI ACTIVE=PASS devices=0' "plug: the machine starts with no USB devices"
  mon 'device_add usb-kbd,bus=xhci.0,id=kbd'
  plugged 'keyboards=1 mice=0' 1 "plug: a keyboard plugged in later is configured"
  mon 'sendkey a'
  expect 'WSM-K6 USB REPORT kind=keyboard' "plug: its key arrives over USB"
  expect 'WSM-K1 KEY' "plug: the key reaches the desktop"
  mon 'device_add usb-mouse,bus=xhci.0,id=mouse'
  plugged 'keyboards=1 mice=1' 1 "plug: a mouse plugged in later is configured"
  mon 'mouse_move 30 40'
  expect 'WSM-K6 USB REPORT kind=mouse' "plug: its motion arrives over USB"
  mon 'device_del kbd'
  plugged 'WSM-K6 USB UNPLUG' 1 "plug: the unplugged keyboard is noticed"
  plugged 'keyboards=0 mice=1' 1 "plug: the mouse stays"
  # Слоти й сторінки мають повертатися: більше разів, ніж є наборів сторінок.
  cycles=0
  for ((i = 0; i < 12; i++)); do
    mon "device_add usb-kbd,bus=xhci.0,id=k$i"
    wait_count 'keyboards=1 mice=1' $((i + 2)) || break
    mon "device_del k$i"
    wait_count 'keyboards=0 mice=1' $((i + 2)) || break
    cycles=$((cycles + 1))
  done
  if [[ $cycles -eq 12 ]]; then
    pass "plug: twelve plug and unplug rounds"
  else
    fail "plug: only $cycles of 12 rounds worked"
  fi
  refuse 'WSM-K6 USB TRANSFER=FAIL' "plug: unplugging is not reported as a transfer error"
  refuse 'WSM-EXCEPTION' "plug: no kernel exception"
fi
stop

echo "== physical"
if start physical 'qemu64,-hypervisor' q35 \
    -device qemu-xhci,id=xhci -device usb-kbd,bus=xhci.0; then
  expect 'WSM-K6 XHCI ACTIVE=SKIP reason=physical' "physical: the controller is left alone"
  refuse 'WSM-K6 USB DEVICE' "physical: nothing is enumerated"
  refuse 'WSM-EXCEPTION' "physical: no kernel exception"
fi
stop

echo "== empty"
if start empty qemu64 q35 -device qemu-xhci,id=xhci; then
  expect 'WSM-K6 XHCI ACTIVE=PASS devices=0 skipped=0 portfail=0' "empty: the controller runs"
  mon 'sendkey a'
  expect 'WSM-K1 KEY' "empty: the PS/2 keyboard still works"
  refuse 'WSM-K6 USB REPORT' "empty: no USB reports"
  refuse 'WSM-EXCEPTION' "empty: no kernel exception"
fi
stop

if [[ -n "${USB_TRIAL_IMAGE:-}" ]]; then
  IMAGE="$USB_TRIAL_IMAGE"

  echo "== trial-inspect"
  if start trial-inspect 'qemu64,-hypervisor' q35 \
      -device qemu-xhci,id=xhci -device usb-kbd,bus=xhci.0; then
    expect 'WSM-K6 USB CHOICE=inspect' "trial: no key means inspect only"
    expect 'WSM-K6 XHCI ACTIVE=SKIP reason=physical' "trial: the controller is left alone"
    expect 'WSM-K6 WINDOW line=USB: лише огляд' "trial: the screen says so"
    refuse 'WSM-K6 USB DEVICE' "trial: nothing is enumerated"
    refuse 'WSM-EXCEPTION' "trial: no kernel exception"
  fi
  stop

  echo "== trial-drive"
  if PRESS=u start trial-drive 'qemu64,-hypervisor' q35 \
      -device qemu-xhci,id=xhci -device usb-kbd,bus=xhci.0; then
    expect 'WSM-K6 USB CHOICE=drive' "trial: U in the loader reaches the kernel"
    expect 'WSM-K6 XHCI ACTIVE=PASS devices=1' "trial: the kernel takes the controller"
    expect 'WSM-K6 WINDOW line=USB: клав. 1, миші 0, збоїв 0' "trial: the screen says so"
    mon 'sendkey a'
    expect 'WSM-K6 USB REPORT kind=keyboard' "trial: a key arrives over USB"
    refuse 'WSM-EXCEPTION' "trial: no kernel exception"
  fi
  stop
fi

echo "USB_QEMU_FAILURES=$failures"
if [[ $failures -gt 0 ]]; then
  echo "USB_QEMU=FAIL"
  exit 1
fi
echo "USB_QEMU=PASS"
