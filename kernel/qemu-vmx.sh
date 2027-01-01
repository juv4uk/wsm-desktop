#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
#
# Гіпервізор «Вишні», етап 1: ядро входить у VMX і запускає порожнього гостя.
#
#   WSM_HYPERVISOR=1 bash kernel/build-uefi-image.sh <тека>
#   bash kernel/qemu-vmx.sh <тека>/wsm-k0-uefi.img <каталог-артефактів>
#
# Образ мусить бути з гіпервізором: у типовій збірці модуля VMX нема.
#
# Сценарії:
#   none   TCG без VT-x: ядро каже support=none й завантажується далі.
#   vmx    KVM із вкладеною віртуалізацією (-cpu host, процесор Intel): VMXON,
#          десять виходів у журналі, регістри й сторожова сторінка, і ядро працює далі. Без /dev/kvm чи VT-x
#          сценарій чесно пропускається (SKIP), а не вважається пройденим.
#
# Що це доводить: вхід у VMX root, запуск і відновлення гостя під QEMU/KVM.
# Чого не доводить: роботу на фізичній машині (там ядро у VMX не входить).
#
# Змінні: OVMF_CODE, OVMF_VARS, QEMU, VMX_BOOT_TIMEOUT (типово 180 с).
set -euo pipefail
LC_ALL=C
export LC_ALL

IMAGE="${1:?usage: qemu-vmx.sh IMAGE OUTDIR}"
OUT="${2:?usage: qemu-vmx.sh IMAGE OUTDIR}"
QEMU="${QEMU:-qemu-system-x86_64}"
OVMF_CODE="${OVMF_CODE:-/usr/share/OVMF/OVMF_CODE_4M.fd}"
OVMF_VARS="${OVMF_VARS:-/usr/share/OVMF/OVMF_VARS_4M.fd}"
BOOT_LIMIT="${VMX_BOOT_TIMEOUT:-180}"

[[ -s "$IMAGE" ]] || { echo "VMX-QEMU-FAIL: no kernel image: $IMAGE" >&2; exit 1; }
[[ -r "$OVMF_CODE" && -r "$OVMF_VARS" ]] || { echo "VMX-QEMU-FAIL: OVMF not found" >&2; exit 1; }
mkdir -p "$OUT"
failures=0

# scenario <назва> <accel> <cpu> <очікувані рядки...>
scenario() {
  local name="$1" accel="$2" cpu="$3"
  shift 3
  local log="$OUT/$name.serial.txt" vars="$OUT/$name.vars.fd" pid waited=0 line
  cp "$OVMF_VARS" "$vars"
  : > "$log"
  "$QEMU" -machine q35 -accel "$accel" -cpu "$cpu" -m "${QEMU_MEM:-1024}" ${QEMU_IOMMU:+-device "$QEMU_IOMMU"} ${QEMU_DEVICE:+-device "$QEMU_DEVICE"} -display none -vga none \
    -device "VGA,vgamem_mb=8,edid=on,xres=1920,yres=1080" \
    -drive "if=pflash,unit=0,format=raw,readonly=on,file=$OVMF_CODE" \
    -drive "if=pflash,unit=1,format=raw,file=$vars" \
    -drive "format=raw,file=$IMAGE,snapshot=on" \
    -serial "file:$log" -monitor none -no-reboot \
    > "$OUT/$name.qemu.stdout" 2> "$OUT/$name.qemu.stderr" &
  pid=$!
  # LOOP=READY означає, що після проби ядро дійшло до циклу подій.
  until grep -aqF 'WSM-K1 LOOP=READY' "$log" 2>/dev/null; do
    kill -0 "$pid" 2>/dev/null || break
    sleep 1
    waited=$((waited + 1))
    [[ $waited -lt $BOOT_LIMIT ]] || break
  done
  kill "$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
  for line in "$@" 'WSM-K1 LOOP=READY'; do
    if grep -aqF "$line" "$log"; then
      echo "PASS $name: $line"
    else
      echo "FAIL $name: $line"
      failures=$((failures + 1))
    fi
  done
  grep -a 'WSM-VMX\|WSM-VTD\|WSM-EXCEPTION' "$log" | tr -d '\r' | sed "s/^/  $name: /" || true
  # без цього збій завантаження в CI нічого не каже: показуємо, де ядро спинилось
  if ! grep -aqF 'WSM-K1 LOOP=READY' "$log"; then
    echo "  $name: останні рядки послідовного порту:"
    tail -n 25 "$log" | tr -d '\r' | sed "s/^/  $name| /"
  fi
}

scenario none tcg qemu64 'WSM-VMX support=none'
if [[ -r /dev/kvm && -w /dev/kvm ]] && grep -qw vmx /proc/cpuinfo; then
  scenario vmx kvm host 'WSM-VMX support=yes reason=hypervisor' 'WSM-VMX VMXON=ok' \
    'WSM-VMX LOG n=1 reason=cpuid' 'msr=0xc0000080' 'out port=0x0080 size=1' \
    'in port=0x0080 size=1' 'reason=hlt' 'reason=ept' 'WSM-VMX REGS=ok' 'WSM-VMX WATCH=ok' 'WSM-VMX GUEST=ok exits=11'
  # пам'ять понад 4 ГіБ: гість читає слово з верхньої частини
  # пробний пристрій: кожне читання й запис гостя в журналі зі значенням
  QEMU_DEVICE=edu scenario vmxdev kvm host 'gpa=0x' 'value=0x12345678' 'value=0xedcba987' 'WSM-VMX DEVICE=ok' 'WSM-VMX GUEST=ok exits=14'
  # VT-d: пробний пристрій пише в звичайну сторінку й не може в закриту
  QEMU_IOMMU=intel-iommu,intremap=off QEMU_DEVICE=edu,dma_mask=0xffffffff scenario vtd kvm host \
    'WSM-VTD ON=ok' 'WSM-VTD DMA=open' 'WSM-VTD FAULT gpa=0x' 'WSM-VTD DMA=blocked' 'WSM-VMX GUEST=ok exits=14'
  QEMU_MEM=8192 scenario vmx8g kvm host 'WSM-VMX HIGH=ok' 'WSM-VMX WATCH=ok' 'WSM-VMX GUEST=ok exits=11'
else
  echo "SKIP vmx: нема доступного /dev/kvm з VT-x"
fi

[[ $failures -eq 0 ]] || { echo "VMX_QEMU=FAIL ($failures)"; exit 1; }
echo "VMX_QEMU=PASS"
