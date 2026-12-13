# SPDX-License-Identifier: LicenseRef-Volnist
#
# Запуск образа єдиної UI-системи WSM у QEMU на Windows (#948).
#
#   powershell -File ui\run-qemu.ps1                  # образ ui\build\vyshnia.qcow2
#   powershell -File ui\run-qemu.ps1 -Image D:\vm\vyshnia.qcow2
#   powershell -File ui\run-qemu.ps1 -Software        # без whpx (програмна емуляція)
#
# QEMU беруть з PATH або з C:\Program Files\qemu. Образ збирається Guix
# (див. ui/README.md) або береться з чернетки релізу. Вікно закривається хрестиком.

param(
    [string]$Image = (Join-Path $PSScriptRoot 'build\vyshnia.qcow2'),
    [string]$Qemu = '',
    [switch]$Software
)

$ErrorActionPreference = 'Stop'

if (-not $Qemu) {
    $cmd = Get-Command qemu-system-x86_64 -ErrorAction SilentlyContinue
    if ($cmd) { $Qemu = $cmd.Source } else { $Qemu = 'C:\Program Files\qemu\qemu-system-x86_64.exe' }
}
if (-not (Test-Path $Qemu)) {
    Write-Error "QEMU не знайдено: $Qemu. Встановіть: winget install SoftwareFreedomConservancy.QEMU"
}
if (-not (Test-Path $Image)) {
    Write-Error "Образ не знайдено: $Image. Див. ui\README.md, як його зібрати."
}

$accel = if ($Software) { 'tcg' } else { 'whpx' }
Write-Host "QEMU: $Qemu"
Write-Host "Образ: $Image"
Write-Host "Прискорення: $accel"

# usb-tablet дає абсолютні координати: мишу захоплювати не потрібно.
& $Qemu -accel $accel -machine q35 -m 1024 -smp 2 -vga std `
    -device qemu-xhci -device usb-tablet `
    -drive "file=$Image,if=virtio,format=qcow2" `
    -display gtk -name 'Vyshnia'
