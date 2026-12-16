#!/usr/bin/env bash
# juv4uk/wsm-os-lisp@f5b78005d448d91bb3f1e3688e49cd47bc49ea88, scripts/run-qemu-uefi.sh + scripts/ovmf-env.sh.
# Changes: capture an actual GOP framebuffer screendump.
set -euo pipefail
if [[ $# -ne 2 ]]; then echo "usage: $0 <uefi-image> <screenshot.ppm>" >&2; exit 2; fi
IMAGE=$1
SCREENSHOT=$2
: "${QEMU_SYSTEM_X86_64:=qemu-system-x86_64}"
: "${WSM_K0_QEMU_TIMEOUT:=45}"
: "${WSM_K1_INPUT_TIMEOUT:=12}"

if [[ -z "${OVMF_CODE:-}" || -z "${OVMF_VARS:-}" ]]; then
  for pair in \
    "/usr/share/OVMF/OVMF_CODE.fd:/usr/share/OVMF/OVMF_VARS.fd" \
    "/usr/share/OVMF/OVMF_CODE_4M.fd:/usr/share/OVMF/OVMF_VARS_4M.fd" \
    "/usr/share/edk2/ovmf/OVMF_CODE.fd:/usr/share/edk2/ovmf/OVMF_VARS.fd"; do
    code=${pair%%:*}
    vars=${pair#*:}
    if [[ -s "$code" && -s "$vars" ]]; then OVMF_CODE=$code; OVMF_VARS=$vars; break; fi
  done
fi
[[ -s "${OVMF_CODE:-}" ]] || { echo "OVMF_CODE missing" >&2; exit 2; }
[[ -s "${OVMF_VARS:-}" ]] || { echo "OVMF_VARS missing" >&2; exit 2; }
[[ -s "$IMAGE" ]] || { echo "UEFI image missing: $IMAGE" >&2; exit 2; }

RUN=$(mktemp -d)
QEMU_PID=""
cleanup() {
  if [[ -n "$QEMU_PID" ]] && kill -0 "$QEMU_PID" 2>/dev/null; then
    kill "$QEMU_PID" 2>/dev/null || true
    wait "$QEMU_PID" 2>/dev/null || true
  fi
  rm -rf "$RUN"
}
trap cleanup EXIT
VARS="$RUN/ovmf-vars.fd"
SERIAL="$RUN/serial.log"
MONITOR="$RUN/monitor.sock"
cp "$OVMF_VARS" "$VARS"
chmod u+w "$VARS"
mkdir -p "$(dirname "$SCREENSHOT")"

"$QEMU_SYSTEM_X86_64" \
  -machine q35 -m 128M -vga std \
  -drive "if=pflash,unit=0,format=raw,readonly=on,file=$OVMF_CODE" \
  -drive "if=pflash,unit=1,format=raw,file=$VARS" \
  -drive "format=raw,file=$IMAGE" \
  -monitor "unix:$MONITOR,server,nowait" \
  -serial "file:$SERIAL" -display none -no-reboot \
  >"$RUN/qemu.stdout" 2>"$RUN/qemu.stderr" &
QEMU_PID=$!

wait_marker() {
  local marker="$1"
  local timeout="$2"
  local deadline=$((SECONDS + timeout))
  while (( SECONDS < deadline )); do
    if grep -Fq "$marker" "$SERIAL" 2>/dev/null; then return 0; fi
    if [[ "$marker" != WSM-EXCEPTION* ]] &&
       grep -Fq "WSM-EXCEPTION" "$SERIAL" 2>/dev/null; then
      cat "$SERIAL" "$RUN/qemu.stderr" >&2
      echo "unexpected fatal CPU exception while waiting for: $marker" >&2
      return 1
    fi
    if ! kill -0 "$QEMU_PID" 2>/dev/null; then
      cat "$SERIAL" "$RUN/qemu.stderr" >&2
      return 1
    fi
    sleep 0.1
  done
  cat "$SERIAL" "$RUN/qemu.stderr" >&2
  echo "QEMU serial marker timeout: $marker" >&2
  return 1
}

wait_marker "WSM-K0 FRAME status=ok" "$WSM_K0_QEMU_TIMEOUT" || exit 1
monitor_deadline=$((SECONDS + 10))
while [[ ! -S "$MONITOR" ]] && (( SECONDS < monitor_deadline )); do sleep 0.1; done
[[ -S "$MONITOR" ]] || { echo "QEMU monitor socket missing" >&2; exit 1; }
printf 'screendump %s\n' "$SCREENSHOT" | socat - "UNIX-CONNECT:$MONITOR" > "$RUN/screendump.txt"
[[ -s "$SCREENSHOT" ]] || { cat "$RUN/screendump.txt" >&2; echo "screendump missing" >&2; exit 1; }
[[ "$(head -c 2 "$SCREENSHOT")" == "P6" ]] || { echo "screendump is not binary PPM" >&2; exit 1; }
# H1: ядро має назвати своє залізо. 8086:29c0 це міст хоста машини q35.
for expected in 'WSM-HW cpu vendor=' 'WSM-HW mem regions=' 'WSM-HW pci 00:00.0 8086:29c0 class=060000' 'WSM-HW acpi revision='; do
  grep -Fq "$expected" "$SERIAL" || { cat "$SERIAL" >&2; echo "H1 missing: $expected" >&2; exit 1; }
done
wait_marker "WSM-K1 EXCEPTIONS=READY" "$WSM_K0_QEMU_TIMEOUT" || exit 1
wait_marker "WSM-K1 TIMER=PASS" "$WSM_K0_QEMU_TIMEOUT" || exit 1
wait_marker "WSM-K1 INPUT=READY" "$WSM_K0_QEMU_TIMEOUT" || exit 1

# QEMU injects through the emulated i8042. HMP mouse_move sends relative deltas;
# mouse_button is a bitmask (1=left pressed, 0=released).
printf 'sendkey a\n' | socat - "UNIX-CONNECT:$MONITOR" > "$RUN/monitor-key-initial.txt"
wait_marker "WSM-K1 KEY" "$WSM_K1_INPUT_TIMEOUT" || exit 1
wait_marker "WSM-K2 WINDOW=KEY id=2 key=97" "$WSM_K1_INPUT_TIMEOUT" || exit 1

# The decoder starts at (480,270). Move to the exposed title of window 1 at (300,165).
printf 'mouse_move -100 -60 0\n' | socat - "UNIX-CONNECT:$MONITOR" > "$RUN/monitor-mouse-1.txt"
wait_marker "WSM-K1 MOUSE x=380 y=210" "$WSM_K1_INPUT_TIMEOUT" || exit 1
printf 'mouse_move -80 -45 0\n' | socat - "UNIX-CONNECT:$MONITOR" > "$RUN/monitor-mouse-2.txt"
wait_marker "WSM-K1 MOUSE x=300 y=165" "$WSM_K1_INPUT_TIMEOUT" || exit 1
printf 'mouse_button 1\n' | socat - "UNIX-CONNECT:$MONITOR" > "$RUN/monitor-button-down.txt"
wait_marker "WSM-K1 BUTTON_DOWN" "$WSM_K1_INPUT_TIMEOUT" || exit 1
wait_marker "WSM-K2 WINDOW=FOCUSED id=1" "$WSM_K1_INPUT_TIMEOUT" || exit 1

# Drag window 1 by (+30,+35): origin (250,160) becomes (280,195).
printf 'mouse_move 30 35 0\n' | socat - "UNIX-CONNECT:$MONITOR" > "$RUN/monitor-drag.txt"
wait_marker "WSM-K2 WINDOW=MOVED id=1 x=280 y=195" "$WSM_K1_INPUT_TIMEOUT" || exit 1
printf 'mouse_button 0\n' | socat - "UNIX-CONNECT:$MONITOR" > "$RUN/monitor-button-up.txt"
wait_marker "WSM-K1 BUTTON_UP" "$WSM_K1_INPUT_TIMEOUT" || exit 1

printf 'sendkey a\n' | socat - "UNIX-CONNECT:$MONITOR" > "$RUN/monitor-key-focused.txt"
wait_marker "WSM-K2 WINDOW=KEY id=1 key=97" "$WSM_K1_INPUT_TIMEOUT" || exit 1

# Close control of the moved window is centred at (582,199); move there by safe deltas.
printf 'mouse_move 100 -1 0\n' | socat - "UNIX-CONNECT:$MONITOR" > "$RUN/monitor-close-1.txt"
wait_marker "WSM-K1 MOUSE x=430 y=199" "$WSM_K1_INPUT_TIMEOUT" || exit 1
printf 'mouse_move 100 0 0\n' | socat - "UNIX-CONNECT:$MONITOR" > "$RUN/monitor-close-2.txt"
wait_marker "WSM-K1 MOUSE x=530 y=199" "$WSM_K1_INPUT_TIMEOUT" || exit 1
printf 'mouse_move 52 0 0\n' | socat - "UNIX-CONNECT:$MONITOR" > "$RUN/monitor-close-3.txt"
wait_marker "WSM-K1 MOUSE x=582 y=199" "$WSM_K1_INPUT_TIMEOUT" || exit 1
printf 'mouse_button 1\n' | socat - "UNIX-CONNECT:$MONITOR" > "$RUN/monitor-close-down.txt"
wait_marker "WSM-K2 WINDOW=CLOSED id=1" "$WSM_K1_INPUT_TIMEOUT" || exit 1

# NMI is the final fatal-path probe: vector 2 must be printed before the CPU halts.
printf 'nmi\n' | socat - "UNIX-CONNECT:$MONITOR" > "$RUN/monitor-nmi.txt"
wait_marker "WSM-EXCEPTION vector=0x00000002 error=0x00000000" "$WSM_K1_INPUT_TIMEOUT" || exit 1

echo "H1_HW_REPORT=PASS"
echo "K0_UEFI_QEMU_BOOT=PASS"
echo "K0_FRAMEBUFFER=PASS"
echo "K1_IRQ0_MASKED_NEGATIVE=PASS"
echo "K1_PS2_KEYBOARD_IRQ=PASS"
echo "K1_PS2_MOUSE_IRQ=PASS"
echo "K2_WINDOW_FOCUS=PASS"
echo "K2_WINDOW_DRAG=PASS"
echo "K2_WINDOW_KEY_DELIVERY=PASS"
echo "K2_WINDOW_CLOSE=PASS"
echo "K1_EXCEPTION_NMI_DIAGNOSTIC=PASS"
cat "$SERIAL"
