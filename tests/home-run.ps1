# Only the one-screen window (tests\home.ps1), in its own sandbox:  powershell -ExecutionPolicy Bypass -File tests\home-run.ps1 [-Shots <folder>] [-Theme light] [-Scale 1.0]
param([string]$Root = (Split-Path $PSScriptRoot), [string]$Shots = '', [string]$Theme = '', [string]$Scale = '')
try { [Console]::OutputEncoding = New-Object Text.UTF8Encoding $false } catch {}
$t = Join-Path ([IO.Path]::GetTempPath()) ("steveai-home-" + [Guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Force "$t\lad\SteveCADConnect", "$t\app" | Out-Null
$set = @{ APPDATA = "$t\app"; LOCALAPPDATA = "$t\lad"; STEVECAD_DRYRUN = '1'; STEVECAD_SELFTEST = "$t\home.txt"; STEVECAD_REGTEST = (Join-Path $Root 'tests\home.ps1'); STEVECAD_OPENTEST = ''; STEVECAD_SHOTS = $Shots; STEVECAD_THEME = $Theme; STEVECAD_SCALE = $Scale }
$keep = @{}; foreach ($n in $set.Keys) { $keep[$n] = [Environment]::GetEnvironmentVariable($n); [Environment]::SetEnvironmentVariable($n, $(if ($set[$n]) { $set[$n] } else { $null })) }
$fail = 0
try {
  if ($Shots) { New-Item -ItemType Directory -Force $Shots | Out-Null }
  $w = Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -STA -File `"$(Join-Path $Root 'app\SteveCADConnect.ps1')`"" -PassThru -WindowStyle Hidden
  if (-not $w.WaitForExit(120000)) { $w.Kill() }
  if (Test-Path "$t\home.txt") { $l = [IO.File]::ReadAllLines("$t\home.txt"); $l | ForEach-Object { Write-Host $_ }; $fail = @($l | Where-Object { $_ -like 'FAIL*' }).Count } else { Write-Host 'FAIL  home test did not finish'; $fail = 1 }
  $e = "$t\lad\SteveCADConnect\errors.log"; if (Test-Path $e) { Write-Host 'FAIL  errors.log:'; Get-Content $e -Encoding UTF8 | ForEach-Object { Write-Host $_ }; $fail++ }
  # the terms at the real start of the window: "Thoát" closes it and leaves nothing behind
  $d = "$t\decline"; New-Item -ItemType Directory -Force "$d\lad", "$d\app" | Out-Null
  $env:LOCALAPPDATA = "$d\lad"; $env:APPDATA = "$d\app"; $env:STEVECAD_SELFTEST = $null; $env:STEVECAD_REGTEST = $null; $env:STEVECAD_TERMSTEST = 'decline'
  $w = Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -STA -File `"$(Join-Path $Root 'app\SteveCADConnect.ps1')`"" -PassThru -WindowStyle Hidden
  $end = $w.WaitForExit(60000); if (-not $end) { $w.Kill() }; $env:STEVECAD_TERMSTEST = $null
  $left = @(Get-ChildItem $d -Recurse -File -Force | Where-Object { $_.FullName -match 'SteveCADConnect|Steve AI' } | ForEach-Object { $_.FullName.Substring($d.Length) })
  if (-not $end -or $left) { Write-Host "FAIL  từ chối điều khoản khi mở cửa sổ: đóng=$end, còn lại: $left"; $fail++ } else { Write-Host 'PASS  từ chối điều khoản khi mở cửa sổ: cửa sổ đóng, không ghi file nào' }
  # silent: nothing recorded without -AcceptEula
  $cli = Join-Path $Root 'app\SteveCADConnect.ps1'; $sf = "$d\lad\SteveCADConnect\settings.json"; $has = { (Test-Path $sf) -and [IO.File]::ReadAllText($sf) -match '"EulaVersion"' }
  & powershell -NoProfile -ExecutionPolicy Bypass -File $cli -Connect -Cad zwcad -Client codex | Out-Null
  if (& $has) { Write-Host 'FAIL  cài im lặng đã tự ghi đồng ý'; $fail++ } else { Write-Host 'PASS  cài im lặng không ghi đồng ý' }
  & powershell -NoProfile -ExecutionPolicy Bypass -File $cli -Connect -Cad zwcad -Client codex -AcceptEula | Out-Null
  if (& $has) { Write-Host 'PASS  -AcceptEula ghi đồng ý' } else { Write-Host 'FAIL  -AcceptEula không ghi'; $fail++ }
} finally { foreach ($n in $keep.Keys) { [Environment]::SetEnvironmentVariable($n, $keep[$n]) }; Remove-Item $t -Recurse -Force -ErrorAction SilentlyContinue }
exit $(if ($fail) { 1 } else { 0 })
