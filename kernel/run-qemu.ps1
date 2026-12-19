?# SPDX-License-Identifier: LicenseRef-VOLNOSTI
#
# Запуск власного ядра WSM (kernel/) у QEMU на Windows.
#
#   powershell -File kernel\run-qemu.ps1             # машина власника, наск╕льки вм╕╓ QEMU
#   powershell -File kernel\run-qemu.ps1 -FullScreen  # те саме на весь екран
#   powershell -File kernel\run-qemu.ps1 -Usb         # USB-клав╕атура й миша, як на зал╕з╕
#   powershell -File kernel\run-qemu.ps1 -Plain       # мала проста машина (128 М╕Б)
#   powershell -File kernel\run-qemu.ps1 -Update      # св╕жий образ з останньо╖ зелено╖ зб╕рки main
#   powershell -File kernel\run-qemu.ps1 -Image D:\vm\wsm.img
#
# Образ збира╓ CI (kernel/build-uefi-image.sh); для завантаження з CI потр╕бен gh з входом.
# Миша не захоплю╓ться: ядро бере ╖╖ абсолютн╕ координати (vmmouse).
# QEMU беруть з PATH або з C:\Program Files\qemu. Зв╕т ядра про зал╕зо друку╓ться тут же,
# в консол╕. В╕кно закрива╓ться хрестиком. Образ не зм╕ню╓ться (-snapshot), ф╕зичн╕ диски
# не використовуються.
#
# Типова машина повторю╓: i5-6400 (Skylake, 4 ядра) з прискоренням WHPX, 16 Г╕Б (-Memory),
# 960x540 (-Resolution 1920x1080, як мон╕тор), назву плати, SATA AHCI з двома дисками й NVMe
# (порожн╕, у kernel\out\h170), завантаження з USB-флешки, xHCI, звук Intel HDA.
# QEMU не вм╕╓: чипсет H170 (тут q35), GTX 1050 Ti (тут проста VGA), мережеву Killer E2200
# (тут e1000e). Вв╕д типово йде через PS/2, бо драйвера USB в ядр╕ ще нема. З -Usb
# клав╕атура мовчить; мишу QEMU все одно пода╓ через PS/2. Чи емулю╓ PS/2 ваш BIOS,
# покаже лише справжн╕й запуск.

param(
    [string]$Image = '',
    [string]$Qemu = '',
    [switch]$Update,
    [switch]$Plain,
    [switch]$Usb,
    # Колишн╕ перемикач╕: тепер це типова повед╕нка, приймаються мовчки.
    [switch]$H170,
    [switch]$Ps2,
    [switch]$FullScreen,
    [ValidatePattern('^\d+x\d+$')]
    [string]$Resolution = '960x540',
    [string]$Memory = '16G'
)

$ErrorActionPreference = 'Stop'

if (-not $Qemu) {
    $cmd = Get-Command qemu-system-x86_64 -ErrorAction SilentlyContinue
    if ($cmd) { $Qemu = $cmd.Source } else { $Qemu = 'C:\Program Files\qemu\qemu-system-x86_64.exe' }
}
if (-not (Test-Path $Qemu)) {
    Write-Error "QEMU не знайдено: $Qemu. Встанов╕ть: winget install SoftwareFreedomConservancy.QEMU"
}
$share = Join-Path (Split-Path $Qemu) 'share'
$code = Join-Path $share 'edk2-x86_64-code.fd'
$varsSource = Join-Path $share 'edk2-i386-vars.fd'
if (-not (Test-Path $code) -or -not (Test-Path $varsSource)) {
    Write-Error "Нема прошивки UEFI поруч ╕з QEMU: $share"
}

$default = Join-Path $PSScriptRoot 'out\wsm-k0-uefi.img'
if (-not $Image) {
    $Image = $default
    if ($Update -or -not (Test-Path $Image)) {
        Write-Host 'Беру образ з останньо╖ зелено╖ зб╕рки main...'
        Push-Location (Split-Path $PSScriptRoot)
        try {
            $run = gh run list --workflow fpc-build.yml --branch main --status success --limit 1 --json databaseId --jq '.[0].databaseId'
            if ($LASTEXITCODE -ne 0 -or -not $run) { Write-Error 'Не вдалося знайти зб╕рку: перев╕рте gh auth status.' }
            $temp = Join-Path $env:TEMP "wsm-kernel-$run"
            if (Test-Path $temp) { Remove-Item $temp -Recurse -Force }
            gh run download $run --name "kernel-k0-$run" --dir $temp
            if ($LASTEXITCODE -ne 0) { Write-Error "Артефакт зб╕рки $run не завантажився (збер╕га╓ться 14 дн╕в)." }
        } finally { Pop-Location }
        New-Item -ItemType Directory -Force (Split-Path $default) | Out-Null
        Copy-Item (Join-Path $temp 'wsm-k0-uefi.img') $default -Force
        Remove-Item $temp -Recurse -Force
    }
}
if (-not (Test-Path $Image)) { Write-Error "Образ не знайдено: $Image" }

# Зм╕нн╕ прошивки пишуться п╕д час роботи, тому кожен запуск бере св╕жу коп╕ю.
$vars = Join-Path $env:TEMP 'wsm-kernel-ovmf-vars.fd'
Copy-Item $varsSource $vars -Force

Write-Host "Образ: $Image"
$firmware = @(
    '-drive', "if=pflash,unit=0,format=raw,readonly=on,file=$code",
    '-drive', "if=pflash,unit=1,format=raw,file=$vars")

if ($Plain) {
    & $Qemu -name 'Vyshnia K0' -machine q35 -m 128 -vga std @firmware `
        -drive "format=raw,file=$Image,snapshot=on" `
        -rtc base=localtime -serial stdio -no-reboot
    return
}

# Порожн╕ диски тих самих обсяг╕в: qcow2 займа╓ лише те, що записано.
$diskDir = Join-Path $PSScriptRoot 'out\h170'
New-Item -ItemType Directory -Force $diskDir | Out-Null
$qemuImg = Join-Path (Split-Path $Qemu) 'qemu-img.exe'
$disks = @{ 'evo' = '120G'; 'hd321kj' = '298G'; 'nvme' = '932G' }
foreach ($name in $disks.Keys) {
    $path = Join-Path $diskDir "$name.qcow2"
    if (-not (Test-Path $path)) {
        & $qemuImg create -q -f qcow2 $path $disks[$name]
        if ($LASTEXITCODE -ne 0) { Write-Error "qemu-img не створив $path" }
    }
}

$width, $height = $Resolution -split 'x'
$board = 'manufacturer=Gigabyte Technology Co. Ltd.,product=H170-Gaming 3'
$machine = @(
    '-machine', 'q35', '-accel', 'whpx', '-accel', 'tcg',
    '-cpu', 'Skylake-Client-v3', '-smp', '4,cores=4,threads=1', '-m', $Memory,
    '-smbios', "type=1,$board", '-smbios', "type=2,$board",
    '-vga', 'none', '-device', "VGA,xres=$width,yres=$height",
    '-device', 'qemu-xhci,id=xhci',
    '-drive', "if=none,id=boot,format=raw,file=$Image,snapshot=on",
    '-device', 'usb-storage,bus=xhci.0,drive=boot,bootindex=1',
    '-drive', "if=none,id=evo,file=$diskDir\evo.qcow2",
    '-device', 'ide-hd,drive=evo,bus=ide.0,model=Samsung SSD 850 EVO 120GB',
    '-drive', "if=none,id=hd,file=$diskDir\hd321kj.qcow2",
    '-device', 'ide-hd,drive=hd,bus=ide.1,model=SAMSUNG HD321KJ',
    '-drive', "if=none,id=nv,file=$diskDir\nvme.qcow2",
    '-device', 'nvme,drive=nv,serial=WSM-QEMU',
    '-nic', 'user,model=e1000e',
    '-audiodev', 'none,id=audio', '-device', 'ich9-intel-hda', '-device', 'hda-duplex,audiodev=audio')
if ($Usb) {
    $machine += @('-device', 'usb-kbd,bus=xhci.0', '-device', 'usb-mouse,bus=xhci.0')
    Write-Host 'USB-клав╕атура, як у машини власника: ядро ╖╖ ще не чу╓. Щоб друкувати, запуст╕ть без -Usb.'
}
# В╕кно п╕ксель у п╕ксель. GTK оновлю╓ картинку з частотою мон╕тора (SDL ~30 раз╕в на
# секунду), тож курсор гостя руха╓ться плавн╕ше.
$view = @('-display', 'gtk,zoom-to-fit=off')
if ($FullScreen) {
    $view += '-full-screen'
    Write-Host 'Повний екран: Ctrl+Alt+F вих╕д, Ctrl+Alt+G в╕дпустити мишу.'
}
& $Qemu -name 'Vyshnia H170' @firmware @machine @view -rtc base=localtime -serial stdio -no-reboot
