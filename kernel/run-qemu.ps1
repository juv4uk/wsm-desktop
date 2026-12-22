# SPDX-License-Identifier: LicenseRef-VOLNOSTI
#
# Запуск власного ядра WSM (kernel/) у QEMU на Windows.
#
#   powershell -File kernel\run-qemu.ps1             # машина власника, наскільки вміє QEMU
#   powershell -File kernel\run-qemu.ps1 -FullScreen  # те саме на весь екран
#   powershell -File kernel\run-qemu.ps1 -Usb         # USB-клавіатура й миша, як на залізі
#   powershell -File kernel\run-qemu.ps1 -Plain       # мала проста машина (128 МіБ)
#   powershell -File kernel\run-qemu.ps1 -Update      # свіжий образ з останньої зеленої збірки main
#   powershell -File kernel\run-qemu.ps1 -Image D:\vm\wsm.img
#
# Образ збирає CI (kernel/build-uefi-image.sh); для завантаження з CI потрібен gh з входом.
# Миша не захоплюється: ядро бере її абсолютні координати (vmmouse).
# QEMU беруть з PATH або з C:\Program Files\qemu. Звіт ядра про залізо друкується тут же,
# в консолі. Вікно закривається хрестиком. Образ не змінюється (-snapshot), фізичні диски
# не використовуються.
#
# Типова машина повторює: i5-6400 (Skylake, 4 ядра) з прискоренням WHPX, 4 ГіБ (-Memory; 16G на 16-гігабайтній Windows не вміщається),
# 960x540, точка в точку (-Resolution 1920x1080, як монітор), назву плати, SATA AHCI з двома дисками й NVMe
# (порожні, у kernel\out\h170), диск стану virtio (out\wsm-state.disk: на ньому Вишня
# пам'ятає налаштування між запусками; щоб забути все, зітріть цей файл), завантаження з USB-флешки, xHCI, звук Intel HDA.
# QEMU не вміє: чипсет H170 (тут q35), GTX 1050 Ti (тут проста VGA), мережеву Killer E2200
# (тут e1000e). Ввід типово йде через PS/2, бо драйвера USB в ядрі ще нема. З -Usb
# клавіатура мовчить; мишу QEMU все одно подає через PS/2. Чи емулює PS/2 ваш BIOS,
# покаже лише справжній запуск.

param(
    [string]$Image = '',
    [string]$Qemu = '',
    [switch]$Update,
    [switch]$Plain,
    [switch]$Usb,
    # Колишні перемикачі: тепер це типова поведінка, приймаються мовчки.
    [switch]$H170,
    [switch]$Ps2,
    [switch]$FullScreen,
    [ValidatePattern('^\d+x\d+$')]
    [string]$Resolution = '960x540',
    [string]$Memory = '4G'
)

$ErrorActionPreference = 'Stop'

if (-not $Qemu) {
    $cmd = Get-Command qemu-system-x86_64 -ErrorAction SilentlyContinue
    if ($cmd) { $Qemu = $cmd.Source } else { $Qemu = 'C:\Program Files\qemu\qemu-system-x86_64.exe' }
}
if (-not (Test-Path $Qemu)) {
    Write-Error "QEMU не знайдено: $Qemu. Встановіть: winget install SoftwareFreedomConservancy.QEMU"
}
$share = Join-Path (Split-Path $Qemu) 'share'
$code = Join-Path $share 'edk2-x86_64-code.fd'
$varsSource = Join-Path $share 'edk2-i386-vars.fd'
if (-not (Test-Path $code) -or -not (Test-Path $varsSource)) {
    Write-Error "Нема прошивки UEFI поруч із QEMU: $share"
}

$default = Join-Path $PSScriptRoot 'out\wsm-k0-uefi.img'
if (-not $Image) {
    $Image = $default
    if ($Update -or -not (Test-Path $Image)) {
        Write-Host 'Беру образ з останньої зеленої збірки main...'
        Push-Location (Split-Path $PSScriptRoot)
        try {
            $run = gh run list --workflow fpc-build.yml --branch main --status success --limit 1 --json databaseId --jq '.[0].databaseId'
            if ($LASTEXITCODE -ne 0 -or -not $run) { Write-Error 'Не вдалося знайти збірку: перевірте gh auth status.' }
            $temp = Join-Path $env:TEMP "wsm-kernel-$run"
            if (Test-Path $temp) { Remove-Item $temp -Recurse -Force }
            gh run download $run --name "wsm-fpc-uefi-preview-$run" --dir $temp
            if ($LASTEXITCODE -ne 0) { Write-Error "Артефакт збірки $run не завантажився (зберігається 14 днів)." }
        } finally { Pop-Location }
        New-Item -ItemType Directory -Force (Split-Path $default) | Out-Null
        Copy-Item (Join-Path $temp 'wsm-k0-uefi.img') $default -Force
        $fresh = Join-Path $temp 'wsm-state-template.disk'
        if (Test-Path $fresh) { Copy-Item $fresh (Split-Path $default) -Force }
        Remove-Item $temp -Recurse -Force
    }
}
if (-not (Test-Path $Image)) { Write-Error "Образ не знайдено: $Image" }

# Змінні прошивки пишуться під час роботи, тому кожен запуск бере свіжу копію.
$vars = Join-Path $env:TEMP 'wsm-kernel-ovmf-vars.fd'
Copy-Item $varsSource $vars -Force

Write-Host "Образ: $Image"
$firmware = @(
    '-drive', "if=pflash,unit=0,format=raw,readonly=on,file=$code",
    '-drive', "if=pflash,unit=1,format=raw,file=$vars")

# Диск стану свій для кожного користувача: образ оновлюється, а він лишається.
$state = Join-Path $PSScriptRoot 'out\wsm-state.disk'
$template = Join-Path (Split-Path $Image) 'wsm-state-template.disk'
if (-not (Test-Path $state) -and (Test-Path $template)) {
    New-Item -ItemType Directory -Force (Split-Path $state) | Out-Null
    Copy-Item $template $state
}
$stateDrive = @()
if (Test-Path $state) {
    $stateDrive = @('-drive', "if=none,id=state,format=raw,file=$state",
        '-device', 'virtio-blk-pci,drive=state,disable-legacy=on')
    Write-Host "Диск стану: $state"
} else {
    Write-Host 'Диска стану нема: цього разу налаштування не збережуться (-Update).'
}

if ($Plain) {
    & $Qemu -name 'Vyshnia K0' -machine q35 -m 128 -vga none -device VGA,vgamem_mb=8,edid=on,xres=$($Resolution.Split('x')[0]),yres=$($Resolution.Split('x')[1]) @firmware `
        -drive "format=raw,file=$Image,snapshot=on" @stateDrive `
        -rtc base=localtime -serial stdio -no-reboot
    return
}

# Порожні диски тих самих обсягів: qcow2 займає лише те, що записано.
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
    '-vga', 'none', '-device', "VGA,vgamem_mb=8,edid=on,xres=$width,yres=$height",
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
    Write-Host 'USB-клавіатура, як у машини власника: ядро її ще не чує. Щоб друкувати, запустіть без -Usb.'
}
# Вікно піксель у піксель. GTK оновлює картинку з частотою монітора (SDL ~30 разів на
# секунду), тож курсор гостя рухається плавніше.
$view = @('-display', 'gtk,zoom-to-fit=off')
if ($FullScreen) {
    $view += '-full-screen'
    Write-Host 'Повний екран: Ctrl+Alt+F вихід, Ctrl+Alt+G відпустити мишу.'
}
& $Qemu -name 'Vyshnia H170' @firmware @machine @stateDrive @view -rtc base=localtime -serial stdio -no-reboot
