?# SPDX-License-Identifier: LicenseRef-VOLNOSTI
#
# Запуск "Вишн╕" в QEMU на Windows.
#
#   powershell -File ui\run-qemu.ps1                  # власне ядро (kernel\run-qemu.ps1)
#   powershell -File ui\run-qemu.ps1 -FullScreen      # те саме на весь екран
#   powershell -File ui\run-qemu.ps1 -Update          # св╕жий образ ядра з CI
#
# З -Image запуска╓ться старий образ на Guix (спадок, ui/README.md):
#
#   powershell -File ui\run-qemu.ps1 -Image D:\vm\vyshnia.qcow2
#   powershell -File ui\run-qemu.ps1 -Software        # без whpx (програмна емуляц╕я)
#   powershell -File ui\run-qemu.ps1 -Persist         # збер╕гати зм╕ни в самому образ╕
#   powershell -File ui\run-qemu.ps1 -Size 1280x800  # ╕нший розм╕р екрана гостя (за замовчуванням 960x540)
#
# QEMU беруть з PATH або з C:\Program Files\qemu. Образ збира╓ться Guix
# (див. ui/README.md) або береться з чернетки рел╕зу. В╕кно закрива╓ться хрестиком.
#
# За замовчуванням запуск ╕де в режим╕ -snapshot: усе, що система запише на диск, зника╓
# при закритт╕ в╕кна, а файл образу (╕ його .sha256) лиша╓ться незм╕нним.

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
    Write-Error "QEMU не знайдено: $Qemu. Встанов╕ть: winget install SoftwareFreedomConservancy.QEMU"
}
if (-not (Test-Path $Image)) {
    Write-Error "Образ не знайдено: $Image. Див. ui\README.md, як його з╕брати."
}

$accel = if ($Software) { 'tcg' } else { 'whpx' }
Write-Host "QEMU: $Qemu"
Write-Host "Образ: $Image"
Write-Host "Прискорення: $accel"
$mode = if ($Persist) { 'зм╕ни збер╕гаються в образ╕' } else { 'зм╕ни зникнуть при закритт╕ (-snapshot)' }
Write-Host "Режим: $mode"
$extra = @()
if ($Size -notmatch '^(\d{3,4})x(\d{3,4})$') {
    Write-Error "Розм╕р екрана задають як ШИРИНАxВИСОТА, наприклад 960x540: $Size"
}
$xres = $Matches[1]
$yres = $Matches[2]
Write-Host "Екран гостя: ${xres}x${yres} (без масштабування в╕кна)"
if (-not $Persist) { $extra += '-snapshot' }

# usb-tablet да╓ абсолютн╕ координати: мишу захоплювати не потр╕бно.
# Екран гостя задано прямо (EDID в╕деокарти), а в╕кно не розтягу╓ться: ╕накше QEMU масштабу╓
# картинку не в ц╕ле число раз╕в ╕ вона спотворю╓ться.
& $Qemu -accel $accel -machine q35 -m 1024 -smp 2 -vga none `
    -device "VGA,xres=$xres,yres=$yres" `
    -device qemu-xhci -device usb-tablet `
    -drive "file=$Image,if=virtio,format=qcow2" `
    -display "gtk,zoom-to-fit=off" -name 'Vyshnia' @extra
