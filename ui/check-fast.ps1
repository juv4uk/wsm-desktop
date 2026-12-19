?# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Швидка перев╕рка UI "Вишн╕" на хост╕, без образу й QEMU (к╕лька десятк╕в секунд).
#
#   ui/check-fast.ps1            комп╕ляц╕я, selftest (коротка "мавпа"), unit-тести UI, власники документ╕в
#   ui/check-fast.ps1 -Linux     те саме й комп╕ляц╕я та selftest для Linux (через WSL, довше)
#   ui/check-fast.ps1 -Shot dash зберегти зн╕мок в╕кна й в╕дкрити його (dash, icons)
#
# Це не зам╕на образу: вв╕д, завантаження, збереження п╕сля перезапуску й фреймбуфер
# перев╕ряються лише в QEMU (ui/run-qemu.ps1).
param(
  [switch]$Linux,
  [string]$Shot = ''
)
$ErrorActionPreference = 'Continue'   # стан крок╕в чита╓мо сам╕, stderr команд не ╓ помилкою
[Console]::OutputEncoding = [Text.Encoding]::UTF8   # укра╖нськ╕ рядки з selftest
$ui = $PSScriptRoot
$repo = Split-Path $ui -Parent
$sw = [Diagnostics.Stopwatch]::StartNew()
$fail = $false

function Step($name, [scriptblock]$body) {
  $t = [Diagnostics.Stopwatch]::StartNew()
  Write-Host ("--- " + $name) -ForegroundColor Cyan
  $ok = & $body
  $t.Stop()
  $s = [math]::Round($t.Elapsed.TotalSeconds, 1)
  if ($ok) { Write-Host ("ок, " + $s + " с") -ForegroundColor Green }
  else { Write-Host ("ПОМИЛКА, " + $s + " с") -ForegroundColor Red; $script:fail = $true }
}

Push-Location $ui
try {
  New-Item -ItemType Directory -Force build/t | Out-Null
  Step 'комп╕ляц╕я (зм╕нен╕ модул╕)' {
    $out = fpc -Sd -FUbuild/t -Fusrc -obuild/t/vy.exe src/vyshnia_m0.lpr 2>&1
    $e = $out | Select-String 'Error|Fatal'
    if ($e) { $e | ForEach-Object { Write-Host $_ }; return $false }
    return $true
  }
  if (-not $fail) {
    Step 'selftest (коротка "мавпа") ╕ unit-тести UI й документ╕в' {
      Push-Location $repo
      try {
        # Чистий FPC: коротка "мавпа", еталонн╕ кадри, шрифт; повну "мавпу" робить CI
        $ui = Join-Path $repo 'ui'
        $vy = Join-Path $ui 'build\t\vy.exe'
        $out = & $vy --selftest-quick 2>&1
        if ($LASTEXITCODE -ne 0) { $out | Select-Object -Last 15 | ForEach-Object { Write-Host $_ }; return $false }
        New-Item -ItemType Directory -Force (Join-Path $ui 'build\g') | Out-Null
        $g = Join-Path $ui 'build\g\golden.exe'
        $f = Join-Path $ui 'build\g\font.exe'
        $o = & fpc -Mobjfpc -Sh -O2 "-FU$ui\build\g" "-Fu$ui\src" "-o$g" "$ui\tests\golden_selftest.lpr" 2>&1
        if ($LASTEXITCODE -ne 0) { $o | Select-Object -Last 8 | ForEach-Object { Write-Host $_ }; return $false }
        $o = & fpc -Mobjfpc -Sh -O2 "-FU$ui\build\g" "-Fu$ui\tools" "-Fu$ui\src" "-o$f" "$ui\tools\font_selftest.lpr" 2>&1
        if ($LASTEXITCODE -ne 0) { $o | Select-Object -Last 8 | ForEach-Object { Write-Host $_ }; return $false }
        # Перев╕ря╓мо мережев╕ UTF-8 рядки окремо на Windows: консольна ACP
        # не повинна зм╕нювати байти, як╕ поверта╓ vy_net.
        $net = Join-Path $ui 'build\g\net.exe'
        $o = & fpc -Mobjfpc -Sh -O2 "-FU$ui\build\g" "-Fu$ui\src" "-o$net" "$ui\tests\vy_net_selftest.lpr" 2>&1
        if ($LASTEXITCODE -ne 0) { $o | Select-Object -Last 8 | ForEach-Object { Write-Host $_ }; return $false }
        $out = & $net 2>&1
        if ($LASTEXITCODE -ne 0) { $out | ForEach-Object { Write-Host $_ }; return $false }
        Remove-Item -Recurse -Force (Join-Path $ui 'build\g\tmp') -ErrorAction SilentlyContinue
        $out = & $g $vy $ui (Join-Path $ui 'build\g\tmp') 2>&1
        if ($LASTEXITCODE -ne 0) { $out | Where-Object { $_ -notmatch '^ok' } | ForEach-Object { Write-Host $_ }; return $false }
        $out = & $f $repo 2>&1
        if ($LASTEXITCODE -ne 0) { $out | Where-Object { $_ -notmatch '^ok' } | ForEach-Object { Write-Host $_ }; return $false }
        $out = python -m unittest tests.test_docs tests.test_fp_uk tests.test_state_ownership 2>&1
        $last = ($out | Select-Object -Last 1)
        if ("$last" -ne 'OK') { $out | Select-Object -Last 15 | ForEach-Object { Write-Host $_ }; return $false }
        return $true
      } finally { Remove-Item Env:VY_QUICK -ErrorAction SilentlyContinue; Pop-Location }
    }
    Step 'власники документ╕в' {
      Push-Location $repo
      try {
        $out = python scripts/check_doc_ownership.py 2>&1
        Write-Host ($out | Select-Object -Last 1)
        return ($LASTEXITCODE -eq 0)
      } finally { Pop-Location }
    }
  }
  if ($Linux -and -not $fail) {
    Step 'Linux: комп╕ляц╕я й selftest (WSL)' {
      # Потр╕бен Free Pascal усередин╕ WSL. Зм╕нн╕ середовища (за потреби):
      #   VY_WSL_DISTRO  назва дистрибутива WSL (╕накше типовий)
      #   VY_WSL_FPC     повний шлях до fpc у WSL (╕накше fpc з PATH)
      #   VY_WSL_PREP    команда bash перед зб╕ркою, наприклад export PATH=...:$PATH
      $wslPath = '/mnt/' + $ui.Substring(0, 1).ToLower() + $ui.Substring(2).Replace('\', '/')
      $fpc = if ($env:VY_WSL_FPC) { $env:VY_WSL_FPC } else { 'fpc' }
      $prep = if ($env:VY_WSL_PREP) { $env:VY_WSL_PREP } else { 'true' }
      $cmd = "$prep; command -v $fpc >/dev/null || { echo 'НЕМА╢ fpc у WSL: задайте VY_WSL_FPC'; exit 3; }; " +
             "cd '$wslPath' && rm -rf /tmp/vy-fast-lk && mkdir -p /tmp/vy-fast-lk && " +
             "$fpc -Mobjfpc -Sh -O2 -FU/tmp/vy-fast-lk -Fusrc -o/tmp/vy-fast-lk/vy src/vyshnia_m0.lpr 2>&1 | grep -E 'Error|Fatal'; " +
             "/tmp/vy-fast-lk/vy --selftest-quick 2>&1 | grep -E '^FAIL|ус╕ перев╕рки'"
      $args = @()
      if ($env:VY_WSL_DISTRO) { $args += @('-d', $env:VY_WSL_DISTRO) }
      # команду переда╓мо в base64: wsl.exe ╕накше сам розкрива╓ $ ╕ лапки
      $b64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($cmd))
      $out = & wsl @args -- bash -c "echo $b64 | base64 -d | bash" 2>&1
      $out | ForEach-Object { Write-Host $_ }
      $text = ($out | Out-String)
      return ($text -match 'ус╕ перев╕рки пройдено') -and ($text -notmatch 'Error|Fatal|FAIL|НЕМА╢')
    }
  }
  if ($Shot -ne '' -and -not $fail) {
    Step ("зн╕мок: " + $Shot) {
      $png = & python -X utf8 tools/shot.py $Shot 2>&1
      Write-Host $png
      if (Test-Path $png) { Start-Process $png }
      return $true
    }
  }
} finally { Pop-Location }
$sw.Stop()
$total = [math]::Round($sw.Elapsed.TotalSeconds, 1)
if ($fail) { Write-Host ("Перев╕рка не пройшла за " + $total + " с") -ForegroundColor Red; exit 1 }
Write-Host ("Усе пройшло за " + $total + " с") -ForegroundColor Green
