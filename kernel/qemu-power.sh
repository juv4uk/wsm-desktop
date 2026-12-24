#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
#
# #1817: приймальня живлення в QEMU. Завантажує справжній образ ядра (OVMF + TCG),
# перевіряє прямі клавіатурні шляхи й фактичний вибір power-пунктів у меню з
# підтвердженням «Так». Кожен сценарій має завершити гостьову машину самостійно.
#
#   bash kernel/qemu-power.sh <wsm-k0-uefi.img> <каталог-артефактів>
#
# Змінні: OVMF_CODE, OVMF_VARS (типово Debian/Ubuntu `ovmf`), QEMU (типово qemu-system-x86_64),
# POWER_BOOT_TIMEOUT (типово 180 с), POWER_EXIT_TIMEOUT (типово 30 с).
#
# Сценарії:
#   shutdown       Ctrl+Alt+Shift+Backspace: прямий шлях до ACPI S5.
#   reboot         Ctrl+Alt+Shift+Delete: прямий шлях до reset.
#   menu-reboot    F10, Down, Down, Enter, Shift+Tab, Enter:
#                  «Файл → Перезавантажити → Так».
#   menu-shutdown  F10, Down, Down, Down, Enter, Shift+Tab, Enter:
#                  «Файл → Вимкнути → Так».
#
# У меню перший Down відкриває список на «Вийти», другий переходить до першої
# power-дії, третій — до другої. У діалозі спершу сфокусовано «Скасувати»,
# тому Shift+Tab явно переводить фокус на «Так» перед Enter.
#
# Shift у комбінації обов'язковий: приймання ISO (kernel/run-qemu.sh) надсилає
# звичайний Ctrl+Alt+Del у власному сценарії столу, і живлення не має на нього реагувати.
#
# Маркер «requested» ядро друкує до запису в порт: S5 і reset гасять машину
# одразу, тому рядок після команди може не встигнути в серіал. Доказом
# виконання є те, що машина пішла сама.
#
# Що це доводить: обидва прямі шляхи ядра й обидва UI-шляхи «меню → підтвердження
# → виконавець живлення → порт» завершують гостьову машину в QEMU. Чого не
# доводить: роботу на фізичній H170.
set -euo pipefail
LC_ALL=C
export LC_ALL

IMAGE="${1:?usage: qemu-power.sh IMAGE OUTDIR}"
OUT="${2:?usage: qemu-power.sh IMAGE OUTDIR}"
QEMU="${QEMU:-qemu-system-x86_64}"
OVMF_CODE="${OVMF_CODE:-/usr/share/OVMF/OVMF_CODE_4M.fd}"
OVMF_VARS="${OVMF_VARS:-/usr/share/OVMF/OVMF_VARS_4M.fd}"
BOOT_LIMIT="${POWER_BOOT_TIMEOUT:-180}"
EXIT_LIMIT="${POWER_EXIT_TIMEOUT:-30}"

[[ -s "$IMAGE" ]] || { echo "POWER-QEMU-FAIL: no kernel image: $IMAGE" >&2; exit 1; }
[[ -r "$OVMF_CODE" && -r "$OVMF_VARS" ]] || { echo "POWER-QEMU-FAIL: OVMF not found" >&2; exit 1; }
command -v socat >/dev/null 2>&1 || { echo "POWER-QEMU-FAIL: socat is required" >&2; exit 1; }

mkdir -p "$OUT"
failures=0
fail() { echo "FAIL $*"; failures=$((failures + 1)); }
pass() { echo "PASS $*"; }

# scenario <назва> <режим direct|menu> <послідовність клавіш> <дія> <що доводимо>
scenario() {
  local name="$1" mode="$2" keys="$3" action="$4" why="$5"
  local log="$OUT/$name.serial.txt" sock="$OUT/$name.monitor.sock"
  local vars="$OUT/$name.vars.fd" pid waited exited
  local key key_index
  local -a sequence=()

  cp "$OVMF_VARS" "$vars"
  : > "$log"
  "$QEMU" -machine q35 -accel tcg -cpu qemu64 -m 1024 -display none -vga none \
    -device "VGA,vgamem_mb=8,edid=on,xres=1920,yres=1080" \
    -drive "if=pflash,unit=0,format=raw,readonly=on,file=$OVMF_CODE" \
    -drive "if=pflash,unit=1,format=raw,file=$vars" \
    -drive "format=raw,file=$IMAGE,snapshot=on" \
    -serial "file:$log" -monitor "unix:$sock,server,nowait" -no-reboot \
    > "$OUT/$name.qemu.stdout" 2> "$OUT/$name.qemu.stderr" &
  pid=$!

  waited=0
  until grep -aqF 'WSM-K1 INPUT=READY' "$log" 2>/dev/null; do
    kill -0 "$pid" 2>/dev/null || break
    sleep 1
    waited=$((waited + 1))
    [[ $waited -lt $BOOT_LIMIT ]] || break
  done

  if ! grep -aqF 'WSM-K1 INPUT=READY' "$log" 2>/dev/null; then
    fail "$name: kernel did not reach the event loop"
    kill "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
    return
  fi

  waited=0
  while [[ ! -S "$sock" ]] && [[ $waited -lt 50 ]]; do
    sleep 0.2
    waited=$((waited + 1))
  done
  if [[ ! -S "$sock" ]]; then
    fail "$name: QEMU monitor socket missing"
    kill "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
    return
  fi

  case "$mode" in
    direct|menu) ;;
    *)
      fail "$name: unknown input mode $mode"
      kill "$pid" 2>/dev/null || true
      wait "$pid" 2>/dev/null || true
      return
      ;;
  esac
  read -r -a sequence <<< "$keys"
  key_index=0
  for key in "${sequence[@]}"; do
    if ! printf 'sendkey %s\n' "$key" |
         socat - "UNIX-CONNECT:$sock" > "$OUT/$name.monitor-key-$key_index.txt"; then
      fail "$name: QEMU rejected key $key"
      kill "$pid" 2>/dev/null || true
      wait "$pid" 2>/dev/null || true
      return
    fi
    key_index=$((key_index + 1))
    if [[ "$mode" == "menu" ]]; then
      sleep 0.25
    fi
  done

  waited=0
  until grep -aqF "WSM-POWER action=$action requested" "$log" 2>/dev/null; do
    kill -0 "$pid" 2>/dev/null || break
    sleep 1
    waited=$((waited + 1))
    [[ $waited -lt 30 ]] || break
  done

  # Машина мусить піти сама: S5 гасить QEMU, reset із -no-reboot теж завершує його.
  exited=0
  waited=0
  while kill -0 "$pid" 2>/dev/null; do
    sleep 1
    waited=$((waited + 1))
    [[ $waited -lt $EXIT_LIMIT ]] || break
  done
  if kill -0 "$pid" 2>/dev/null; then
    kill "$pid" 2>/dev/null || true
  else
    exited=1
  fi
  wait "$pid" 2>/dev/null || true
  tr -d '\000' < "$log" > "$log.clean" && mv "$log.clean" "$log"

  if grep -aqF "WSM-POWER action=$action requested" "$log"; then
    pass "$name: $why"
  else
    fail "$name: $why (marker WSM-POWER action=$action requested is missing)"
  fi
  if [[ $exited -eq 1 ]]; then
    pass "$name: machine left by itself after $action"
  else
    fail "$name: machine stayed alive after $action"
  fi
  if grep -aqF 'WSM-EXCEPTION' "$log"; then
    fail "$name: kernel reported an exception"
  else
    pass "$name: no kernel exception"
  fi
}

scenario shutdown direct ctrl-alt-shift-backspace shutdown "Ctrl+Alt+Shift+Backspace reaches the ACPI S5 path"
scenario reboot direct ctrl-alt-shift-delete reboot "Ctrl+Alt+Shift+Del reaches the reset path"
scenario menu-reboot menu "f10 down down ret shift-tab ret" reboot "File menu opens the reboot confirmation and Yes performs reset"
scenario menu-shutdown menu "f10 down down down ret shift-tab ret" shutdown "File menu opens the shutdown confirmation and Yes performs ACPI S5"

if grep -aqF 'WSM-POWER capability shutdown=yes reboot=yes' "$OUT/shutdown.serial.txt"; then
  pass "capability: kernel advertises shutdown and reboot"
else
  fail "capability: kernel does not advertise both actions"
  grep -aF 'WSM-POWER capability' "$OUT/shutdown.serial.txt" | head -1
fi

# Стіл реєструється до появи хуків живлення, тому можливість треба застосувати
# окремо. Маркер доводить, що вона дійшла саме до стола, а не лише до ядра.
if grep -aqF 'WSM-POWER desk shutdown=yes reboot=yes' "$OUT/shutdown.serial.txt"; then
  pass "desk: power actions received the live capability"
else
  fail "desk: power actions did not receive the live capability"
  grep -aF 'WSM-POWER desk' "$OUT/shutdown.serial.txt" | head -1
fi

echo "POWER_QEMU_FAILURES=$failures"
if [[ $failures -gt 0 ]]; then
  echo "POWER_QEMU=FAIL"
  exit 1
fi
echo "POWER_QEMU=PASS"
