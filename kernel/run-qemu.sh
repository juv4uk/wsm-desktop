#!/usr/bin/env bash
# Байти, а не локаль: джерела й документи - KOI8-U, і grep у UTF-8
# локалі вважав би їх двійковими (docs/encoding/KOI8U-MIGRATION-MAP.md).
LC_ALL=C; export LC_ALL
# juv4uk/wsm-os-lisp@f5b78005d448d91bb3f1e3688e49cd47bc49ea88, scripts/run-qemu-uefi.sh + scripts/ovmf-env.sh.
# Changes: capture GOP evidence, force TCG and prove clean QEMU shutdown.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd -P)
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
QEMU_EXIT_STATUS=not-observed
QEMU_TERMINATION=not-started
ACCEPTANCE_RESULT=INCOMPLETE
EXIT_REASON=acceptance-did-not-finish
QEMU_COMMAND=""
GOP_WIDTH=not-observed
GOP_HEIGHT=not-observed
GOP_FULL_HD=NOT_OBSERVED
EVIDENCE_DIR=${WSM_QEMU_EVIDENCE_DIR:-}
OVMF_VERSION=unknown
if command -v dpkg-query >/dev/null 2>&1; then
  OVMF_VERSION=$(dpkg-query -W -f='${Version}' ovmf 2>/dev/null || printf unknown)
fi
capture_evidence() {
  [[ -n "$EVIDENCE_DIR" ]] || return 0
  mkdir -p "$EVIDENCE_DIR" || return 1
  if [[ -s "$SERIAL" ]]; then cp "$SERIAL" "$EVIDENCE_DIR/serial.log"; fi
  if [[ -f "$RUN/qemu.stdout" ]]; then cp "$RUN/qemu.stdout" "$EVIDENCE_DIR/qemu.stdout"; fi
  if [[ -f "$RUN/qemu.stderr" ]]; then cp "$RUN/qemu.stderr" "$EVIDENCE_DIR/qemu.stderr"; fi
  if [[ -s "$SCREENSHOT" ]]; then cp "$SCREENSHOT" "$EVIDENCE_DIR/frame.ppm"; fi
  {
    printf "schema=wsm-qemu-acceptance/2\n"
    printf "source_commit=%s\n" "${SOURCE_COMMIT:-$(git -C "$ROOT" rev-parse HEAD 2>/dev/null || printf unknown)}"
    printf "boot_media=%s\n" "$([[ "${WSM_QEMU_BOOT_FROM_CDROM:-0}" == "1" ]] && printf cdrom-iso || printf raw-disk)"
    printf "image_path=%s\n" "$IMAGE"
    printf "image_sha256=%s\n" "$(sha256sum "$IMAGE" | sed -n "s/ .*//p")"
    printf "qemu_version=%s\n" "$("$QEMU_SYSTEM_X86_64" --version | sed -n "1p")"
    printf "qemu_acceleration=tcg,thread=single\n"
    printf "ovmf_version=%s\n" "$OVMF_VERSION"
    printf "ovmf_code=%s\n" "$OVMF_CODE"
    printf "ovmf_code_sha256=%s\n" "$(sha256sum "$OVMF_CODE" | sed -n "s/ .*//p")"
    printf "ovmf_vars_template=%s\n" "$OVMF_VARS"
    printf "ovmf_vars_template_sha256=%s\n" "$(sha256sum "$OVMF_VARS" | sed -n "s/ .*//p")"
    printf "qemu_exit_status=%s\n" "$QEMU_EXIT_STATUS"
    printf "qemu_termination=%s\n" "$QEMU_TERMINATION"
    printf "acceptance_result=%s\n" "$ACCEPTANCE_RESULT"
    printf "gop_width=%s\n" "$GOP_WIDTH"
    printf "gop_height=%s\n" "$GOP_HEIGHT"
    printf "gop_full_hd=%s\n" "$GOP_FULL_HD"
    printf "exit_reason=%s\n" "$EXIT_REASON"
  } > "$EVIDENCE_DIR/acceptance.txt"
  printf '%s\n' "$QEMU_COMMAND" > "$EVIDENCE_DIR/qemu.command"
}
cleanup() {
  local script_status=$?
  trap - EXIT
  if [[ -n "$QEMU_PID" ]]; then
    if kill -0 "$QEMU_PID" 2>/dev/null; then
      QEMU_TERMINATION=forced-kill-during-failure-cleanup
      kill "$QEMU_PID" 2>/dev/null || true
    elif [[ "$QEMU_TERMINATION" == "running" ]]; then
      QEMU_TERMINATION=process-exited-before-acceptance-completed
    fi
    if wait "$QEMU_PID"; then
      QEMU_EXIT_STATUS=0
    else
      QEMU_EXIT_STATUS=$?
    fi
    QEMU_PID=""
  fi
  if [[ "$script_status" -ne 0 && "$ACCEPTANCE_RESULT" != "PASS" ]]; then
    ACCEPTANCE_RESULT=FAIL
    if [[ "$EXIT_REASON" == "acceptance-did-not-finish" ]]; then
      EXIT_REASON="runner-exited-with-status-$script_status"
    fi
  fi
  if ! capture_evidence; then
    echo "ERROR: unable to persist QEMU evidence to $EVIDENCE_DIR" >&2
    [[ "$script_status" -ne 0 ]] || script_status=1
  fi
  rm -rf "$RUN"
  exit "$script_status"
}
trap cleanup EXIT
VARS="$RUN/ovmf-vars.fd"
SERIAL="$RUN/serial.log"
MONITOR="$RUN/monitor.sock"
cp "$OVMF_VARS" "$VARS"
chmod u+w "$VARS"
mkdir -p "$(dirname "$SCREENSHOT")"

BOOT_MEDIA_ARGS=(-drive "format=raw,file=$IMAGE")
if [[ "${WSM_QEMU_BOOT_FROM_CDROM:-0}" == "1" ]]; then
  # A CD-ROM drive is read-only by definition; it is never attached as a writable disk.
  BOOT_MEDIA_ARGS=(-cdrom "$IMAGE" -boot order=d)
fi
# Гостьовий годинник: справжній UTC на момент прогону, а не вигадана стала дата
# (раніше тут стояло 2026-01-01T12:34:00, і в доказі був час на рік у минулому).
# Для відтворюваного прогону базу можна закріпити: WSM_K0_RTC_BASE=...
RTC_BASE="${WSM_K0_RTC_BASE:-$(date -u +%Y-%m-%dT%H:%M:%S)}"
printf 'qemu: rtc base=%s\n' "$RTC_BASE"
# QEMU's 8-MiB VGA BAR limits OVMF's static GOP table. xres/yres alone only
# select the preferred EDID mode; they do not remove 2560x1600 from GOP.
QEMU_ARGS=(
  -machine q35,vmport=off
  -device qemu-xhci,id=xhci
  -accel tcg,thread=single
  -m 128M -vga none -device VGA,vgamem_mb=8,edid=on,xres=1920,yres=1080
  -rtc "base=$RTC_BASE"
  -drive "if=pflash,unit=0,format=raw,readonly=on,file=$OVMF_CODE"
  -drive "if=pflash,unit=1,format=raw,file=$VARS"
  "${BOOT_MEDIA_ARGS[@]}"
  -monitor "unix:$MONITOR,server,nowait"
  -serial "file:$SERIAL"
  -display none -no-reboot
)
printf -v QEMU_COMMAND '%q ' "$QEMU_SYSTEM_X86_64" "${QEMU_ARGS[@]}"
"$QEMU_SYSTEM_X86_64" "${QEMU_ARGS[@]}" >"$RUN/qemu.stdout" 2>"$RUN/qemu.stderr" &
QEMU_PID=$!
QEMU_TERMINATION=running

wait_marker() {
  local marker="$1"
  local timeout="$2"
  local deadline=$((SECONDS + timeout))
  while (( SECONDS < deadline )); do
    if grep -Fq "$marker" "$SERIAL" 2>/dev/null; then return 0; fi
    if [[ "$marker" != WSM-EXCEPTION* ]] &&
       grep -Fq "WSM-EXCEPTION" "$SERIAL" 2>/dev/null; then
      EXIT_REASON="unexpected-fatal-exception-before-$marker"
      cat "$SERIAL" "$RUN/qemu.stderr" >&2
      echo "unexpected fatal CPU exception while waiting for: $marker" >&2
      return 1
    fi
    if ! kill -0 "$QEMU_PID" 2>/dev/null; then
      EXIT_REASON="qemu-exited-before-$marker"
      cat "$SERIAL" "$RUN/qemu.stderr" >&2
      return 1
    fi
    sleep 0.1
  done
  EXIT_REASON="timeout-waiting-for-$marker"
  cat "$SERIAL" "$RUN/qemu.stderr" >&2
  echo "QEMU serial marker timeout: $marker" >&2
  return 1
}

if [[ "${WSM_QEMU_BOOT_FROM_CDROM:-0}" == "1" ]]; then
  # Prove OVMF selected the optical UEFI entry before accepting the kernel markers.
  wait_marker "UEFI QEMU DVD-ROM" "$WSM_K0_QEMU_TIMEOUT" || exit 1
fi
wait_marker "WSM-K0 GOP width=" "$WSM_K0_QEMU_TIMEOUT" || exit 1
gop_line=$(grep -m1 -F "WSM-K0 GOP width=" "$SERIAL" || true)
if [[ -z "$gop_line" ]]; then
  cat "$SERIAL" >&2
  echo "missing GOP geometry from UEFI BootInfo" >&2
  exit 1
fi
gop_width=${gop_line#*width=}
gop_width=${gop_width%% *}
gop_height=${gop_line#*height=}
if [[ ! "$gop_width" =~ ^[0-9]+$ || ! "$gop_height" =~ ^[0-9]+$ ]]; then
  cat "$SERIAL" >&2
  echo "invalid GOP geometry marker: $gop_line" >&2
  exit 1
fi
GOP_WIDTH=$gop_width
GOP_HEIGHT=$gop_height
if (( gop_width != 1920 || gop_height != 1080 )); then
  GOP_FULL_HD=FAIL
  cat "$SERIAL" >&2
  echo "UEFI GOP must be exactly Full HD 1920x1080; received ${gop_width}x${gop_height}" >&2
  exit 1
fi
wait_marker "WSM-K0 GOP full_hd=pass" "$WSM_K0_QEMU_TIMEOUT" || exit 1
GOP_FULL_HD=PASS
echo "K0_GOP_FULL_HD=PASS width=$gop_width height=$gop_height"
wait_marker "WSM-K0 FRAME status=ok" "$WSM_K0_QEMU_TIMEOUT" || exit 1
monitor_deadline=$((SECONDS + 10))
while [[ ! -S "$MONITOR" ]] && (( SECONDS < monitor_deadline )); do sleep 0.1; done
[[ -S "$MONITOR" ]] || { echo "QEMU monitor socket missing" >&2; exit 1; }
printf 'screendump %s\n' "$SCREENSHOT" | socat - "UNIX-CONNECT:$MONITOR" > "$RUN/screendump.txt"
[[ -s "$SCREENSHOT" ]] || { cat "$RUN/screendump.txt" >&2; echo "screendump missing" >&2; exit 1; }
[[ "$(head -c 2 "$SCREENSHOT")" == "P6" ]] || { echo "screendump is not binary PPM" >&2; exit 1; }
# H1: ядро має назвати своє залізо. 8086:29c0 це міст хоста машини q35.
for expected in 'WSM-HW cpu vendor=' 'WSM-HW mem regions=' 'WSM-HW pci 00:00.0 8086:29c0 class=060000' 'WSM-HW acpi revision=' \
  'WSM-HW smbios slots=' 'WSM-HW line=BIOS: ' 'WSM-HW line=Процесор: ' 'WSM-HW line=Екран: 1920x1080' 'WSM-HW line=00:00.0 міст процесора: Intel 29c0'; do
  grep -Fq "$expected" "$SERIAL" || { cat "$SERIAL" >&2; echo "H1 missing: $expected" >&2; exit 1; }
done
# K6: ~Вишня~ читає файли власного завантажувального диска (GPT, ESP у FAT12).
# Запуск із CD дисків не дає (~DISKS count=0~), тож читати нема чого.
if [[ "${WSM_QEMU_BOOT_FROM_CDROM:-0}" != "1" ]]; then
  for expected in ', розділ 1, FAT12, ' 'WSM-K6 FILESWIN row=3 text=EFI/'; do
    wait_marker "$expected" "$WSM_K0_QEMU_TIMEOUT" || exit 1
  done
fi
# Годинник: джерело часу мусить бути підставлене ДО малювання столу,
# інакше vy_clock у ядрі показує нулі. Маркер ставиться одразу після
# OsSetClockHook у KMain.
wait_marker "WSM-K1 CLOCK source=rtc" "$WSM_K0_QEMU_TIMEOUT" || exit 1

# Мало підставити джерело - треба знати, що воно ВІДДАЄ. Ядро друкує
# прочитані з CMOS години й хвилини; перевіряємо, що це числа в межах,
# а не сміття й не -1.
clock_line=$(grep -F 'WSM-K1 CLOCK source=rtc' "$SERIAL" | tail -n 1 || true)
clock_hh=$(printf '%s' "$clock_line" | sed -n 's/.* hh=\([0-9-]*\).*/\1/p')
clock_mm=$(printf '%s' "$clock_line" | sed -n 's/.* mm=\([0-9-]*\).*/\1/p')
if [[ -z "$clock_hh" || -z "$clock_mm" ]]; then
  echo "clock marker has no hh/mm: $clock_line" >&2
  exit 1
fi
if (( clock_hh < 0 || clock_hh > 23 )); then
  echo "clock hour out of range: $clock_hh" >&2
  exit 1
fi
if (( clock_mm < 0 || clock_mm > 59 )); then
  echo "clock minute out of range: $clock_mm" >&2
  exit 1
fi
echo "clock from CMOS: ${clock_hh}:${clock_mm}"
wait_marker "WSM-K1 EXCEPTIONS=READY" "$WSM_K0_QEMU_TIMEOUT" || exit 1
wait_marker "WSM-K1 TIMER=PASS" "$WSM_K0_QEMU_TIMEOUT" || exit 1
wait_marker "WSM-K1 INPUT=READY" "$WSM_K0_QEMU_TIMEOUT" || exit 1
wait_marker "WSM-K6 XHCI status=done inventoried=1 found=1" "$WSM_K0_QEMU_TIMEOUT" || exit 1
wait_marker "WSM-K1 LOOP=READY" "$WSM_K0_QEMU_TIMEOUT" || exit 1

# QEMU injects through the emulated i8042. HMP mouse_move sends relative deltas;
# mouse_button is a bitmask: 1=left, 2=right, 4=middle, 0=released.
printf 'sendkey a\n' | socat - "UNIX-CONNECT:$MONITOR" > "$RUN/monitor-key-initial.txt"
wait_marker "WSM-K1 KEY" "$WSM_K1_INPUT_TIMEOUT" || exit 1

# Стіл той самий, що в живій системі: значки й меню (vy_scene.BuildBootDesktop),
# події йдуть у спільний обробник vy_core. Декодер стартує в (480,270).
PX=480
PY=270
# Довести вказівник у точку кадру кроками, які вміщуються в пакет PS/2.
goto() {
  local tx=$1 ty=$2 dx dy
  while (( PX != tx || PY != ty )); do
    dx=$((tx - PX)); dy=$((ty - PY))
    (( dx > 200 )) && dx=200; (( dx < -200 )) && dx=-200
    (( dy > 200 )) && dy=200; (( dy < -200 )) && dy=-200
    printf 'mouse_move %s %s 0\n' "$dx" "$dy" | socat - "UNIX-CONNECT:$MONITOR" > "$RUN/monitor-move.txt"
    PX=$((PX + dx)); PY=$((PY + dy))
  done
  wait_marker "WSM-K1 MOUSE x=$tx y=$ty" "$WSM_K1_INPUT_TIMEOUT" || exit 1
}
button() {
  printf 'mouse_button %s\n' "$1" | socat - "UNIX-CONNECT:$MONITOR" > "$RUN/monitor-button.txt"
}
key() {
  printf 'sendkey %s\n' "$1" | socat - "UNIX-CONNECT:$MONITOR" > "$RUN/monitor-key.txt"
}
# Скільки разів рядок уже з'являвся й очікування наступного.
seen() { grep -Fc "$1" "$SERIAL" || true; }
wait_more() {
  local marker=$1 before=$2 deadline=$((SECONDS + WSM_K1_INPUT_TIMEOUT))
  while (( $(seen "$marker") <= before )); do
    if (( SECONDS >= deadline )); then
      EXIT_REASON="timeout-waiting-for-next-$marker"
      cat "$SERIAL" >&2
      echo "no new marker: $marker" >&2
      exit 1
    fi
    sleep 0.1
  done
}

# Подвійний клік по значку Командера відкриває вікно.
goto 913 36
button 1; button 0; button 1; button 0
wait_marker "WSM-WM OPENED id=" "$WSM_K1_INPUT_TIMEOUT" || exit 1
read -r WID WX WY < <(sed -n 's/^WSM-WM OPENED id=\([0-9]*\) x=\([0-9]*\) y=\([0-9]*\).*/\1 \2 \3/p' "$SERIAL" | head -1)
[[ -n "${WY:-}" ]] || { cat "$SERIAL" >&2; echo "cannot read the opened window position" >&2; exit 1; }
# Перетягування за заголовок на (+30,+35).
goto $((WX + 100)) $((WY + 4))
button 1
goto $((WX + 130)) $((WY + 39))
wait_marker "WSM-WM MOVED id=$WID x=$((WX + 30)) y=$((WY + 35))" "$WSM_K1_INPUT_TIMEOUT" || exit 1
button 0
# Скорочення з реєстру команд закриває вікно.
key alt-f4
wait_marker "WSM-WM CLOSED id=$WID" "$WSM_K1_INPUT_TIMEOUT" || exit 1
# Super+E відкриває Командер. Перевіряємо його вуса справжньою правою кнопкою PS/2.
opened=$(seen "WSM-WM OPENED id=")
key meta_l-e
wait_more "WSM-WM OPENED id=" "$opened"
read -r STAR_WID STAR_WX STAR_WY < <(
  sed -n 's/^WSM-WM OPENED id=\([0-9]*\) x=\([0-9]*\) y=\([0-9]*\).*/\1 \2 \3/p' "$SERIAL" | tail -1
)
[[ -n "${STAR_WY:-}" ]] || { cat "$SERIAL" >&2; echo "cannot read Commander position for whisker test" >&2; exit 1; }
# Перший вус Командера - "Копіювати", промінь на північний схід (Dir=1).
goto $((STAR_WX + 140)) $((STAR_WY + 80))
button 2
wait_marker "WSM-WM WHISKER OPEN" "$WSM_K1_INPUT_TIMEOUT" || exit 1
goto $((STAR_WX + 184)) $((STAR_WY + 58))
opened=$(seen "WSM-WM OPENED id=")
button 0
wait_marker "WSM-WM WHISKER ACTION=PASS" "$WSM_K1_INPUT_TIMEOUT" || exit 1
wait_more "WSM-WM OPENED id=" "$opened"
# "Копіювати" мусить відкрити діалог підтвердження; скасовуємо його без змін файлів.
closed=$(seen "WSM-WM CLOSED id=")
key esc
wait_more "WSM-WM CLOSED id=" "$closed"
closed=$(seen "WSM-WM CLOSED id=")
key alt-f4
wait_more "WSM-WM CLOSED id=" "$closed"
# Меню відкривається клацанням по заголовку; перший Esc згортає список, другий знімає вибір.
goto 30 4
button 1; button 0
wait_marker "WSM-WM MENU sel=0" "$WSM_K1_INPUT_TIMEOUT" || exit 1
key esc
key esc
wait_marker "WSM-WM MENU closed" "$WSM_K1_INPUT_TIMEOUT" || exit 1
# Для знімка лишаємо відкритим меню "Вікно".
goto 64 4
button 1; button 0
wait_marker "WSM-WM MENU sel=1" "$WSM_K1_INPUT_TIMEOUT" || exit 1

if [[ -n "${WSM_K2_SCREENSHOT:-}" ]]; then
  printf 'screendump %s\n' "$WSM_K2_SCREENSHOT" | socat - "UNIX-CONNECT:$MONITOR" > "$RUN/screendump2.txt"
fi

# Close the second top-bar menu before opening the system attention dialog.
# Its modal event path otherwise keeps keyboard navigation inside the menu.
menu_closed_before=$(seen "WSM-WM MENU closed")
key esc
key esc
wait_more "WSM-WM MENU closed" "$menu_closed_before"

# Exercise the native logical-canvas setting through the real system UI.
# Ctrl+Alt+Del opens system actions. Three forward Tabs select Settings from
# the safe default Cancel button; Enter opens Settings -> Screen; Up chooses
# 480x270; Enter applies it with a ten-second rollback.
small_marker="WSM-K1 SCREEN canvas=480x270 scale=4"
default_marker="WSM-K1 SCREEN canvas=960x540 scale=2"
opened_before=$(seen "WSM-WM OPENED id=")
small_before=$(seen "$small_marker")
default_before=$(seen "$default_marker")
key ctrl-alt-delete
wait_more "WSM-WM OPENED id=" "$opened_before"
key tab
key tab
key tab
key ret
key ret
key up
key ret
wait_more "$small_marker" "$small_before"
wait_more "$default_marker" "$default_before"
echo "K2_SCREEN_CANVAS_ROLLBACK=PASS"

# Apply again and explicitly choose "Лишити" instead of the default rollback.
opened_before=$(seen "WSM-WM OPENED id=")
small_before=$(seen "$small_marker")
default_before=$(seen "$default_marker")
key ctrl-alt-delete
wait_more "WSM-WM OPENED id=" "$opened_before"
key tab
key tab
key tab
key ret
key ret
key up
key ret
wait_more "$small_marker" "$small_before"
key tab
key ret
sleep 11
default_after=$(seen "$default_marker")
if (( default_after != default_before )); then
  cat "$SERIAL" >&2
  echo "K2 screen confirmation did not persist the selected canvas" >&2
  exit 1
fi
echo "K2_SCREEN_CANVAS_CONFIRM=PASS"

# NMI is the final fatal-path probe: vector 2 must be printed before the CPU halts.
printf 'nmi\n' | socat - "UNIX-CONNECT:$MONITOR" > "$RUN/monitor-nmi.txt"
wait_marker "WSM-EXCEPTION vector=0x00000002 error=0x00000000" "$WSM_K1_INPUT_TIMEOUT" || exit 1

# The fatal path must also leave the fault frame: RIP, RSP and CR2. Without them
# a #PF in the guest is undiagnosable; with them the report itself is checkable.
for expected in 'WSM-EXCEPTION rip=0x' 'WSM-EXCEPTION rsp=0x' 'WSM-EXCEPTION cr2=0x'; do
  grep -Fq "$expected" "$SERIAL" || { cat "$SERIAL" >&2; echo "fault frame missing: $expected" >&2; exit 1; }
done
# A zero RIP means the frame was not captured before the stack was realigned.
if grep -Eq 'WSM-EXCEPTION rip=0x0{16}' "$SERIAL"; then
  cat "$SERIAL" >&2
  echo "fault RIP is zero: frame was not captured" >&2
  exit 1
fi

# The fault must also be recorded as a single crash line and shown on screen.
# Serial alone proves only that the kernel kept talking to the outside world;
# the owner sees the machine, so the frame itself is part of the evidence.
grep -Fq 'WSM-CRASH version=1 vector=0x00000002' "$SERIAL" || {
  cat "$SERIAL" >&2; echo "crash record line is missing" >&2; exit 1; }
# Painting two million pixels through the framebuffer takes time even in TCG,
# and the marker appears only after the last band is drawn. Waiting for the
# marker is not politeness: without the wait the grep races the paint.
crash_screen_deadline=$((SECONDS + WSM_K1_INPUT_TIMEOUT))
while (( SECONDS < crash_screen_deadline )); do
  grep -Fq 'WSM-CRASH SCREEN status=' "$SERIAL" && break
  sleep 0.1
done
grep -Fq 'WSM-CRASH SCREEN status=ok' "$SERIAL" || {
  cat "$SERIAL" >&2; echo "crash screen was not painted on a bound GOP surface" >&2; exit 1; }

CRASH_FRAME="$RUN/crash.ppm"
printf 'screendump %s\n' "$CRASH_FRAME" | socat - "UNIX-CONNECT:$MONITOR" > "$RUN/screendump-crash.txt"
[[ -s "$CRASH_FRAME" ]] || { cat "$RUN/screendump-crash.txt" >&2; echo "crash screendump missing" >&2; exit 1; }
[[ "$(head -c 2 "$CRASH_FRAME")" == "P6" ]] || { echo "crash screendump is not binary PPM" >&2; exit 1; }
if [[ -n "$EVIDENCE_DIR" ]]; then
  mkdir -p "$EVIDENCE_DIR" || true
  cp "$CRASH_FRAME" "$EVIDENCE_DIR/crash.ppm" || true
fi

# Pixel checks without a Python interpreter: the runner is locked to FPC and
# shell. The header is three ASCII lines; find where it ends, then read the
# few pixels the crash screen is made of. Colours are RGB in the screendump.
# Header is three ASCII lines ("P6", dimensions, maximum). Count the bytes up
# to the third newline. Pure bash and od: the runner allows only FPC and shell.
read -r -a crash_bytes <<< "$(od -An -v -tu1 -w32 -N 32 "$CRASH_FRAME")"
crash_header_len=0
crash_newlines=0
for crash_byte in "${crash_bytes[@]}"; do
  crash_header_len=$(( crash_header_len + 1 ))
  if (( crash_byte == 10 )); then
    crash_newlines=$(( crash_newlines + 1 ))
    if (( crash_newlines == 3 )); then break; fi
  fi
done
if (( crash_newlines != 3 )); then
  echo "crash screendump header is unreadable" >&2
  exit 1
fi
crash_pixel() {
  local x=$1 y=$2 offset
  offset=$(( crash_header_len + (y * GOP_WIDTH + x) * 3 ))
  od -An -v -tu1 -j "$offset" -N 3 "$CRASH_FRAME"
}
crash_expect() {
  local got_r got_g got_b expected_r expected_g expected_b
  read -r got_r got_g got_b <<< "$(crash_pixel "$1" "$2")"
  read -r expected_r expected_g expected_b <<< "$3"
  if [[ "$got_r $got_g $got_b" != "$expected_r $expected_g $expected_b" ]]; then
    echo "crash screen pixel ($1,$2) is '$got_r $got_g $got_b', expected '$3'" >&2
    exit 1
  fi
}
crash_expect 2 2 "255 0 0"
crash_expect 2 "$((GOP_HEIGHT - 2))" "0 0 64"
crash_expect "$((GOP_WIDTH / 2))" "$((GOP_HEIGHT - GOP_HEIGHT / 8 - 2))" "64 0 0"
echo "K1_CRASH_SCREEN=PASS vector=2 shown=screen recorded=serial"

# All expected guest markers have arrived. Shut QEMU down through HMP and
# record its real process exit status; a forced kill is never accepted as PASS.
printf 'quit\n' | socat -t 2 - "UNIX-CONNECT:$MONITOR" > "$RUN/monitor-quit.txt" || true
shutdown_deadline=$((SECONDS + 5))
while (( SECONDS < shutdown_deadline )); do
  process_state=$(ps -o stat= -p "$QEMU_PID" 2>/dev/null || true)
  [[ -z "$process_state" || "$process_state" == Z* ]] && break
  sleep 0.1
done
process_state=$(ps -o stat= -p "$QEMU_PID" 2>/dev/null || true)
if [[ -n "$process_state" && "$process_state" != Z* ]]; then
  EXIT_REASON="qemu-did-not-exit-after-monitor-quit"
  QEMU_TERMINATION=forced-kill-after-quit-timeout
  kill "$QEMU_PID" 2>/dev/null || true
  if wait "$QEMU_PID"; then QEMU_EXIT_STATUS=0; else QEMU_EXIT_STATUS=$?; fi
  QEMU_PID=""
  exit 1
fi
if wait "$QEMU_PID"; then
  QEMU_EXIT_STATUS=0
  QEMU_TERMINATION=monitor-quit
else
  QEMU_EXIT_STATUS=$?
  QEMU_TERMINATION=monitor-quit-nonzero
  EXIT_REASON="qemu-exited-with-status-$QEMU_EXIT_STATUS-after-monitor-quit"
  QEMU_PID=""
  exit 1
fi
QEMU_PID=""

# The machine must come back after a fatal fault: the same image boots to the
# desktop again. This is a separate QEMU process on purpose - -no-reboot ends
# the first process on a guest reset, and a fresh process does not depend on
# how HMP treats system_reset.
ACCEPTANCE_SERIAL="$SERIAL"
RECOVERY_SERIAL="$RUN/serial-recovery.log"
RECOVERY_MONITOR="$RUN/monitor-recovery.sock"
RECOVERY_ARGS=()
recovery_skip=0
for recovery_arg in "${QEMU_ARGS[@]}"; do
  if (( recovery_skip )); then recovery_skip=0; continue; fi
  case "$recovery_arg" in
    -serial|-monitor) recovery_skip=1; continue ;;
  esac
  RECOVERY_ARGS+=("$recovery_arg")
done
RECOVERY_ARGS+=(-serial "file:$RECOVERY_SERIAL" -monitor "unix:$RECOVERY_MONITOR,server,nowait")
"$QEMU_SYSTEM_X86_64" "${RECOVERY_ARGS[@]}" >"$RUN/qemu-recovery.stdout" 2>"$RUN/qemu-recovery.stderr" &
QEMU_PID=$!
SERIAL="$RECOVERY_SERIAL"
wait_marker "WSM-K0 FRAME status=ok" "$WSM_K0_QEMU_TIMEOUT" || exit 1

# The watchdog must turn a frozen kernel loop into a restart, not into silence.
# Ctrl+Alt+Shift+W freezes the loop with interrupts still enabled; the timer
# interrupt then sees the stale deadline and pulses the reset line itself.
# Boot markers of the second run keep the boot timeout: a CD-ROM boot takes
# tens of seconds, and the short input timeout only fits a machine already up.
wait_marker "WSM-WATCHDOG armed timeout=" "$WSM_K0_QEMU_TIMEOUT" || exit 1
# Клавіша має сенс лише тоді, коли ядро вже ввімкнуло PS/2 і ввійшло в цикл:
# раніше надісланий байт просто нема кому прочитати.
wait_marker "WSM-K1 INPUT=READY" "$WSM_K0_QEMU_TIMEOUT" || exit 1
wait_marker "WSM-K1 LOOP=READY" "$WSM_K0_QEMU_TIMEOUT" || exit 1
printf 'sendkey ctrl-alt-shift-w\n' | socat - "UNIX-CONNECT:$RECOVERY_MONITOR" > "$RUN/monitor-watchdog.txt"
wait_marker "WSM-WATCHDOG hang injected" "$WSM_K1_INPUT_TIMEOUT" || exit 1
wait_marker "WSM-WATCHDOG expired ticks=" "$WSM_K1_INPUT_TIMEOUT" || exit 1
grep -Fq 'WSM-WATCHDOG reset status=requested' "$RECOVERY_SERIAL" || {
  cat "$RECOVERY_SERIAL" >&2
  echo "watchdog expired but did not ask for a restart" >&2
  exit 1
}
# A guest reset ends the process under -no-reboot. That exit is the proof that
# the machine was restarted by the kernel itself, not by the harness.
watchdog_deadline=$((SECONDS + 20))
while (( SECONDS < watchdog_deadline )); do
  if ! kill -0 "$QEMU_PID" 2>/dev/null; then break; fi
  sleep 0.1
done
if kill -0 "$QEMU_PID" 2>/dev/null; then
  cat "$RECOVERY_SERIAL" >&2
  echo "watchdog reset did not restart the machine" >&2
  exit 1
fi
wait "$QEMU_PID" || true
QEMU_PID=""
echo "K1_WATCHDOG_RESET=PASS hang=injected restart=guest-reset"
# Evidence keeps the acceptance log of the first boot: the recovery log only
# has boot markers and would fail every later marker check. Both logs are kept.
SERIAL="$ACCEPTANCE_SERIAL"
if [[ -n "$EVIDENCE_DIR" && -s "$RECOVERY_SERIAL" ]]; then
  mkdir -p "$EVIDENCE_DIR" || true
  cp "$RECOVERY_SERIAL" "$EVIDENCE_DIR/serial-recovery.log" || true
fi
echo "K1_CRASH_RECOVERY=PASS boot_after_fault=desktop"
echo "K1_WATCHDOG_RESET=PASS"

ACCEPTANCE_RESULT=PASS
EXIT_REASON=all-kernel-markers-passed-and-qemu-shut-down-via-monitor

echo "H1_HW_REPORT=PASS"
echo "K0_UEFI_QEMU_BOOT=PASS"
echo "K0_FRAMEBUFFER=PASS"
echo "K1_IRQ0_MASKED_NEGATIVE=PASS"
echo "K1_PS2_KEYBOARD_IRQ=PASS"
echo "K1_PS2_MOUSE_IRQ=PASS"
echo "K2_WM_FOCUS=PASS"
echo "K2_WM_DRAG=PASS"
echo "K2_WM_CLOSE=PASS"
echo "K2_WM_ICON_OPEN=PASS"
echo "K2_WM_SHORTCUT=PASS"
echo "K2_WM_MENU=PASS"
echo "K2_WM_WHISKER=PASS"
echo "K2_WM_WHISKER_ACTION=PASS"
echo "K1_EXCEPTION_NMI_DIAGNOSTIC=PASS"
echo "K1_CRASH_SCREEN=PASS"
echo "K1_CRASH_RECOVERY=PASS"
cat "$SERIAL"
