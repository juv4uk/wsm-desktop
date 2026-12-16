# SPDX-License-Identifier: LicenseRef-VOLNOSTI
#
# Запуск «Вишні» в QEMU на Windows.
#
#   powershell -File ui\run-qemu.ps1                  # власне ядро (kernel\run-qemu.ps1)
#   powershell -File ui\run-qemu.ps1 -FullScreen      # те саме на весь екран
#   powershell -File ui\run-qemu.ps1 -Update          # свіжий образ ядра з CI
#
# З -Image запускається старий образ на Guix (спадок, ui/README.md):
#
#   powershell -File ui\run-qemu.ps1 -Image D:\vm\vyshnia.qcow2
#   powershell -File ui\run-qemu.ps1 -Software        # без whpx (програмна емуляція)
#   powershell -File ui\run-qemu.ps1 -Persist         # зберігати зміни в самому образі
#   powershell -File ui\run-qemu.ps1 -Size 1280x800  # інший розмір екрана гостя (за замовчуванням 960x540)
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
    [switch]$Persist,
    [switch]$FullScreen,
    [switch]$Update,
    [string]$Size = '960x540'
)

$ErrorActionPreference = 'Stop'

if (-not $Image) {
    # Система тепер це власне ядро; звичний шлях веде до нього.
    $kernelArgs = @{ Resolution = $Size; FullScreen = $FullScreen; Update = $Update }
    if ($Qemu) { $kernelArgs.Qemu = $Qemu }
    & (Join-Path $PSScriptRoot '..\kernel\run-qemu.ps1') @kernelArgs
    return
}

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
$mode = if ($Persist) { 'зміни зберігаються в образі' } else { 'зміни зникнуть при закритті (-snapshot)' }
Write-Host "Режим: $mode"
$extra = @()
if ($Size -notmatch '^(\d{3,4})x(\d{3,4})$') {
    Write-Error "Розмір екрана задають як ШИРИНАxВИСОТА, наприклад 960x540: $Size"
}
$xres = $Matches[1]
$yres = $Matches[2]
Write-Host "Екран гостя: ${xres}x${yres} (без масштабування вікна)"
if (-not $Persist) { $extra += '-snapshot' }

# usb-tablet дає абсолютні координати: мишу захоплювати не потрібно.
# Екран гостя задано прямо (EDID відеокарти), а вікно не розтягується: інакше QEMU масштабує
# картинку не в ціле число разів і вона спотворюється.
& $Qemu -accel $accel -machine q35 -m 1024 -smp 2 -vga none `
    -device "VGA,xres=$xres,yres=$yres" `
    -device qemu-xhci -device usb-tablet `
    -drive "file=$Image,if=virtio,format=qcow2" `
    -display "gtk,zoom-to-fit=off" -name 'Vyshnia' @extra
