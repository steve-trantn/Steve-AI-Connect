# The .cmd that opens the assistant: Codex that cannot start its background server ("Access is denied")
# is started again with --no-daemon. Runs a copy of SteveAI.ps1 -Prepare in a sandbox, where Find-Codex
# gives a fake codex (the one of this PC is never run), then runs the .cmd it wrote.
param([string]$Repo = (Split-Path $PSScriptRoot))
$t = Join-Path ([IO.Path]::GetTempPath()) ("steveai-launcher-" + [Guid]::NewGuid().ToString('N').Substring(0, 8))
$fail = 0
$keep = @{}; foreach ($n in 'APPDATA', 'LOCALAPPDATA', 'USERPROFILE', 'STEVECAD_DRYRUN') { $keep[$n] = [Environment]::GetEnvironmentVariable($n) }
function Check([string]$name, [bool]$ok, $got) { if ($ok) { Write-Host "PASS  $name" } else { Write-Host "FAIL  $name :: $($got -join ' | ')"; $script:fail++ } }
try {
  New-Item -ItemType Directory -Force "$t\lad\SteveCADConnect", "$t\app", "$t\home", "$t\bin", "$t\WindowsApps", "$t\repo" | Out-Null
  Copy-Item (Join-Path $Repo 'app') "$t\repo" -Recurse
  Add-Content "$t\repo\app\core.ps1" 'function Find-Codex { $env:FAKE_EXE }' -Encoding UTF8
  # FAKE_CODEX: daemon = fails unless --no-daemon, ok = works, bad = always fails
  $fake = "$t\bin\codex.cmd"
  [IO.File]::WriteAllText($fake, (@('@echo off', '>>"%FAKE_LOG%" echo %*',
    'if "%FAKE_CODEX%"=="ok" exit /b 0', 'if "%FAKE_CODEX%"=="bad" exit /b 1',
    'echo %* | %SystemRoot%\System32\find.exe "--no-daemon" >nul', 'if errorlevel 1 exit /b 1', 'exit /b 0') -join "`r`n"))
  $env:APPDATA = "$t\app"; $env:LOCALAPPDATA = "$t\lad"; $env:USERPROFILE = "$t\home"; $env:STEVECAD_DRYRUN = '1'
  Copy-Item $fake "$t\WindowsApps\codex.cmd"
  $env:FAKE_LOG = "$t\calls.txt"; $env:FAKE_EXE = $fake

  function Run([string]$mode, [string[]]$more) {
    $o = & powershell -NoProfile -ExecutionPolicy Bypass -File "$t\repo\app\SteveAI.ps1" -Client codex -Prepare @more | Out-String | ConvertFrom-Json
    Remove-Item $env:FAKE_LOG -ErrorAction SilentlyContinue
    $env:FAKE_CODEX = $mode
    $script:out = @(cmd /c "`"$($o.bat)`" < nul" 2>&1)
    $script:calls = @(if (Test-Path $env:FAKE_LOG) { Get-Content $env:FAKE_LOG })
  }

  Run 'daemon' @()
  Check 'Codex loi tien trinh nen: tu chay lai voi --no-daemon' ($calls.Count -eq 2 -and $calls[0] -notmatch 'no-daemon' -and $calls[1] -match 'no-daemon' -and -not ($out -match 'dung voi loi')) ($calls + $out)
  Run 'ok' @()
  Check 'Codex chay tot: mo mot lan' ($calls.Count -eq 1) ($calls + $out)
  Run 'bad' @()
  Check 'Codex van loi: thu lai dung mot lan, roi bao so ho tro' ($calls.Count -eq 2 -and ($out -match 'dung voi loi')) ($calls + $out)
  Run 'daemon' @('-Resume')
  Check 'Mo lai cuoc tro chuyen cu: resume --no-daemon' ($calls.Count -eq 2 -and $calls[1] -match '^"resume" "--no-daemon"') ($calls + $out)
  Run 'daemon' @('-Skill', 'cong-3d')
  Check 'Chay skill: lan thu lai giu nguyen yeu cau' ($calls.Count -eq 2 -and $calls[1] -match 'no-daemon' -and $calls[1] -match 'name=cong-3d') ($calls + $out)
  $env:FAKE_EXE = "$t\WindowsApps\codex.cmd"; Run 'daemon' @()
  Check 'Codex ban Microsoft Store: co san --no-daemon, mo mot lan' ($calls.Count -eq 1 -and $calls[0] -match 'no-daemon') ($calls + $out)
} finally {
  foreach ($n in $keep.Keys) { [Environment]::SetEnvironmentVariable($n, $keep[$n]) }
  $env:FAKE_LOG = $null; $env:FAKE_CODEX = $null; $env:FAKE_EXE = $null
  Remove-Item $t -Recurse -Force -ErrorAction SilentlyContinue
}
exit $(if ($fail) { 1 } else { 0 })
