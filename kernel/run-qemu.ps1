# SPDX-License-Identifier: LicenseRef-VOLNOSTI
#
# Запуск власного ядра WSM (kernel/) у QEMU на Windows.
#
#   powershell -File kernel\run-qemu.ps1            # наявний образ; якщо нема, візьме з CI
#   powershell -File kernel\run-qemu.ps1 -Update    # свіжий образ з останньої зеленої збірки main
#   powershell -File kernel\run-qemu.ps1 -Image D:\vm\wsm.img
#
# Образ збирає CI (kernel/build-uefi-image.sh); для завантаження з CI потрібен gh з входом.
# QEMU беруть з PATH або з C:\Program Files\qemu. Звіт ядра про залізо друкується тут же,
# в консолі. Вікно закривається хрестиком. Образ не змінюється (-snapshot), фізичні диски
# не використовуються.

param(
    [string]$Image = '',
    [string]$Qemu = '',
    [switch]$Update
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
            gh run download $run --name "kernel-k0-$run" --dir $temp
            if ($LASTEXITCODE -ne 0) { Write-Error "Артефакт збірки $run не завантажився (зберігається 14 днів)." }
        } finally { Pop-Location }
        New-Item -ItemType Directory -Force (Split-Path $default) | Out-Null
        Copy-Item (Join-Path $temp 'wsm-k0-uefi.img') $default -Force
        Remove-Item $temp -Recurse -Force
    }
}
if (-not (Test-Path $Image)) { Write-Error "Образ не знайдено: $Image" }

# Змінні прошивки пишуться під час роботи, тому кожен запуск бере свіжу копію.
$vars = Join-Path $env:TEMP 'wsm-kernel-ovmf-vars.fd'
Copy-Item $varsSource $vars -Force

Write-Host "Образ: $Image"
& $Qemu -name 'Vyshnia K0' -machine q35 -m 128 -vga std `
    -drive "if=pflash,unit=0,format=raw,readonly=on,file=$code" `
    -drive "if=pflash,unit=1,format=raw,file=$vars" `
    -drive "format=raw,file=$Image,snapshot=on" `
    -serial stdio -no-reboot
