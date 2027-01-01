# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Dot-source this file from PowerShell to activate local Windows and WSL tools.

$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$toolRoot = Join-Path $repo 'bazar\local-tools'
$shimRoot = Join-Path $toolRoot 'windows\bin'

$toolAliases = [ordered]@{
    'bazar' = 'bazar'
    'jq' = 'jq'
    'ppcrosswasm32' = 'ppcrosswasm32'
    'ppcrossx64' = 'ppcrossx64'
    'wsm-classify' = 'wsm-classify'
    'wsl-curl' = 'curl'
    'wsl-dd' = 'dd'
    'wsl-fpc' = 'fpc'
    'wsl-gcc' = 'gcc'
    'wsl-iconv' = 'iconv'
    'wsl-ld' = 'ld'
    'wsl-make' = 'make'
    'wsl-mcopy' = 'mcopy'
    'wsl-mkfs.vfat' = 'mkfs.vfat'
    'wsl-nm' = 'nm'
    'wsl-objcopy' = 'objcopy'
    'wsl-qemu-img' = 'qemu-img'
    'wsl-qemu-system-x86_64' = 'qemu-system-x86_64'
    'wsl-sha256sum' = 'sha256sum'
    'wsl-sgdisk' = 'sgdisk'
    'wsl-xz' = 'xz'
}

$nativeCommands = @('fpc.exe', 'make.exe', 'qemu-img.exe', 'qemu-system-x86_64.exe')
$nativeDirectories = @()
foreach ($name in $nativeCommands) {
    $application = Get-Command $name -CommandType Application -ErrorAction SilentlyContinue
    if (-not $application) {
        throw "Required Windows tool '$name' is not currently resolvable."
    }
    $nativeDirectories += Split-Path -Parent $application.Source
}

$wslRepo = (& wsl.exe --exec wslpath -u $repo | Out-String).Trim()
if ($LASTEXITCODE -ne 0 -or -not $wslRepo) {
    throw 'Could not translate the repository path into WSL.'
}
$linuxCommands = (@($toolAliases.Values) | Sort-Object -Unique) -join ' '
$checkCommand = '. "{0}/scripts/activate-local-tools.sh" >/dev/null || exit; for tool in {1}; do command -v "$tool" >/dev/null 2>&1 || exit 1; done' -f $wslRepo, $linuxCommands
& wsl.exe --exec bash -lc $checkCommand
if ($LASTEXITCODE -ne 0) {
    throw 'The WSL toolchain is incomplete; Windows PATH was not changed.'
}

[System.IO.Directory]::CreateDirectory($shimRoot) | Out-Null
$wrapperTemplate = @'
@echo off
setlocal
for %%I in ("%~dp0..\..\..\..") do set "WSM_REPO=%%~fI"
for /f "delims=" %%R in ('wsl.exe --exec wslpath -u "%WSM_REPO%"') do set "WSM_REPO_WSL=%%R"
if not defined WSM_REPO_WSL exit /b 2
wsl.exe --exec bash "%WSM_REPO_WSL%/scripts/run-wsl-local-tool.sh" "__WSM_TOOL__" %*
exit /b %errorlevel%
'@
foreach ($alias in $toolAliases.Keys) {
    $wrapperPath = Join-Path $shimRoot ($alias + '.cmd')
    $wrapper = $wrapperTemplate.Replace('__WSM_TOOL__', $toolAliases[$alias]) + "`r`n"
    [System.IO.File]::WriteAllText($wrapperPath, $wrapper, [System.Text.Encoding]::ASCII)
}
foreach ($staleAlias in @('curl', 'dd', 'fpc', 'gcc', 'iconv', 'ld', 'make', 'mkfs.vfat', 'mcopy', 'nm', 'objcopy', 'qemu-img', 'qemu-system-x86_64', 'sha256sum', 'sgdisk', 'xz')) {
    $staleWrapper = Join-Path $shimRoot ($staleAlias + '.cmd')
    if (Test-Path -LiteralPath $staleWrapper) {
        [System.IO.File]::Delete($staleWrapper)
    }
}

$pathEntriesToAdd = @($shimRoot) + @($nativeDirectories | Select-Object -Unique)
foreach ($scope in @('User', 'Process')) {
    if ($scope -eq 'User') {
        $currentPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    } else {
        $currentPath = $env:Path
    }
    $entries = @($currentPath -split ';' | Where-Object { $_ -and $_.Trim() })
    foreach ($directory in $pathEntriesToAdd) {
        $normalized = $directory.Trim().TrimEnd([char[]]@('\', '/'))
        $alreadyPresent = $false
        foreach ($entry in $entries) {
            if ($entry.Trim().TrimEnd([char[]]@('\', '/')) -ieq $normalized) {
                $alreadyPresent = $true
                break
            }
        }
        if (-not $alreadyPresent) {
            $entries = @($directory) + $entries
        }
    }
    $updatedPath = $entries -join ';'
    if ($scope -eq 'User') {
        if ($updatedPath -ne $currentPath) {
            [Environment]::SetEnvironmentVariable('Path', $updatedPath, 'User')
        }
    } else {
        $env:Path = $updatedPath
    }
}

Write-Output "Windows and WSL tools active; shim directory: $shimRoot"
Write-Output 'Native Windows FPC, Make, and QEMU remain available under their original command names.'
Write-Output 'WSL-only tools are exposed through the generated Windows command shims.'