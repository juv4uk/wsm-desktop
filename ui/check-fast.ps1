# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Швидка перевірка UI «Вишні» на хості, без образу й QEMU (кілька десятків секунд).
#
#   ui/check-fast.ps1            компіляція, selftest (коротка «мавпа»), unit-тести UI, власники документів
#   ui/check-fast.ps1 -Linux     те саме й компіляція та selftest для Linux (через WSL, довше)
#   ui/check-fast.ps1 -Shot dash зберегти знімок вікна й відкрити його (dash, icons)
#
# Це не заміна образу: ввід, завантаження, збереження після перезапуску й фреймбуфер
# перевіряються лише в QEMU (ui/run-qemu.ps1).
param(
  [switch]$Linux,
  [string]$Shot = ''
)
$ErrorActionPreference = 'Continue'   # стан кроків читаємо самі, stderr команд не є помилкою
[Console]::OutputEncoding = [Text.Encoding]::UTF8   # українські рядки з selftest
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
  Step 'компіляція (змінені модулі)' {
    $out = fpc -Sd -FUbuild/t -Fusrc -obuild/t/vy.exe src/vyshnia_m0.lpr 2>&1
    $e = $out | Select-String 'Error|Fatal'
    if ($e) { $e | ForEach-Object { Write-Host $_ }; return $false }
    return $true
  }
  if (-not $fail) {
    Step 'selftest (коротка «мавпа») і unit-тести UI й документів' {
      Push-Location $repo
      try {
        # Чистий FPC: коротка «мавпа», еталонні кадри, шрифт; повну «мавпу» робить CI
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
        # Перевіряємо мережеві UTF-8 рядки окремо на Windows: консольна ACP
        # не повинна змінювати байти, які повертає vy_net.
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
    Step 'власники документів' {
      Push-Location $repo
      try {
        $out = python scripts/check_doc_ownership.py 2>&1
        Write-Host ($out | Select-Object -Last 1)
        return ($LASTEXITCODE -eq 0)
      } finally { Pop-Location }
    }
  }
  if ($Linux -and -not $fail) {
    Step 'Linux: компіляція й selftest (WSL)' {
      # Потрібен Free Pascal усередині WSL. Змінні середовища (за потреби):
      #   VY_WSL_DISTRO  назва дистрибутива WSL (інакше типовий)
      #   VY_WSL_FPC     повний шлях до fpc у WSL (інакше fpc з PATH)
      #   VY_WSL_PREP    команда bash перед збіркою, наприклад export PATH=...:$PATH
      $wslPath = '/mnt/' + $ui.Substring(0, 1).ToLower() + $ui.Substring(2).Replace('\', '/')
      $fpc = if ($env:VY_WSL_FPC) { $env:VY_WSL_FPC } else { 'fpc' }
      $prep = if ($env:VY_WSL_PREP) { $env:VY_WSL_PREP } else { 'true' }
      $cmd = "$prep; command -v $fpc >/dev/null || { echo 'НЕМАЄ fpc у WSL: задайте VY_WSL_FPC'; exit 3; }; " +
             "cd '$wslPath' && rm -rf /tmp/vy-fast-lk && mkdir -p /tmp/vy-fast-lk && " +
             "$fpc -Mobjfpc -Sh -O2 -FU/tmp/vy-fast-lk -Fusrc -o/tmp/vy-fast-lk/vy src/vyshnia_m0.lpr 2>&1 | grep -E 'Error|Fatal'; " +
             "/tmp/vy-fast-lk/vy --selftest-quick 2>&1 | grep -E '^FAIL|усі перевірки'"
      $args = @()
      if ($env:VY_WSL_DISTRO) { $args += @('-d', $env:VY_WSL_DISTRO) }
      # команду передаємо в base64: wsl.exe інакше сам розкриває $ і лапки
      $b64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($cmd))
      $out = & wsl @args -- bash -c "echo $b64 | base64 -d | bash" 2>&1
      $out | ForEach-Object { Write-Host $_ }
      $text = ($out | Out-String)
      return ($text -match 'усі перевірки пройдено') -and ($text -notmatch 'Error|Fatal|FAIL|НЕМАЄ')
    }
  }
  if ($Shot -ne '' -and -not $fail) {
    Step ("знімок: " + $Shot) {
      $png = & python -X utf8 tools/shot.py $Shot 2>&1
      Write-Host $png
      if (Test-Path $png) { Start-Process $png }
      return $true
    }
  }
} finally { Pop-Location }
$sw.Stop()
$total = [math]::Round($sw.Elapsed.TotalSeconds, 1)
if ($fail) { Write-Host ("Перевірка не пройшла за " + $total + " с") -ForegroundColor Red; exit 1 }
Write-Host ("Усе пройшло за " + $total + " с") -ForegroundColor Green
