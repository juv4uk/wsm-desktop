# SPDX-License-Identifier: LicenseRef-Volnist
#
# Запуск образа єдиної UI-системи WSM у QEMU на Windows (#948).
#
#   powershell -File ui\run-qemu.ps1                  # найновіший ui\build\vyshnia-*.qcow2
#   powershell -File ui\run-qemu.ps1 -Image D:\vm\vyshnia.qcow2
#   powershell -File ui\run-qemu.ps1 -Software        # без whpx (програмна емуляція)
#   powershell -File ui\run-qemu.ps1 -Persist         # зберігати зміни в самому образі
#
# QEMU беруть з PATH або з C:\Program Files\qemu. Образ збирається Guix
# (див. ui/README.md) або береться з чернетки релізу. Вікно закривається хрестиком.
#
# За замовчуванням запуск іде в режимі -snapshot: усе, що система запише на диск, зникає
# при закритті вікна, а файл образу (і його .sha256) лишається незмінним.

param(
    [string]$Image = '',
    [string]$Qemu = '',
    [switch]$Software,
    [switch]$Persist
)

$ErrorActionPreference = 'Stop'

if (-not $Qemu) {
    $cmd = Get-Command qemu-system-x86_64 -ErrorAction SilentlyContinue
    if ($cmd) { $Qemu = $cmd.Source } else { $Qemu = 'C:\Program Files\qemu\qemu-system-x86_64.exe' }
}
if (-not (Test-Path $Qemu)) {
    Write-Error "QEMU не знайдено: $Qemu. Встановіть: winget install SoftwareFreedomConservancy.QEMU"
}
if (-not $Image) {
    # беремо найновіший за часом запису: час у назві міг бути в UTC (збірка у WSL), тож за назвою
    # порядок не завжди правильний
    $latest = Get-ChildItem (Join-Path $PSScriptRoot 'build') -Filter 'vyshnia-*.qcow2' -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($latest) { $Image = $latest.FullName } else { $Image = Join-Path $PSScriptRoot 'build\vyshnia.qcow2' }
}
if (-not (Test-Path $Image)) {
    Write-Error "Образ не знайдено: $Image. Див. ui\README.md, як його зібрати."
}

$accel = if ($Software) { 'tcg' } else { 'whpx' }
Write-Host "QEMU: $Qemu"
Write-Host "Образ: $Image"
Write-Host "Прискорення: $accel"
$mode = if ($Persist) { 'зміни зберігаються в образі' } else { 'зміни зникнуть при закритті (-snapshot)' }
Write-Host "Режим: $mode"
$extra = @()
if (-not $Persist) { $extra += '-snapshot' }

# usb-tablet дає абсолютні координати: мишу захоплювати не потрібно.
& $Qemu -accel $accel -machine q35 -m 1024 -smp 2 -vga std `
    -device qemu-xhci -device usb-tablet `
    -drive "file=$Image,if=virtio,format=qcow2" `
    -display gtk -name 'Vyshnia' @extra
