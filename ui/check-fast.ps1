# SPDX-License-Identifier: LicenseRef-Volnist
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
        $env:VY_QUICK = '1'      # tests.test_ui_m0 запускає --selftest-quick; повний прогін робить CI
        $out = python -m unittest tests.test_ui_m0 tests.test_ui_font tests.test_docs tests.test_fp_uk tests.test_state_ownership 2>&1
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
      $wslPath = '/mnt/' + $ui.Substring(0, 1).ToLower() + $ui.Substring(2).Replace('\', '/')
      $cmd = "cd '$wslPath' && mkdir -p build/l && fpc -Sd -FUbuild/l -Fusrc -obuild/l/vy src/vyshnia_m0.lpr 2>&1 | grep -E 'Error|Fatal'; ./build/l/vy --selftest 2>&1 | grep -E '^FAIL|усі перевірки'"
      $out = wsl -- bash -lc $cmd 2>&1
      $out | ForEach-Object { Write-Host $_ }
      return [bool]($out | Select-String 'усі перевірки пройдено') -and -not ($out | Select-String 'Error|Fatal|^FAIL')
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
