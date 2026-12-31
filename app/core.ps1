# Steve AI Connect - core logic shared by the GUI and the command line.
# Dot-source this file. Set $script:LogSink / $script:ConfirmSink to redirect messages and questions.

$ErrorActionPreference = 'Stop'
$script:AppName   = 'Steve AI Connect'
$script:AppId     = 'SteveCADConnect'
$script:Root      = Split-Path $PSScriptRoot
$script:Version   = (Get-Content (Join-Path $script:Root 'VERSION') -ErrorAction SilentlyContinue | Select-Object -First 1)
$script:AppHome   = Join-Path $env:LOCALAPPDATA $script:AppId
$script:ToolDir   = Join-Path $script:AppHome 'tool'
$script:VenvPy    = Join-Path $script:AppHome 'venv\Scripts\python.exe'
$script:Workspace = Join-Path $env:USERPROFILE 'Steve-CAD-AI'
$script:Utf8      = New-Object Text.UTF8Encoding($false)
$script:IsGui     = $false
$script:Author    = 'Steve Tran'
$script:Phone     = '0987 779 228'
$script:Contact   = "$($script:Author) | $($script:Phone)"
$script:RepoUrl   = 'https://github.com/steve-trantn/Steve-AI-Connect'
# the author's page and S-Studio: the same addresses are in chat\web\about.js
$script:FacebookUrl = 'https://web.facebook.com/s.trantrungnguyen'
$script:SStudioUrl  = 'https://github.com/steve-trantn/Sstudio'
# Claude's own sign-up page (no referral link: Anthropic forbids handing those out by automated means) for people without a Claude account; the same address is in chat\web\guide.js
$script:ClaudeSignupUrl = 'https://claude.ai/login'
# server for feedback, shared skills and opt-in error reports (register\Code.gs deployed as a web app, the .../exec address)
$script:RegisterUrl = 'https://script.google.com/macros/s/AKfycbxxGPIt7HH86zXb0LUuc4nDyPKUPjdZn0vUT8df73YQha0gQfTZahNctXeyKDUraFXh3Q/exec'
if ($env:STEVECAD_REGURL) { $script:RegisterUrl = $env:STEVECAD_REGURL }   # tests
# products and services shown in the "buy me a coffee" dialog
$script:Products = @('ADSCivil BIM', 'ZWCAD', 'ADSCivil CDE', 'ADSCivil BIM Studio', 'ADSCivil IFC', 'Đào tạo BIM', 'Thuê làm dự án BIM')

# our own MCP server for ZWCAD / AutoCAD (folder server\ of this tool), installed to %LOCALAPPDATA%
$script:ServerDir = Join-Path $script:AppHome 'server'
$script:Settings  = Join-Path $script:AppHome 'settings.json'

$script:CadList    = @('zwcad', 'autocad', 'adscivil')
$script:CadLabel   = @{ zwcad = 'ZWCAD'; autocad = 'AutoCAD'; adscivil = 'ADSCivil'; revit = 'Revit' }
# Revit has no panel or ribbon of ours inside it (only the MCP server + an add-in), so the window (gui.ps1) keeps CadList;
# everything else (Setup, command line, workspace, uninstall) uses CadListAll.
$script:CadListAll = @($script:CadList + 'revit')
. (Join-Path $PSScriptRoot 'revit-lib.ps1')
$script:ClientList = @('claude', 'claudecode', 'codex', 'antigravity')   # Gemini CLI dropped in v1.13: Google serves personal accounts through Antigravity
$script:ClientLabel = @{ claude = 'Claude Desktop'; claudecode = 'Claude Code'; codex = 'ChatGPT (Codex)'; antigravity = 'Antigravity (Gemini)'; gemini = 'Gemini CLI' }
# assistants that run in a terminal window: Steve AI (shortcut, STEVEAI command in CAD) opens these
$script:LaunchClients = @('claudecode', 'codex', 'antigravity')
$script:Launcher  = Join-Path $script:AppHome 'tool\app\SteveAI.ps1'
$script:CadLisp   = Join-Path $script:AppHome 'SteveAI.lsp'

$script:LogSink     = { param($m, $lvl) Write-Host $m }
$script:ConfirmSink = { param($q) (Read-Host "$q (Y/N)") -match '^(y|yes|c|co)$' }
function Write-Log([string]$m, [string]$lvl = 'info') { & $script:LogSink $m $lvl }
function Confirm-User([string]$q) { return [bool](& $script:ConfirmSink $q) }
function Get-Sha256([byte[]]$b) { $h = [Security.Cryptography.SHA256]::Create(); try { return [BitConverter]::ToString($h.ComputeHash($b)).Replace('-', '').ToLower() } finally { $h.Dispose() } }
function Invoke-UiPump { if ($script:IsGui) { [System.Windows.Forms.Application]::DoEvents() } }

function Update-PathEnv {
  $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
}
# Makes $dst a copy of $src without deleting $dst itself (a running process may have it open):
# copies new/changed files over, then removes files that are not in $src. __pycache__ is skipped.
function Sync-Folder([string]$src, [string]$dst) {
  $src = (Resolve-Path $src).Path.TrimEnd('\')
  New-Item -ItemType Directory -Force $dst | Out-Null
  $dst = (Resolve-Path $dst).Path.TrimEnd('\')
  $want = @{}
  foreach ($f in Get-ChildItem $src -Recurse -File -Force | Where-Object { $_.FullName -notmatch '\\__pycache__\\' }) {
    $rel = $f.FullName.Substring($src.Length + 1); $want[$rel.ToLower()] = $true
    $to = Join-Path $dst $rel
    New-Item -ItemType Directory -Force (Split-Path $to) | Out-Null
    Copy-Item $f.FullName $to -Force
  }
  Get-ChildItem $dst -Recurse -File -Force | Where-Object { $_.FullName -notmatch '\\__pycache__\\' -and -not $want[$_.FullName.Substring($dst.Length + 1).ToLower()] } |
    Remove-Item -Force -ErrorAction SilentlyContinue
}
function Backup-File($f) { if (Test-Path $f) { Copy-Item $f "$f.bak-$(Get-Date -Format yyyyMMdd-HHmmss)" } }
function Read-Json($f) {
  if (Test-Path $f) {
    $t = [IO.File]::ReadAllText($f)
    if ($t.Trim()) {
      try { return ($t | ConvertFrom-Json) }
      catch { throw "Không đọc được file cấu hình (JSON không hợp lệ): $f" }   # never put the file's text in the message
    }
  }
  return (New-Object PSObject)
}
function Get-Setting([string]$name, $default = $null) {
  $s = Read-Json $script:Settings
  if ($s.PSObject.Properties[$name]) { return $s.$name } else { return $default }
}
function Set-Setting([string]$name, $value) {
  New-Item -ItemType Directory -Force $script:AppHome | Out-Null
  $s = Read-Json $script:Settings; Set-Prop $s $name $value; Write-Json $script:Settings $s
}
function Write-Json($f, $obj) { [IO.File]::WriteAllText($f, ($obj | ConvertTo-Json -Depth 30), $script:Utf8) }
function Set-Prop($obj, [string]$name, $value) {
  if ($obj.PSObject.Properties[$name]) { $obj.$name = $value } else { $obj | Add-Member -NotePropertyName $name -NotePropertyValue $value }
}

# ---------- terms of use (app\dieu-khoan.txt): read and accepted once per version ----------
function Get-EulaText { return [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'dieu-khoan.txt')) }
function Get-EulaVersion { try { if ((@([IO.File]::ReadAllLines((Join-Path $PSScriptRoot 'dieu-khoan.txt')))[1]) -match ':\s*(\S+)') { return $Matches[1] } } catch {}; return '' }
function Test-Eula { $v = Get-EulaVersion; return [bool]($v -and [string](Get-Setting 'EulaVersion' '') -eq $v) }
function Set-Eula { Set-Setting 'EulaVersion' (Get-EulaVersion); Set-Setting 'EulaAt' ([DateTimeOffset]::Now.ToString('yyyy-MM-ddTHH:mm:sszzz')) }
# Installing something section 3 of the terms names (Python, an assistant's own command line tool) needs no second question
function Confirm-Install([string]$q) { if ($script:NoAsk -or (Test-Eula)) { return $true }; return (Confirm-User $q) }

# ---------- Claude Code: tools it may use without asking (server\safe-tools.json: reading, and drawing that UNDO reverts) ----------
# Written to permissions.allow of the workspace only (Steve-CAD-AI\.claude\settings.json), one exact rule per tool, only after the
# terms were accepted. Setting ToolRules = exactly the rules we added, so only those are ever removed.
function Get-SafeToolRules([string[]]$Servers) {
  $j = Read-Json (Join-Path $script:Root 'server\safe-tools.json')
  return @(foreach ($c in $Servers) {
    if (-not $j.PSObject.Properties[$c]) { continue }
    foreach ($t in @($j.$c)) {
      # second lock: whatever the list says, nothing that deletes, writes files or runs commands / code, and no wildcard
      if ($t -cmatch '^[a-z0-9_]+$' -and $t -notmatch '(^|_)(delete|remove|erase|purge|save|export|write|command|run|script|exec|batch|test)(_|$)') { "mcp__$($c)__$t" }
    }
  })
}
# $rule is already covered by one of $list (exact, whole server, wildcard, or with a parameter)
function Test-RuleListed([string]$rule, $list) {
  foreach ($x in @($list)) { $n = ([string]$x) -replace '\(.*$', ''; if ($n -and ($rule -eq $n -or $rule.StartsWith("$($n)__") -or $rule -like $n)) { return $true } }
  return $false
}
# Makes the file match: accepted + switched on + servers Claude Code is connected to. -Off: take ours out. Returns the number of our rules.
function Sync-ToolRules([switch]$Off, [string[]]$Servers = $null) {
  if ($env:STEVECAD_DRYRUN -and -not $script:TestRules) { return 0 }   # tests: never the real workspace
  $f = Join-Path $script:Workspace '.claude\settings.json'
  $mine = @(Get-Setting 'ToolRules' @() | Where-Object { $_ })
  $want = @()
  if (-not $Off -and (Test-Eula) -and (Get-Setting 'AllowTools' $true)) {
    if ($null -eq $Servers) { $Servers = @((Get-Connections).claudecode) }
    $want = @(Get-SafeToolRules $Servers)
  }
  if (-not $want -and -not $mine) { return 0 }
  try { $j = Read-Json $f } catch { Write-Log "  Không đọc được $f nên giữ nguyên file này; trợ lý sẽ hỏi từng lần." 'warn'; return 0 }
  if (-not $j) { $j = New-Object PSObject }
  if (-not $j.PSObject.Properties['permissions'] -or $null -eq $j.permissions) { Set-Prop $j 'permissions' (New-Object PSObject) }
  $pm = $j.permissions; $get = { param($n) if ($pm.PSObject.Properties[$n]) { @($pm.$n | Where-Object { $null -ne $_ }) } else { @() } }
  $allow = @(& $get 'allow'); $stop = @(& $get 'deny') + @(& $get 'ask')
  $keep = @($allow | Where-Object { -not ($_ -is [string] -and $mine -ccontains $_ -and $want -cnotcontains $_) })
  $record = @(); $add = @()
  foreach ($t in $want) {
    if ($mine -ccontains $t) { $record += $t; continue }   # added before; when the person took it out by hand it stays out
    if ((Test-RuleListed $t $stop) -or (Test-RuleListed $t $allow)) { continue }
    $add += $t; $record += $t
  }
  # a tool the person listed under deny / ask later: our rule goes
  $gone = @($record | Where-Object { Test-RuleListed $_ $stop }); $keep = @($keep | Where-Object { $gone -cnotcontains $_ }); $record = @($record | Where-Object { $gone -cnotcontains $_ })
  $new = @($keep + $add)
  if (($new -join "`n") -cne ($allow -join "`n")) {
    New-Item -ItemType Directory -Force (Split-Path $f) | Out-Null; Backup-File $f
    Set-Prop $pm 'allow' ([object[]]$new); Write-Json $f $j
  }
  Set-Setting 'ToolRules' ([object[]]$record)
  return $record.Count
}

# Runs an executable, streams its output to the log, keeps the GUI responsive. Returns the exit code.
function Invoke-Exe([string]$File, [string[]]$ArgList = @(), [switch]$Quiet) {
  $psi = New-Object Diagnostics.ProcessStartInfo
  $psi.FileName = $File
  $psi.Arguments = ($ArgList | ForEach-Object { if ($_ -match '[\s"]' -or $_ -eq '') { '"' + ($_ -replace '"', '\"') + '"' } else { $_ } }) -join ' '
  $psi.UseShellExecute = $false
  $psi.RedirectStandardOutput = $true
  $psi.RedirectStandardError = $true
  $psi.StandardOutputEncoding = $script:Utf8; $psi.StandardErrorEncoding = $script:Utf8
  $psi.EnvironmentVariables['PYTHONIOENCODING'] = 'utf-8'
  $psi.CreateNoWindow = $true
  # Windows refuses to start it ("Access is denied": a Store app's exe, antivirus, company policy) or the file is gone: an exit
  # code like any other failure, with the program named, so the caller's fallback runs and the message says what was blocked
  $p = $null; $script:LastExeOut = ''
  try { $p = [Diagnostics.Process]::Start($psi) } catch {
    $why = $(if ($_.Exception.InnerException) { $_.Exception.InnerException.Message } else { $_.Exception.Message })
    $script:LastExeOut = "Windows không cho chạy $(Split-Path $File -Leaf): $why ($File)"
    Write-Log "      $($script:LastExeOut)" $(if ($Quiet) { 'detail' } else { 'warn' })
    return -1
  }
  $o = $p.StandardOutput.ReadToEndAsync(); $e = $p.StandardError.ReadToEndAsync()
  while (-not $p.HasExited) { Start-Sleep -Milliseconds 100; Invoke-UiPump }
  $p.WaitForExit()
  $script:LastExeOut = $o.Result + "`n" + $e.Result
  if (-not $Quiet) {
    (($o.Result + "`n" + $e.Result) -split "`r?`n") | Where-Object { $_.Trim() } | ForEach-Object { Write-Log "      $_" 'detail' }
  }
  return $p.ExitCode
}
function Find-Exe([string]$name) {
  Update-PathEnv
  $c = Get-Command $name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($c) { return $c.Source }
  # just installed: the folders of the official installers, before the new PATH reaches this session
  foreach ($d in "$env:USERPROFILE\.local\bin", "$env:LOCALAPPDATA\Microsoft\WinGet\Links", "$env:LOCALAPPDATA\Programs\OpenAI\Codex\bin", "$env:LOCALAPPDATA\agy\bin") {
    $f = Join-Path $d "$name.exe"; if (Test-Path -LiteralPath $f) { return $f }
  }
  return $null
}

# ======================= detection =======================
function Get-ZwcadProgId {
  # the names only (30 ms): Get-ChildItem opens every one of the ~7000 keys of HKEY_CLASSES_ROOT (1.4 s, several times per start)
  $ids = @([Microsoft.Win32.Registry]::ClassesRoot.GetSubKeyNames() | Where-Object { $_.StartsWith('ZWCAD.Application.') } | Where-Object { $_ -match '^ZWCAD\.Application\.\d+$' })
  if ($ids) { return ($ids | Sort-Object { [int]($_ -replace '^ZWCAD\.Application\.', '') } -Descending | Select-Object -First 1) }
  if (Test-Path 'Registry::HKEY_CLASSES_ROOT\ZWCAD.Application') { return 'ZWCAD.Application' }
  return $null
}
$script:UninstallCache = $null
function Get-UninstallEntries {   # asked several times in a row by the detection: kept for 5 seconds
  if ($script:UninstallCache -and ((Get-Date) - $script:UninstallCache.t).TotalSeconds -lt 5) { return $script:UninstallCache.list }
  $script:UninstallCache = @{ t = Get-Date; list = @(Read-UninstallEntries) }
  return $script:UninstallCache.list
}
function Read-UninstallEntries {
  Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
                   'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
                   'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*' -ErrorAction SilentlyContinue
}
function Get-AutocadVersions {
  $v = Get-UninstallEntries | Where-Object { $_.DisplayName -match '^AutoCAD (20\d\d)( -|$)' } | ForEach-Object { $Matches[1] }
  return @($v | Sort-Object -Unique)
}
function Find-AdsDir([string]$ver, [string]$mustHave) {
  $cands = @()
  foreach ($b in @("$env:ProgramFiles\BZS", "${env:ProgramFiles(x86)}\BZS")) {
    if ($b -and (Test-Path $b)) {
      $cands += Get-ChildItem $b -Directory | Where-Object { $_.Name -match "ADSCivil.* $ver .*ZWCAD" } | ForEach-Object { $_.FullName }
    }
  }
  $cands += Get-UninstallEntries | Where-Object { $_.DisplayName -match 'ADSCivil' -and $_.DisplayName -match " $ver" -and $_.InstallLocation } |
    ForEach-Object { $_.InstallLocation }
  foreach ($d in $cands) { if ($d -and (Test-Path (Join-Path $d $mustHave))) { return $d.TrimEnd('\') } }
  return $null
}

# Returns @{ zwcad=@{ok;info}; autocad=...; adscivil=@{ok;info;dir2027;dir2026} }
function Get-CadStatus {
  $s = @{}
  $zw = Get-ZwcadProgId
  $s.zwcad = @{ ok = [bool]$zw; info = $(if ($zw) { $zw -replace '^ZWCAD\.Application\.?', 'ZWCAD ' } else { 'chưa cài ZWCAD' }) }
  $ac = Get-AutocadVersions
  # AutoCAD vừa cài chưa chạy lần nào thì chưa có khoá COM; nhận thêm theo danh sách gỡ cài đặt hoặc acad.exe trong thư mục Autodesk.
  $hasAc = (Test-Path 'Registry::HKEY_CLASSES_ROOT\AutoCAD.Application') -or [bool]$ac -or
    [bool](@($env:ProgramW6432, $env:ProgramFiles, ${env:ProgramFiles(x86)}) | Where-Object { $_ } | Select-Object -Unique |
      ForEach-Object { Get-ChildItem (Join-Path $_ 'Autodesk\AutoCAD *\acad.exe') -ErrorAction SilentlyContinue } | Select-Object -First 1)
  $s.autocad = @{ ok = $hasAc; info = $(if ($ac) { 'AutoCAD ' + ($ac -join ', ') } elseif ($hasAc) { 'AutoCAD' } else { 'chưa cài AutoCAD' }) }
  $d27 = Find-AdsDir '2027' 'AdsMcpServer.exe'
  $d26 = Find-AdsDir '2026' 'ZWCAD.lsp'
  $s.adscivil = @{ ok = [bool]$d27; dir2027 = $d27; dir2026 = $d26
                   info = $(if ($d27) { 'ADSCivil NW 2027' + $(if ($d26) { ' + 2026' } else { '' }) } elseif ($d26) { 'chỉ có 2026 - cần bản 2027' } else { 'chưa cài ADSCivil' }) }
  $rv = @(Get-RevitInstalls)
  $s.revit = @{ ok = [bool]$rv.Count; info = $(if ($rv.Count) { 'Revit ' + (($rv | ForEach-Object { $_.Year }) -join ', ') } else { 'chưa cài Revit' }) }
  return $s
}

# ---------- start the CAD programs ----------
function Get-CadProcess([string]$cad) {
  $n = @{ zwcad = 'ZWCAD'; adscivil = 'ZWCAD'; autocad = 'acad'; revit = 'Revit' }[$cad]
  if (-not $n) { return @() }
  return @(Get-Process $n -ErrorAction SilentlyContinue)
}
# ADSCivil runs inside ZWCAD.exe / acad.exe: a CAD process is ADSCivil when it has loaded ADSCivil modules (Ads.*).
# Reading a process's module list costs ~100 ms, so the answer is cached per process (a "no" is re-checked after 15 s,
# because ADSCivil loads its modules a few seconds after the CAD window appears).
$script:AdsProcCache = @{}
function Test-AdsProcess($p) {
  $c = $script:AdsProcCache[$p.Id]
  if ($c -and ($c.ads -or ((Get-Date) - $c.t).TotalSeconds -lt 15)) { return $c.ads }
  $ads = $false
  try { $ads = [bool](@($p.Modules) | Where-Object { $_.ModuleName -like 'Ads.*' } | Select-Object -First 1) } catch {}
  $script:AdsProcCache[$p.Id] = @{ ads = $ads; t = Get-Date }
  return $ads
}
function Test-CadRunning([string]$cad) {
  if ($cad -ne 'adscivil') { return (Get-CadProcess $cad).Count -gt 0 }
  foreach ($p in @(Get-Process ZWCAD, acad -ErrorAction SilentlyContinue)) { if (Test-AdsProcess $p) { return $true } }
  return $false
}

# ---------- every installed version of a CAD, so the user can pick one before starting it ----------
# Returns @(@{ id; label; file; args; dir; year }), newest first. Start-menu / desktop shortcuts are used
# when they exist because they carry the product's own switches (/product ACAD /language ...).
$script:LauncherCache = @{}
function Get-ShortcutTargets {
  if ($script:LauncherCache.lnk) { return $script:LauncherCache.lnk }
  $sh = New-Object -ComObject WScript.Shell
  $roots = @("$env:ProgramData\Microsoft\Windows\Start Menu\Programs", "$env:APPDATA\Microsoft\Windows\Start Menu\Programs",
             "$env:PUBLIC\Desktop", [Environment]::GetFolderPath('Desktop'))
  $out = @(foreach ($f in Get-ChildItem $roots -Recurse -Filter '*.lnk' -ErrorAction SilentlyContinue) {
    if ($f.Name -notmatch 'ZWCAD|AutoCAD|ADSCivil|Civil 3D') { continue }
    try { $s = $sh.CreateShortcut($f.FullName); @{ lnk = $f.FullName; name = $f.BaseName; target = $s.TargetPath; args = $s.Arguments } } catch {}
  })
  $script:LauncherCache.lnk = $out
  return $out
}
function Get-CadLaunchers([string]$cad, [switch]$Refresh) {
  if ($Refresh) { $script:LauncherCache = @{} }
  if ($script:LauncherCache.ContainsKey($cad)) { return $script:LauncherCache[$cad] }
  $found = [ordered]@{}
  $add = { param($file, $argList, $label, $year)
    if (-not $file -or -not (Test-Path $file -PathType Leaf)) { return }
    $id = ("$file|$argList").ToLower().Trim()
    # short: the label without the product name, for the version list under the product's title
    $short = ($label -replace "^$($script:CadLabel[$cad])\s*", '').Trim(); if (-not $short) { $short = $label }
    if (-not $found.Contains($id)) { $found[$id] = @{ id = $id; label = $label; short = $short; file = $file; args = [string]$argList; dir = (Split-Path $file); year = [int]$year } }
  }
  $lnks = Get-ShortcutTargets
  if ($cad -eq 'adscivil') {
    # ADSCivil <year>.exe in each product folder (Program Files\BZS, uninstall entries, shortcuts)
    $dirs = @()
    foreach ($b in @("$env:ProgramFiles\BZS", "${env:ProgramFiles(x86)}\BZS")) {
      if ($b -and (Test-Path $b)) { $dirs += Get-ChildItem $b -Directory | ForEach-Object { $_.FullName } }
    }
    $dirs += Get-UninstallEntries | Where-Object { $_.DisplayName -match 'ADSCivil' -and $_.InstallLocation } | ForEach-Object { $_.InstallLocation }
    $dirs += $lnks | Where-Object { $_.target -match '\\ADSCivil (20\d\d)\.exe$' } | ForEach-Object { Split-Path $_.target }
    foreach ($d in ($dirs | Where-Object { $_ } | ForEach-Object { $_.TrimEnd('\') } | Select-Object -Unique)) {
      foreach ($exe in Get-ChildItem $d -File -Filter 'ADSCivil *.exe' -ErrorAction SilentlyContinue) {
        if ($exe.Name -notmatch '^ADSCivil (20\d\d)\.exe$') { continue }
        $year = $Matches[1]
        $folder = Split-Path $d -Leaf
        $label = if ($folder -match 'ADSCivil') { ($folder -replace '\s+For\s+', ' · ') } else { "ADSCivil $year" }
        & $add $exe.FullName '' $label $year
      }
    }
  } elseif ($cad -eq 'revit') {
    foreach ($i in Get-RevitInstalls) { & $add (Join-Path $i.Dir 'Revit.exe') '' "Revit $($i.Year)" $i.Year }
  } else {
    $rx = @{ zwcad = '^ZWCAD (20\d\d)( .*)?$'; autocad = '^(AutoCAD|Civil 3D) (20\d\d)( .+)?$' }[$cad]
    $exeName = @{ zwcad = 'ZWCAD.exe'; autocad = 'acad.exe' }[$cad]
    foreach ($l in $lnks) {
      if ($l.name -notmatch $rx -or (Split-Path $l.target -Leaf) -ne $exeName) { continue }
      $year = [regex]::Match($l.name, '20\d\d').Value
      if ($l.name -match '^Civil 3D') { & $add $l.target $l.args $l.name $year; continue }   # Metric / Imperial are separate entries
      & $add $l.target $l.args ("$($script:CadLabel[$cad]) $year" + $(if ($l.name -match ' - (.+)$') { " ($($Matches[1]))" } else { '' })) $year
    }
    if (-not $found.Count) {
      # no shortcut: the COM server registered for the CAD
      $pid0 = if ($cad -eq 'zwcad') { Get-ZwcadProgId } else { 'AutoCAD.Application' }
      if ($pid0) {
        $clsid = (Get-ItemProperty "Registry::HKEY_CLASSES_ROOT\$pid0\CLSID" -ErrorAction SilentlyContinue).'(default)'
        $srv = (Get-ItemProperty "Registry::HKEY_CLASSES_ROOT\CLSID\$clsid\LocalServer32" -ErrorAction SilentlyContinue).'(default)'
        if ($srv -match '^"?([^"]+?\.exe)') { & $add $Matches[1] '' $script:CadLabel[$cad] ([regex]::Match($Matches[1], '20\d\d').Value) }
      }
      # still nothing (AutoCAD never started, no shortcut): the product folder itself
      if (-not $found.Count -and $cad -eq 'autocad') {
        foreach ($b in @($env:ProgramW6432, $env:ProgramFiles, ${env:ProgramFiles(x86)} | Where-Object { $_ } | Select-Object -Unique)) {
          foreach ($exe in Get-ChildItem (Join-Path $b 'Autodesk\AutoCAD *\acad.exe') -ErrorAction SilentlyContinue) {
            $y = [regex]::Match($exe.FullName, 'AutoCAD (20\d\d)').Groups[1].Value
            & $add $exe.FullName '' "AutoCAD $y" $y
          }
        }
      }
    }
  }
  # same label twice (e.g. one shortcut with /company ZWSOFT, one with ZWSoft): keep the first
  $seen = @{}
  $list = @($found.Values | Sort-Object @{ e = { $_.year }; Descending = $true }, @{ e = { $_.label } } |
            Where-Object { $k = $_.label.ToLower(); if ($seen[$k]) { $false } else { $seen[$k] = $true; $true } })
  $script:LauncherCache[$cad] = $list
  return $list
}
# The version to start: the one picked last time, otherwise the newest.
function Get-CadLauncher([string]$cad, [string]$Id = '') {
  $list = @(Get-CadLaunchers $cad)
  if (-not $list) { return $null }
  if (-not $Id) { $Id = [string](Get-Setting "Launch_$cad" '') }
  $hit = @($list | Where-Object { $_.id -eq $Id })
  if ($hit) { return $hit[0] } else { return $list[0] }
}
function Start-Cad([string]$cad, [string]$Id = '') {
  $l = Get-CadLauncher $cad $Id
  if (-not $l) { throw "Không tìm thấy file chạy $($script:CadLabel[$cad])." }
  if ($env:STEVECAD_DRYRUN) { Write-Log "DRYRUN Start-Cad $cad -> $($l.label)" 'ok'; return }   # self-test: no CAD is started
  try { Repair-CadAddon } catch {}
  if ($l.args) { Start-Process $l.file -ArgumentList $l.args -WorkingDirectory $l.dir } else { Start-Process $l.file -WorkingDirectory $l.dir }
  Set-Setting "Launch_$cad" $l.id
  Write-Log "Đang khởi động $($l.label)... (mất khoảng 10-30 giây)" 'ok'
}
# The CADs to start for a selection: ADSCivil already starts ZWCAD, so it replaces plain ZWCAD.
function Get-CadsToStart([string[]]$Cads) {
  $list = @($Cads | Where-Object { -not (Test-CadRunning $_) })
  if ($list -contains 'adscivil') { $list = @($list | Where-Object { $_ -ne 'zwcad' }) }
  if (($Cads -contains 'adscivil' -or $Cads -contains 'zwcad') -and (Test-CadRunning 'zwcad')) { $list = @($list | Where-Object { $_ -notin 'zwcad', 'adscivil' }) }
  return $list
}

# Codex CLI (npm / winget links / PATH). Not the exe inside the Microsoft Store package: Windows often
# answers "Access is denied" when a .cmd file starts that one.
function Find-CodexCli {
  $cx = Find-Exe 'codex'
  if (-not $cx) { $f = Join-Path $env:APPDATA 'npm\codex.cmd'; if (Test-Path -LiteralPath $f) { $cx = $f } }
  if ($cx -and (Test-Path -LiteralPath $cx)) {
    # an npm install that lost its native part ("Missing optional dependency") is present but cannot run: not usable
    if ($null -eq $script:CodexRuns) { try { & $cx --version *> $null; $script:CodexRuns = ($LASTEXITCODE -eq 0) } catch { $script:CodexRuns = $false } }
    if ($script:CodexRuns) { return $cx }
  }
  return $null
}
function Find-Codex {
  $cx = Find-CodexCli
  if (-not $cx) {
    $pkg = Get-AppxPackage OpenAI.Codex -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($pkg) { $cx = Join-Path $pkg.InstallLocation 'app\resources\codex.exe' }
  }
  if ($cx -and (Test-Path $cx)) { return $cx }
  return $null
}

# ---------- logos of the AI assistants ----------
# Taken from the installed apps (their own exe icon), like the CAD logos; Gemini CLI is only a Node.js script
# with no icon, so its official logo ships in app\logos\gemini.png (Antigravity CLI: app\logos\antigravity.png). Returns a file path (exe or png) or $null.
$script:AiIconCache = @{}
function Get-AiIconSource([string]$client) {
  if ($script:AiIconCache.ContainsKey($client)) { return $script:AiIconCache[$client] }
  $claudeApp = {
    $p = Get-AppxPackage Claude -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($p -and (Test-Path (Join-Path $p.InstallLocation 'app\Claude.exe'))) { return (Join-Path $p.InstallLocation 'app\Claude.exe') }
    $d = Join-Path $env:LOCALAPPDATA 'AnthropicClaude'
    if (Test-Path "$d\claude.exe") { return "$d\claude.exe" }
    return $null
  }
  $f = $null
  switch ($client) {
    'claude'     { $f = & $claudeApp }
    'claudecode' { $e = Find-Exe 'claude'; $f = if ($e -and $e -match '\.exe$') { $e } else { & $claudeApp } }
    'codex'      {
      $p = Get-AppxPackage OpenAI.Codex -ErrorAction SilentlyContinue | Select-Object -First 1
      # the GUI: the app's flat logo, white on a dark theme, black on a light one (the exe icon is dark grey,
      # nearly invisible on dark); elsewhere (CAD ribbon) the exe icon
      $alt = if ($script:IsGui) { if ($script:Dark) { 'altform-unplated' } else { 'altform-lightunplated' } } else { '' }
      $png = if ($p -and $alt) { Join-Path $p.InstallLocation "assets\Square44x44Logo.targetsize-96_$alt.png" }
      $f = if ($png -and (Test-Path $png)) { $png } elseif ($p -and (Test-Path (Join-Path $p.InstallLocation 'app\ChatGPT.exe'))) { Join-Path $p.InstallLocation 'app\ChatGPT.exe' } else { Find-Codex }
    }
    'gemini'     { $f = Join-Path $PSScriptRoot 'logos\gemini.png' }
    'antigravity' { $f = Join-Path $PSScriptRoot 'logos\antigravity.png' }   # agy.exe has no icon: official logo (from Google's Antigravity app)
  }
  if ($f -and -not (Test-Path $f)) { $f = $null }
  $script:AiIconCache[$client] = $f
  return $f
}
# A square bitmap of $px pixels from an exe's icon or a png, or $null.
function Get-IconBitmap([string]$file, [int]$px) {
  if (-not $file -or -not (Test-Path $file)) { return $null }
  # compiled on first use (about 0.1 s), so a start that needs no icon does not wait for it
  if (-not ('SteveCad.Icon' -as [type])) { Add-Type -Namespace SteveCad -Name Icon -ErrorAction SilentlyContinue -MemberDefinition @'
[DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern uint PrivateExtractIcons(string f, int i, int cx, int cy, IntPtr[] h, int[] id, uint n, uint flags);
[DllImport("user32.dll")] public static extern bool DestroyIcon(IntPtr h);
'@
  }
  Add-Type -AssemblyName System.Drawing
  try {
    if ($file -match '\.png$') {
      $bytes = [IO.File]::ReadAllBytes($file)   # read into memory: Image.FromFile would keep the file locked
      $src = [Drawing.Image]::FromStream((New-Object IO.MemoryStream (, $bytes)))
    } else {
      $h = New-Object IntPtr[] 1; $id = New-Object int[] 1; $ask = [Math]::Max(32, [Math]::Min(256, $px))
      if ([SteveCad.Icon]::PrivateExtractIcons($file, 0, $ask, $ask, $h, $id, 1, 0) -eq 0 -or $h[0] -eq [IntPtr]::Zero) { return $null }
      $src = ([Drawing.Icon]::FromHandle($h[0])).ToBitmap(); [void][SteveCad.Icon]::DestroyIcon($h[0])
    }
    $b = New-Object Drawing.Bitmap $px, $px
    $g = [Drawing.Graphics]::FromImage($b); $g.InterpolationMode = 'HighQualityBicubic'; $g.SmoothingMode = 'AntiAlias'; $g.PixelOffsetMode = 'HighQuality'
    $g.Clear([Drawing.Color]::Transparent); $g.DrawImage($src, 0, 0, $px, $px); $g.Dispose(); $src.Dispose()
    return $b
  } catch { return $null }
}
function Get-ClaudeDesktopConfigs {
  $list = @()
  Get-ChildItem (Join-Path $env:LOCALAPPDATA 'Packages') -Directory -Filter 'Claude_*' -ErrorAction SilentlyContinue |
    ForEach-Object { $list += Join-Path $_.FullName 'LocalCache\Roaming\Claude\claude_desktop_config.json' }
  if ((Test-Path (Join-Path $env:LOCALAPPDATA 'AnthropicClaude')) -or (Test-Path (Join-Path $env:APPDATA 'Claude'))) {
    $list += Join-Path $env:APPDATA 'Claude\claude_desktop_config.json'
  }
  return $list
}
function Get-ClientStatus {
  $s = @{}
  $s.claude     = @{ ok = (@(Get-ClaudeDesktopConfigs).Count -gt 0); hint = 'Cài Claude Desktop: claude.ai/download' }
  $s.claudecode = @{ ok = [bool](Find-Exe 'claude'); hint = 'Cài Claude Code: claude.com/claude-code' }
  $s.codex      = @{ ok = [bool](Find-Codex); hint = 'Cài Codex CLI (PowerShell: irm https://chatgpt.com/codex/install.ps1 | iex), đăng nhập ChatGPT' }
  $s.antigravity = @{ ok = [bool](Find-Exe 'agy'); hint = 'Cài Antigravity CLI (PowerShell: irm https://antigravity.google/cli/install.ps1 | iex), đăng nhập tài khoản Google' }
  $s.gemini     = @{ ok = [bool](Find-Exe 'gemini'); hint = 'Chưa có - sẽ tự cài Gemini CLI khi Connect. Cần API key của dự án Google đã bật thanh toán' }
  return $s
}

# Which of our servers each client has now: @{ codex=@('zwcad',...); ... }
function Get-Connections {
  $r = @{}
  foreach ($c in $script:ClientList) { $r[$c] = @() }
  $cfg = Join-Path $env:USERPROFILE '.codex\config.toml'
  if (Test-Path $cfg) {
    $t = [IO.File]::ReadAllText($cfg)
    $r.codex = @($script:CadListAll | Where-Object { $t -match "(?m)^\[mcp_servers\.$_\]" })
  }
  $ag = $null; try { $ag = Read-Json (Join-Path $env:USERPROFILE '.gemini\config\mcp_config.json') } catch {}
  if ($ag -and $ag.PSObject.Properties['mcpServers']) { $r.antigravity = @($script:CadListAll | Where-Object { $ag.mcpServers.PSObject.Properties[$_] }) }
  $g = Read-Json (Join-Path $env:USERPROFILE '.gemini\settings.json')
  if ($g.PSObject.Properties['mcpServers']) { $r.gemini = @($script:CadListAll | Where-Object { $g.mcpServers.PSObject.Properties[$_] }) }
  foreach ($f in Get-ClaudeDesktopConfigs) {
    try { $j = Read-Json $f } catch { continue }   # a Claude Desktop file we cannot read must not stop the whole setup
    if ($j.PSObject.Properties['mcpServers']) { $r.claude = @($r.claude + @($script:CadListAll | Where-Object { $j.mcpServers.PSObject.Properties[$_] }) | Select-Object -Unique) }
  }
  try {
    $j = Read-Json (Join-Path $env:USERPROFILE '.claude.json')
    if ($j.PSObject.Properties['mcpServers']) { $r.claudecode = @($script:CadListAll | Where-Object { $j.mcpServers.PSObject.Properties[$_] }) }
  } catch {}
  return $r
}

# ======================= servers =======================
function Find-Python([int]$Minor = 0) {
  Update-PathEnv
  $cands = @()
  $py = Find-Exe 'py'; if ($py) { $cands += , @($py, '-3') }
  $p = Get-Command python -CommandType Application -ErrorAction SilentlyContinue | Where-Object { $_.Source -notmatch 'WindowsApps' } | Select-Object -First 1
  if ($p) { $cands += , @($p.Source) }
  Get-ChildItem "$env:LOCALAPPDATA\Programs\Python\Python3*\python.exe", "$env:ProgramFiles\Python3*\python.exe" -ErrorAction SilentlyContinue |
    Sort-Object FullName -Descending | ForEach-Object { $cands += , @($_.FullName) }
  foreach ($c in $cands) {
    try {
      $pre = @($c | Select-Object -Skip 1)
      $v = & $c[0] @pre -c "import sys,struct;print('%d.%d-%d' % (sys.version_info[0], sys.version_info[1], struct.calcsize('P')*8))" 2>$null
      # -Minor (the offline wheels): only a 64-bit Python of that version; a 32-bit 3.12 cannot use win_amd64 wheels
      if ($LASTEXITCODE -eq 0 -and "$v" -match '^3\.(\d+)-(\d+)$' -and [int]$Matches[1] -ge 10 -and ($Minor -eq 0 -or ([int]$Matches[1] -eq $Minor -and $Matches[2] -eq '64'))) { return , $c }
    } catch {}
  }
  return $null
}

function Install-PythonEnv {
  $mark = Join-Path $script:AppHome 'venv\.ok'
  $req = Join-Path $script:Root 'server\requirements.txt'
  $want = [IO.File]::ReadAllText($req).Trim()
  if ((Test-Path $script:VenvPy) -and (Test-Path $mark) -and ([IO.File]::ReadAllText($mark).Trim() -eq $want)) { return }
  # offline\ (put in the Setup by build-exe.ps1): the wheels of every library for Python 3.12 (64-bit) and the official
  # 3.12 installer. With them nothing is downloaded: the slowest part of a first install, and the one a firewall breaks.
  $wheels = Join-Path $script:Root 'offline\wheels'
  $haveWheels = (Test-Path $wheels) -and @(Get-ChildItem $wheels -Filter '*.whl').Count -gt 0
  $venv = Join-Path $script:AppHome 'venv'
  # a venv left by an earlier (failed) install: keep it only when its Python runs; with the wheels it must be 3.12 64-bit,
  # else it is made again from the 3.12 that Setup brings (a venv that cannot be removed is kept and updated online)
  if (Test-Path $script:VenvPy) {
    $vv = ''; try { $vv = "$(& $script:VenvPy -c "import sys,struct;print('%d.%d-%d' % (sys.version_info[0], sys.version_info[1], struct.calcsize('P')*8))" 2>$null)" } catch {}
    if (-not $vv -or ($haveWheels -and $vv -ne '3.12-64')) {
      # rename first: a venv in use (a running MCP server) cannot be renamed and stays whole; a half-deleted one would not
      $old = "$venv.old-$([Guid]::NewGuid().ToString('N').Substring(0, 8))"
      try {
        Rename-Item $venv (Split-Path $old -Leaf) -ErrorAction Stop
        Write-Log "  Môi trường Python cũ không dùng được ($(if ($vv) { $vv } else { 'hỏng' })): tạo lại."
        Remove-Item $old -Recurse -Force -ErrorAction SilentlyContinue
      } catch { Write-Log "  Môi trường Python cũ đang được dùng: giữ lại và cập nhật." 'detail' }
    }
  }
  if (-not (Test-Path $script:VenvPy)) {
    $py = $null
    if ($haveWheels) {
      $py = Find-Python 12
      if (-not $py) { [void](Install-BundledPython); $py = Find-Python 12 }
    }
    if (-not $py) { $py = Find-Python }
    if (-not $py) {
      Write-Log "  Máy chưa có Python 3.10+ (cần cho ZWCAD/AutoCAD)." 'warn'
      if (-not (Confirm-Install "Cài Python 3.12 (miễn phí) ngay bây giờ?")) { throw "Cần Python để chạy MCP cho ZWCAD/AutoCAD." }
      Write-Log "  Đang cài Python 3.12..."
      if (Find-Exe 'winget') {
        Invoke-Exe (Find-Exe 'winget') @('install', '--id', 'Python.Python.3.12', '-e', '--scope', 'user', '--accept-source-agreements', '--accept-package-agreements') | Out-Null
        $py = Find-Python
      }
      # no winget (Windows 10 LTSC / Server, App Installer removed...) or winget failed: the official installer from python.org
      if (-not $py -and (Install-PythonFromWeb)) { $py = Find-Python }
      if (-not $py) { throw "Không cài được Python tự động. Cài Python 3.12 từ python.org (hoặc dùng bộ cài Full) rồi bấm Connect lại." }
    }
    Write-Log "  Python: $($py -join ' ')"
    Write-Log "  Tạo môi trường Python riêng..."
    $pre = @($py | Select-Object -Skip 1)
    if ((Invoke-Exe $py[0] ($pre + @('-m', 'venv', $venv)) -Quiet) -ne 0) { throw "Tạo môi trường Python thất bại: $(Get-ExeReason)" }
  } else { Write-Log "  Cập nhật thư viện Python..." }
  Write-Log "  Cài thư viện Python..."
  $done = $false
  if ($haveWheels) {
    # --no-index: only the wheels in the Setup. Another Python version (no matching wheel) fails here and falls back to the Internet.
    $done = ((Invoke-Exe $script:VenvPy @('-m', 'pip', 'install', '-q', '--disable-pip-version-check', '--no-compile', '--no-index', '--find-links', $wheels, '-r', $req) -Quiet) -eq 0)
    if (-not $done) { Save-PipLog 'offline'; Write-Log "  Thư viện cài sẵn không dùng được ($(Get-ExeReason)), tải từ Internet..." 'warn' }
  }
  if (-not $done -and (Invoke-Exe $script:VenvPy @('-m', 'pip', 'install', '-q', '--disable-pip-version-check', '--no-compile', '-r', $req) -Quiet) -ne 0) {
    Save-PipLog 'online'
    throw "Cài thư viện Python thất bại: $(Get-ExeReason). Máy cần Internet (hoặc dùng bộ cài Full). Chi tiết: $(Join-Path $script:AppHome 'pip.log')"
  }
  Invoke-Compile
  [IO.File]::WriteAllText($mark, $want, $script:Utf8)
  # the offline copies are not needed any more (the next Setup brings them again)
  if ($done) { Remove-Item (Join-Path $script:Root 'offline') -Recurse -Force -ErrorAction SilentlyContinue }
}
# the line of the last program's output that says why it failed (pip: "ERROR: ..."), short enough for a message box
function Get-ExeReason {
  $l = @(([string]$script:LastExeOut) -split "`r?`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ })
  $r = @($l | Where-Object { $_ -match '^(ERROR|error):' } | Select-Object -Last 1)
  if (-not $r) { $r = @($l | Select-Object -Last 1) }
  $t = $(if ($r) { ($r[0] -replace '^(ERROR|error):\s*', '') } else { 'không rõ lý do' })
  if ($t.Length -gt 160) { $t = $t.Substring(0, 157) + '…' }
  return $t
}
# the whole pip output, for support (the Setup window shows only one line)
function Save-PipLog([string]$what) {
  try { [IO.File]::AppendAllText((Join-Path $script:AppHome 'pip.log'), "== $((Get-Date).ToString('yyyy-MM-dd HH:mm:ss')) pip $what`n$($script:LastExeOut)`n", $script:Utf8) } catch {}
}
# .pyc for the installed libraries on every processor core (pip --no-compile skipped them): 2-15 s instead of ~45 s,
# and the first start of the MCP server stays fast. A failure only makes that first start slower.
function Invoke-Compile {
  $sp = Join-Path $script:AppHome 'venv\Lib\site-packages'
  if (Test-Path $sp) { [void](Invoke-Exe $script:VenvPy @('-m', 'compileall', '-q', '-j', '0', $sp) -Quiet) }
}
# The official Python 3.12 installer that Setup carries (offline\python-*.exe): only used after its signature is checked
# (Python Software Foundation, valid). Per-user, no admin, not added to PATH, no launcher.
function Install-BundledPython {
  $exe = @(Get-ChildItem (Join-Path $script:Root 'offline') -Filter 'python-3.12*-amd64.exe' -ErrorAction SilentlyContinue | Select-Object -First 1)
  if (-not $exe) { return $false }
  return (Install-PythonExe $exe[0].FullName 'bộ cài có sẵn')
}
# Machines without winget: the same official installer, downloaded from python.org over HTTPS, same signature check.
function Install-PythonFromWeb {
  $dst = Join-Path $env:TEMP "steveai-python-3.12.10-amd64-$PID.exe"
  try {
    Write-Log "  Máy không có winget: tải Python 3.12 từ python.org (khoảng 25 MB)..."
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    (New-Object Net.WebClient).DownloadFile('https://www.python.org/ftp/python/3.12.10/python-3.12.10-amd64.exe', $dst)
    return (Install-PythonExe $dst 'tải từ python.org')
  } catch { Write-Log "  Tải Python từ python.org thất bại: $($_.Exception.Message)" 'warn'; return $false }
  finally { Remove-Item $dst -Force -ErrorAction SilentlyContinue }
}
function Install-PythonExe([string]$file, [string]$from) {
  $sig = Get-AuthenticodeSignature $file
  $psf = $sig.SignerCertificate -and $sig.SignerCertificate.Subject -match 'O=Python Software Foundation'
  if ($sig.Status -ne 'Valid' -or -not $psf) {
    # old PCs without updated root certificates cannot finish the chain (UnknownError / NotTrusted): the exact file that
    # build-exe.ps1 pinned (python.org 3.12.10 amd64) is still accepted; anything else is refused
    $sha = (Get-FileHash $file -Algorithm SHA256).Hash.ToLower()
    if ($sha -ne '67b5635e80ea51072b87941312d00ec8927c4db9ba18938f7ad2d27b328b95fb') { Write-Log "  Bộ cài Python ($from) không qua kiểm tra chữ ký: bỏ qua." 'warn'; return $false }
    Write-Log "  Chữ ký bộ cài Python chưa xác minh được trên máy này ($($sig.Status)), nhưng đúng mã SHA-256 của bản python.org: dùng." 'detail'
  }
  Write-Log "  Đang cài Python 3.12 ($from, khoảng 1 phút)..."
  $rc = Invoke-Exe $file @('/quiet', 'InstallAllUsers=0', 'PrependPath=0', 'Include_launcher=0', 'Include_test=0', 'Include_doc=0', 'Include_tcltk=0', 'Include_pip=1', 'Shortcuts=0', 'AssociateFiles=0') -Quiet
  return ($rc -eq 0)
}

# Copies the Steve CAD MCP server (server\ of this tool) to %LOCALAPPDATA%\SteveCADConnect\server.
function Install-Server {
  # one try per run: after a failure the next CAD of the same Connect / Setup gets the same error at once (no second download)
  if ($script:ServerError) { throw $script:ServerError }
  try { Install-PythonEnv } catch { $script:ServerError = $_.Exception.Message; throw }
  $src = Join-Path $script:Root 'server'
  if ((Resolve-Path $src).Path.TrimEnd('\') -ne $script:ServerDir) {
    # running MCP servers keep this folder open: update in place, never delete the folder
    Sync-Folder $src $script:ServerDir
    Get-ChildItem $script:ServerDir -Recurse -Directory -Filter '__pycache__' | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
  }
  # Kiểm tra KCS: a separate package that the release build adds (not in the public repository); server\panel.py finds it here
  $kcs = Join-Path $script:Root 'kcs'
  if ((Test-Path (Join-Path $kcs 'stevekcs\api.py')) -and (Resolve-Path $kcs).Path.TrimEnd('\') -ne (Join-Path $script:AppHome 'kcs')) {
    Sync-Folder $kcs (Join-Path $script:AppHome 'kcs')
  }
  Write-Log "  Steve CAD MCP server sẵn sàng."
}

function Test-ServerInstalled { return (Test-Path $script:VenvPy) -and (Test-Path (Join-Path $script:ServerDir 'run.py')) }

# @{ command; args; cwd } for one of our MCP servers
function Get-ServerSpec([string]$cad) {
  if ($cad -eq 'adscivil') {
    $d = Find-AdsDir '2027' 'AdsMcpServer.exe'
    if (-not $d) { throw "Không thấy ADSCivil NW 2027 (AdsMcpServer.exe)." }
    return @{ command = (Join-Path $d 'AdsMcpServer.exe'); args = @(); cwd = $d }
  }
  $a = @((Join-Path $script:ServerDir 'run.py'), '--cad', $cad)
  if ($cad -eq 'zwcad') { $pid0 = Get-ZwcadProgId; if ($pid0) { $a += @('--progid', $pid0) } }
  if (Get-Setting 'AllowScript' $false) { $a += '--allow-script' }
  return @{ command = $script:VenvPy; args = $a; cwd = $script:ServerDir }
}

# ======================= clients =======================
function Add-ToCodex([string]$name, $spec) {
  $cx = Find-Codex; if (-not $cx) { throw "Không thấy Codex." }
  $cfg = Join-Path $env:USERPROFILE '.codex\config.toml'
  Backup-File $cfg
  Invoke-Exe $cx @('mcp', 'remove', $name) -Quiet | Out-Null
  if ((Invoke-Exe $cx (@('mcp', 'add', $name, '--', $spec.command) + $spec.args) -Quiet) -ne 0) { throw "codex mcp add $name thất bại: $(Get-ExeReason)" }
  # the Codex desktop app needs cwd, otherwise: "The directory name is invalid (os error 267)"
  $text = [IO.File]::ReadAllText($cfg)
  $rx = "(?m)^(\[mcp_servers\.$name\]\r?\n(?:(?!\[)[^\r\n]*\r?\n)*?command\s*=\s*[^\r\n]*\r?\n)"
  if ($text -notmatch "(?ms)^\[mcp_servers\.$name\][^\[]*?^cwd\s*=") {
    $text = [regex]::Replace($text, $rx, { param($m) $m.Value + "cwd = '$($spec.cwd)'`nstartup_timeout_sec = 60`n" }, 1)
    [IO.File]::WriteAllText($cfg, $text, $script:Utf8)
  }
}
function Remove-FromCodex([string]$name) {
  $cx = Find-Codex; if (-not $cx) { return }
  Backup-File (Join-Path $env:USERPROFILE '.codex\config.toml')
  Invoke-Exe $cx @('mcp', 'remove', $name) -Quiet | Out-Null
}

# Antigravity CLI (agy, Google's successor of Gemini CLI for personal accounts): its own "agy mcp add" writes
# ~\.gemini\config\mcp_config.json. The Steve AI folder is marked trusted, so the first start does not ask.
function Add-ToAntigravity([string]$name, $spec) {
  $ag = Find-Exe 'agy'; if (-not $ag) { throw "Không thấy Antigravity CLI (agy)." }
  Backup-File (Join-Path $env:USERPROFILE '.gemini\config\mcp_config.json')
  Invoke-Exe $ag @('mcp', 'remove', $name) -Quiet | Out-Null
  if ((Invoke-Exe $ag (@('mcp', 'add', $name, '--', $spec.command) + $spec.args) -Quiet) -ne 0) { throw "agy mcp add $name thất bại: $(Get-ExeReason)" }
  Set-AgyTrust
}
function Remove-FromAntigravity([string]$name) {
  $ag = Find-Exe 'agy'; if (-not $ag) { return }
  Backup-File (Join-Path $env:USERPROFILE '.gemini\config\mcp_config.json')
  Invoke-Exe $ag @('mcp', 'remove', $name) -Quiet | Out-Null
}
function Set-AgyTrust {
  if ($env:STEVECAD_DRYRUN) { return }
  $f = Join-Path $env:USERPROFILE '.gemini\antigravity-cli\settings.json'
  New-Item -ItemType Directory -Force (Split-Path $f) | Out-Null
  $j = Read-Json $f; if (-not $j) { $j = [pscustomobject]@{} }
  $list = @(); if ($j.PSObject.Properties['trustedWorkspaces']) { $list = @($j.trustedWorkspaces) }
  if ($list -contains $script:Workspace) { return }
  Backup-File $f
  Set-Prop $j 'trustedWorkspaces' @(@($list) + $script:Workspace)
  [IO.File]::WriteAllText($f, ($j | ConvertTo-Json -Depth 20), $script:Utf8)
}

function Add-ToGemini([string]$name, $spec) {
  $gdir = Join-Path $env:USERPROFILE '.gemini'
  New-Item -ItemType Directory -Force $gdir | Out-Null
  $sf = Join-Path $gdir 'settings.json'
  Backup-File $sf
  $s = Read-Json $sf
  if (-not $s.PSObject.Properties['mcpServers']) { Set-Prop $s 'mcpServers' (New-Object PSObject) }
  Set-Prop $s.mcpServers $name ([pscustomobject]@{ command = $spec.command; args = @($spec.args); cwd = $spec.cwd; timeout = 600000; trust = $false })
  if (-not $s.PSObject.Properties['security']) { Set-Prop $s 'security' (New-Object PSObject) }
  if (-not $s.security.PSObject.Properties['auth']) { Set-Prop $s.security 'auth' (New-Object PSObject) }
  Set-Prop $s.security.auth 'selectedType' 'gemini-api-key'
  Write-Json $sf $s
  # Gemini disables MCP servers in untrusted folders
  $tf = Join-Path $gdir 'trustedFolders.json'
  $t = Read-Json $tf
  Set-Prop $t $script:Workspace 'TRUST_FOLDER'
  Write-Json $tf $t
}
function Remove-FromGemini([string]$name) {
  $sf = Join-Path $env:USERPROFILE '.gemini\settings.json'
  $s = Read-Json $sf
  if ($s.PSObject.Properties['mcpServers'] -and $s.mcpServers.PSObject.Properties[$name]) {
    Backup-File $sf; $s.mcpServers.PSObject.Properties.Remove($name); Write-Json $sf $s
  }
}

function Add-ToClaudeDesktop([string]$name, $spec) {
  foreach ($cf in Get-ClaudeDesktopConfigs) {
    New-Item -ItemType Directory -Force (Split-Path $cf) | Out-Null
    Backup-File $cf
    $s = Read-Json $cf
    if (-not $s.PSObject.Properties['mcpServers']) { Set-Prop $s 'mcpServers' (New-Object PSObject) }
    Set-Prop $s.mcpServers $name ([pscustomobject]@{ command = $spec.command; args = @($spec.args) })
    Write-Json $cf $s
  }
}
function Remove-FromClaudeDesktop([string]$name, [string[]]$files = @(Get-ClaudeDesktopConfigs)) {
  foreach ($cf in $files) {
    if (-not (Test-Path $cf)) { continue }
    $s = Read-Json $cf
    if ($s.PSObject.Properties['mcpServers'] -and $s.mcpServers.PSObject.Properties[$name]) {
      Backup-File $cf; $s.mcpServers.PSObject.Properties.Remove($name); Write-Json $cf $s
    }
  }
}

function Add-ToClaudeCode([string]$name, $spec) {
  $cl = Find-Exe 'claude'; if (-not $cl) { throw "Không thấy Claude Code." }
  Invoke-Exe $cl @('mcp', 'remove', '-s', 'user', $name) -Quiet | Out-Null
  if ((Invoke-Exe $cl (@('mcp', 'add', '-s', 'user', $name, '--', $spec.command) + $spec.args) -Quiet) -ne 0) { throw "claude mcp add $name thất bại: $(Get-ExeReason)" }
}
function Remove-FromClaudeCode([string]$name) {
  $cl = Find-Exe 'claude'; if (-not $cl) { return }
  Invoke-Exe $cl @('mcp', 'remove', '-s', 'user', $name) -Quiet | Out-Null
}

# official packages only: winget (checks the publisher's SHA-256), else Anthropic's own installer. No admin rights.
function Install-WithWinget([string]$id) {
  $wg = Find-Exe 'winget'; if (-not $wg) { return $false }
  Invoke-Exe $wg @('install', '--id', $id, '-e', '--source', 'winget', '--silent', '--disable-interactivity', '--accept-source-agreements', '--accept-package-agreements') | Out-Null
  return $true
}
function Install-ClaudeCode {
  if (Find-Exe 'claude') { return }
  Write-Log '  Đang cài Claude Code (từ kho chính thức của Microsoft winget, khoảng 1-3 phút)...'
  [void](Install-WithWinget 'Anthropic.ClaudeCode')
  if (-not (Find-Exe 'claude')) {
    Write-Log '  Thử bộ cài chính thức của Anthropic (claude.ai/install.ps1)...'
    Invoke-Exe (Join-Path $PSHOME 'powershell.exe') @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-Command', '[Net.ServicePointManager]::SecurityProtocol = 3072; Invoke-RestMethod https://claude.ai/install.ps1 | Invoke-Expression') | Out-Null
  }
  if (-not (Find-Exe 'claude')) { throw 'Chưa cài được Claude Code (kiểm tra Internet, phần mềm diệt virus). Tải tại claude.com/claude-code rồi mở lại công cụ.' }
  Write-Log '  Đã cài Claude Code.' 'ok'
}
# $false only when Claude Code itself says nobody is signed in; anything unclear (old version, no answer in time) counts as signed in
function Test-ClaudeSignedIn([string]$exe) {
  if ($env:ANTHROPIC_API_KEY -or $env:ANTHROPIC_AUTH_TOKEN -or $env:CLAUDE_CODE_OAUTH_TOKEN) { return $true }
  $p = $null
  try {
    $psi = New-Object Diagnostics.ProcessStartInfo $exe, 'auth status'
    $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
    $psi.RedirectStandardInput = $true; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
    $p = [Diagnostics.Process]::Start($psi); $p.StandardInput.Close()
    $o = $p.StandardOutput.ReadToEndAsync(); $null = $p.StandardError.ReadToEndAsync()
    if (-not $p.WaitForExit(10000)) { $p.Kill(); return $true }
    if (-not $o.Wait(2000)) { return $true }
    return -not ($o.Result -match '"loggedIn"\s*:\s*false')
  } catch { return $true } finally { if ($p) { $p.Dispose() } }
}
# Chrome when this PC has it, else the default browser
function Open-InChrome([string]$url) {
  $chrome = foreach ($h in 'HKCU:', 'HKLM:') { (Get-ItemProperty "$h\Software\Microsoft\Windows\CurrentVersion\App Paths\chrome.exe" -ErrorAction SilentlyContinue).'(default)' }
  $chrome = @($chrome | Where-Object { $_ -and (Test-Path -LiteralPath $_) })[0]
  if ($chrome) { Start-Process $chrome -ArgumentList $url } else { Start-Process $url }
}
# Claude Code starts and nobody is signed in: open the sign-up page, once per PC. Returns $true when it was opened. Never stops the start.
function Open-ClaudeSignup([string]$exe) {
  try {
    if ((Get-Setting 'ClaudeSignupDone' $false) -or -not $exe) { return $false }
    $in = Test-ClaudeSignedIn $exe
    if (-not $in) { Open-InChrome $script:ClaudeSignupUrl }
    Set-Setting 'ClaudeSignupDone' $true   # signed in already: no need to ask again at every start
    return (-not $in)
  } catch { return $false }
}
# npm.cmd (not npm.ps1, which "running scripts is disabled" blocks); installs Node.js LTS when missing
function Get-NpmCmd {
  if (-not (Find-Exe 'npm.cmd')) {
    $wg = Find-Exe 'winget'; if (-not $wg) { throw "Không có winget. Cài Node.js LTS từ nodejs.org rồi thử lại." }
    Write-Log "  Đang cài Node.js..."
    Invoke-Exe $wg @('install', '--id', 'OpenJS.NodeJS.LTS', '-e', '--accept-source-agreements', '--accept-package-agreements') | Out-Null
  }
  $npm = Find-Exe 'npm.cmd'; if (-not $npm) { throw "Cài Node.js chưa xong. Đóng công cụ, mở lại rồi thử." }
  return $npm
}
function Install-CodexCli {
  if (Find-CodexCli) { return }
  # winget's OpenAI.Codex is only the desktop app (Store package): its codex.exe cannot be started from a
  # command window ("Access is denied"). The command-line Codex: OpenAI's own installer (signed script, checks the
  # SHA-256 of what it downloads, needs no winget or Node.js), else npm.
  $store = Find-Codex
  try {
    if (-not (Confirm-Install "Máy chưa có Codex CLI (bản trong app Codex không chạy được từ cửa sổ lệnh). Cài Codex CLI ngay bây giờ?")) { throw "Bỏ qua Codex CLI." }
    Write-Log '  Đang cài ChatGPT Codex CLI (bộ cài chính thức của OpenAI, khoảng 1-3 phút)...'
    Invoke-Exe (Join-Path $PSHOME 'powershell.exe') @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-Command', "`$env:CODEX_NON_INTERACTIVE = '1'; [Net.ServicePointManager]::SecurityProtocol = 3072; Invoke-RestMethod https://chatgpt.com/codex/install.ps1 | Invoke-Expression") | Out-Null
    $script:CodexRuns = $null   # re-test the freshly installed one
    if (-not (Find-CodexCli)) {
      Write-Log '  Thử cài qua npm...'
      $npm = Get-NpmCmd
      Invoke-Exe $npm @('install', '-g', '@openai/codex') | Out-Null
      $script:CodexRuns = $null
    }
    if (-not (Find-CodexCli)) { throw 'Cài Codex CLI chưa xong (kiểm tra Internet, phần mềm diệt virus). Mở PowerShell gõ: irm https://chatgpt.com/codex/install.ps1 | iex' }
  } catch {
    if (-not $store) { throw }
    Write-Log "  $($_.Exception.Message) Tạm dùng Codex trong app; nếu cửa sổ AI báo 'Access is denied', mở PowerShell gõ: irm https://chatgpt.com/codex/install.ps1 | iex" 'warn'
    return
  }
  Write-Log '  Đã cài ChatGPT Codex CLI.' 'ok'
}
# Google's own installer: downloads agy.exe, checks its SHA-512, puts it in %LOCALAPPDATA%\agy\bin. No admin, no Node.js.
function Install-Antigravity {
  if (Find-Exe 'agy') { return }
  if (-not (Confirm-Install "Máy chưa có Antigravity CLI. Cài ngay bây giờ (bộ cài chính thức của Google)?")) { throw "Bỏ qua Antigravity." }
  Write-Log '  Đang cài Antigravity CLI (bộ cài chính thức của Google, khoảng 1 phút)...'
  Invoke-Exe (Join-Path $PSHOME 'powershell.exe') @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-Command', '[Net.ServicePointManager]::SecurityProtocol = 3072; Invoke-RestMethod https://antigravity.google/cli/install.ps1 | Invoke-Expression') | Out-Null
  if (-not (Find-Exe 'agy')) { throw 'Chưa cài được Antigravity CLI (kiểm tra Internet, phần mềm diệt virus). Mở PowerShell gõ: irm https://antigravity.google/cli/install.ps1 | iex' }
  Write-Log '  Đã cài Antigravity CLI.' 'ok'
}
function Install-GeminiCli {
  if (Find-Exe 'gemini') { return }
  if (-not (Confirm-Install "Máy chưa có Gemini CLI. Cài Gemini CLI (và Node.js nếu thiếu) ngay bây giờ?")) { throw "Bỏ qua Gemini." }
  $npm = Get-NpmCmd
  Write-Log "  Đang cài Gemini CLI..."
  Invoke-Exe $npm @('install', '-g', '@google/gemini-cli') | Out-Null
  if (-not (Find-Exe 'gemini')) { throw "Cài Gemini CLI chưa xong. Đóng công cụ, mở lại rồi thử." }
}

function Save-GeminiKey([string]$key) {
  if (-not $key -or -not $key.Trim()) { return }
  New-Item -ItemType Directory -Force $script:Workspace | Out-Null
  [IO.File]::WriteAllText((Join-Path $script:Workspace '.env'), "GEMINI_API_KEY=$($key.Trim())`r`n", $script:Utf8)
  Write-Log "  Đã lưu Gemini API key vào $script:Workspace\.env"
}
function Test-GeminiKey { return ((Test-Path (Join-Path $script:Workspace '.env')) -or [bool]$env:GEMINI_API_KEY) }

# ======================= workspace (instructions for the AI) =======================
function Update-Workspace {
  New-Item -ItemType Directory -Force $script:Workspace | Out-Null
  $conn = Get-Connections
  $cads = @($script:ClientList | ForEach-Object { $conn[$_] } | Select-Object -Unique)
  $txt = [IO.File]::ReadAllText((Join-Path $script:Root 'templates\AGENTS.base.md'))
  foreach ($c in $script:CadListAll) {
    if ($cads -contains $c) { $txt += "`r`n" + [IO.File]::ReadAllText((Join-Path $script:Root "CAD\$($script:CadLabel[$c])\AGENTS.part.md")) }
  }
  foreach ($n in 'AGENTS.md', 'GEMINI.md', 'CLAUDE.md') { [IO.File]::WriteAllText((Join-Path $script:Workspace $n), $txt, $script:Utf8) }
  # skills (server\skills\<name>\SKILL.md): native Claude Code skills in the workspace; other AIs read them via get_skill
  $sk = Join-Path $script:Root 'server\skills'
  if (Test-Path $sk) {
    $dst = Join-Path $script:Workspace '.claude\skills'
    New-Item -ItemType Directory -Force $dst | Out-Null
    Get-ChildItem $sk -Directory | ForEach-Object { Copy-Item $_.FullName $dst -Recurse -Force }
  }
  # v1.13 dropped Gemini CLI: its old launcher would only show a key message
  Remove-Item (Join-Path $script:Workspace 'Mo Gemini.cmd') -Force -ErrorAction SilentlyContinue
}

# ======================= Steve AI inside ZWCAD / AutoCAD =======================
. (Join-Path $PSScriptRoot 'cadmenu.ps1')   # ribbon tab "Steve AI" (SteveAI.cuix)
function ConvertTo-Ascii([string]$s) {
  $s = $s -replace 'đ', 'd' -replace 'Đ', 'D'
  $n = $s.Normalize([Text.NormalizationForm]::FormD)
  $sb = New-Object Text.StringBuilder
  foreach ($ch in $n.ToCharArray()) {
    if ([Globalization.CharUnicodeInfo]::GetUnicodeCategory($ch) -ne 'NonSpacingMark' -and [int]$ch -lt 128) { [void]$sb.Append($ch) }
  }
  return $sb.ToString()
}

# skills shipped in server\skills\<name>\SKILL.md: @(@{ name; description })
# ribbon groups by type of work, in this order; a skill says its own in SKILL.md (group:), anything else is the user's own
$script:SkillGroups = 'Bản vẽ', 'Khối lượng', 'Mô hình 3D / BIM', 'Kiểm tra KCS', 'Chuyển đổi', 'Skill của tôi'
function Get-SkillList {
  $out = @()
  $sk = @((Join-Path $script:Root 'server\skills'), (Join-Path $script:Workspace 'skills'))   # built-in, then the user's own
  foreach ($d in (Get-ChildItem $sk -Directory -ErrorAction SilentlyContinue)) {
    $f = Join-Path $d.FullName 'SKILL.md'; if (-not (Test-Path $f)) { continue }
    $t = [IO.File]::ReadAllText($f)
    $name = $d.Name; $desc = ''; $title = ''; $group = $script:SkillGroups[-1]
    if ($t -match '(?m)^group:\s*(.+)$' -and $script:SkillGroups -contains $Matches[1].Trim()) { $group = $Matches[1].Trim() }
    if ($t -match '(?m)^title:\s*(.+)$') { $title = $Matches[1].Trim() }
    if ($t -match '(?m)^name:\s*(.+)$') { $name = $Matches[1].Trim() }
    if ($t -match '(?m)^description:\s*(.+)$') { $desc = $Matches[1].Trim() }
    if ($name -notmatch '^[\w\-]+$' -or @($out | Where-Object { $_.name -eq $name }).Count) { continue }
    if (-not $title) { $title = ($name -replace '-', ' '); $title = $title.Substring(0, 1).ToUpper() + $title.Substring(1) }
    $order = 50; if ($t -match '(?m)^order:\s*(\d+)\s*$') { $order = [int]$Matches[1] }   # place on the ribbon; else by name
    # "ribbon: no": not finished yet, or a button does the same: the typed command stays, no button and not in the chat's menu
    $out += @{ name = $name; title = $title; description = $desc; group = $group; order = $order; hide = [bool]($t -match '(?m)^ribbon:\s*no\s*$') }
  }
  return @($out | Sort-Object { $_.order }, { $_.name })
}

# Startup Suite keys (Dialogs\Appload\Startup) of every profile of the given CAD
function Get-StartupKeys([string]$cad) {
  $pat = @{ zwcad = 'HKCU:\Software\ZWSOFT\ZWCAD\*\*\Profiles\*'; autocad = 'HKCU:\Software\Autodesk\AutoCAD\R*\ACAD-*\Profiles\*' }[$cad]
  if (-not $pat) { return @() }
  return @(Get-Item $pat -ErrorAction SilentlyContinue | ForEach-Object { Join-Path $_.PSPath 'Dialogs\Appload\Startup' })
}
function Get-StartupList([string]$key) {
  $p = Get-ItemProperty $key -ErrorAction SilentlyContinue
  $n = 0; if ($p -and $p.PSObject.Properties['NumStartup']) { $n = [int]$p.NumStartup }
  return @(for ($i = 1; $i -le $n; $i++) { $v = $p."$($i)Startup"; if ($v) { $v } })
}
function Set-StartupList([string]$key, [string[]]$items) {
  if ($env:STEVECAD_DRYRUN) { return }   # tests never touch the CAD settings of this PC
  if (-not (Test-Path $key)) { New-Item $key -Force | Out-Null }
  $old = Get-ItemProperty $key
  foreach ($pr in $old.PSObject.Properties) { if ($pr.Name -match '^\d+Startup$') { Remove-ItemProperty $key $pr.Name } }
  for ($i = 0; $i -lt $items.Count; $i++) { Set-ItemProperty $key "$($i + 1)Startup" $items[$i] }
  Set-ItemProperty $key 'NumStartup' "$($items.Count)"
}

# AutoLISP files are written without accents, but the Windows account can have them (C:\Users\Nguyễn Văn An): such a folder goes in
# by its short name (NGUYNV~1), which every CAD opens. Without a short name: the path as it is, in the code page of this PC.
function Get-LispPath([string]$p) {
  if ($p -notmatch '[^\x00-\x7F]') { return $p }
  $q = $p; $rest = ''
  while ($q -and -not (Test-Path -LiteralPath $q)) { $rest = '\' + (Split-Path $q -Leaf) + $rest; $q = Split-Path $q }
  if (-not $q) { return $p }
  try { $fso = New-Object -ComObject Scripting.FileSystemObject; $i = $(if (Test-Path -LiteralPath $q -PathType Container) { $fso.GetFolder($q) } else { $fso.GetFile($q) }); return $i.ShortPath + $rest } catch { return $p }
}
function Write-LispFile([string]$file, [string]$text) {
  foreach ($d in $script:AppHome, $env:APPDATA) {
    $a = Get-LispPath $d; if ($a -eq $d) { continue }
    $text = $text.Replace(($d -replace '\\', '/'), ($a -replace '\\', '/')).Replace($d.Replace('\', '\\'), $a.Replace('\', '\\'))
  }
  [IO.File]::WriteAllText($file, $text, $(if ($text -match '[^\x00-\x7F]') { [Text.Encoding]::Default } else { [Text.Encoding]::ASCII }))
}
# Writes SteveAI.lsp (STEVEAI, STEVEAI-SKILL, AI, AI-<SKILL> commands).
function Write-CadLisp {
  $skills = @(Get-SkillList)
  $q = { param($s) '"' + ((ConvertTo-Ascii $s) -replace '\\', '\\' -replace '"', '\"') + '"' }
  $list = ($skills | ForEach-Object {
    $d = $_.description; if ($d.Length -gt 70) { $d = $d.Substring(0, 67).TrimEnd() + '...' }
    '(' + (& $q $_.name) + ' ' + (& $q $d) + ')' }) -join ' '
  $cmds = ($skills | ForEach-Object {
    $c = 'AI-' + ((ConvertTo-Ascii $_.name).ToUpper() -replace '[^A-Z0-9\-]', '-')
    "(defun c:$c () (steveai-run nil $(& $q $_.name)))" }) -join "`r`n"
  $t = [IO.File]::ReadAllText((Join-Path $script:Root 'templates\SteveAI.lsp'))
  $t = $t.Replace('@LAUNCHER@', ($script:Launcher -replace '\\', '/')).Replace('@SKILLS@', $list).Replace(';;@SKILLCMDS@', $cmds)
  $t = $t.Replace('@CONNECT@', ((Join-Path $script:ToolDir 'app\SteveCADConnect.ps1') -replace '\\', '/'))
  $menu = ''
  try { Write-CadMenu; $menu = $script:CadMenu -replace '\\', '/' } catch { Write-Log "  Không tạo được tab ribbon Steve AI: $($_.Exception.Message)" 'warn' }
  $t = $t.Replace('@CUIX@', $menu)
  $t = $t.Replace('@BIN@', ((Join-Path $script:ToolDir 'chat\bin') -replace '\\', '/') + '/')
  # TKBLOCK: the Excel file is written by the app's own Python (openpyxl)
  $t = $t.Replace('@PYW@', ((Join-Path $script:AppHome 'venv\Scripts\pythonw.exe') -replace '\\', '/'))
  $t = $t.Replace('@TKXLSX@', ((Join-Path $script:ServerDir 'tk_xlsx.py') -replace '\\', '/'))
  $t = $t.Replace('@NTDCONV@', ((Join-Path $script:ServerDir 'ntd_convert.py') -replace '\\', '/'))
  $t = $t.Replace('@FONTFIX@', ((Join-Path $script:ServerDir 'font_fix.py') -replace '\\', '/'))
  # AutoCAD Trusted Locations, kept by the LISP itself (see steveai-trust); backslashes doubled inside a LISP string
  $t = $t.Replace('@TRUST@', $(if (Get-Setting 'TrustAcad' $true) { ((@(Get-AcadTrustDirs) -join ';') -replace '\\', '\\' -replace '"', '') } else { '' }))
  New-Item -ItemType Directory -Force $script:AppHome | Out-Null
  Write-LispFile $script:CadLisp $t
  # SteveAI.mnl next to SteveAI.cuix: ZWCAD / AutoCAD load a menu's .mnl into every drawing together with the
  # menu, which the CAD remembers across restarts. Unlike the Startup Suite, the CAD never rewrites it on exit.
  $l = $script:CadLisp -replace '\\', '/'
  Write-LispFile ($script:CadMenu -replace '\.cuix$', '.mnl') (";; Steve AI Connect: lenh AI / STEVEAI, nap cung menu Steve AI`r`n;; *steveai-from-menu*: SteveAI.lsp must not load the menu again (it is loading now)`r`n(if (findfile `"$l`") (progn (setq *steveai-from-menu* T) (load `"$l`")))`r`n(princ)`r`n", [Text.Encoding]::ASCII)
}

# AutoCAD / Civil 3D: Autodesk's own plug-in folder. It loads in every version and profile, also ones installed later,
# and nothing is written to the Startup Suite (which AutoCAD rewrites when it closes).
$script:AcadBundle = Join-Path $env:APPDATA 'Autodesk\ApplicationPlugins\SteveAI.bundle'
function Write-AcadBundle {
  if ($env:STEVECAD_DRYRUN) { return }   # tests never touch the CAD settings of this PC
  $bin = Join-Path $script:ToolDir 'chat\bin'
  $con = Join-Path $script:AcadBundle 'Contents'
  New-Item -ItemType Directory -Force $con | Out-Null
  Get-ChildItem $con -Filter '*.old-*' -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
  $comp = ''
  foreach ($d in @(@('SteveAIPanel.ACAD48.dll', 'R24.0', 'R24.3'), @('SteveAIPanel.ACADNET.dll', 'R25.1', 'R26.0'))) {
    $src = Join-Path $bin $d[0]; $dst = Join-Path $con $d[0]
    if (-not (Test-Path $src)) { continue }
    if (-not (Test-Path $dst) -or (Get-FileHash $src).Hash -ne (Get-FileHash $dst).Hash) {
      # a loaded DLL cannot be overwritten, but it can be renamed
      if (Test-Path $dst) { try { Remove-Item $dst -Force -ErrorAction Stop } catch { Move-Item $dst "$dst.old-$([Guid]::NewGuid().ToString('N'))" } }
      Copy-Item $src $dst
    }
    $comp += "  <Components>`r`n    <RuntimeRequirements OS=`"Win64`" Platform=`"AutoCAD*`" SeriesMin=`"$($d[1])`" SeriesMax=`"$($d[2])`" />`r`n    <ComponentEntry AppName=`"SteveAIPanel`" ModuleName=`"./Contents/$($d[0])`" AppType=`".Net`" LoadOnAutoCADStartup=`"True`" />`r`n  </Components>`r`n"
  }
  Write-LispFile (Join-Path $con 'SteveAI.lsp') (";; Steve AI Connect: lenh AI / STEVEAI`r`n(if (findfile `"" + ($script:CadLisp -replace '\\', '/') + "`") (load `"" + ($script:CadLisp -replace '\\', '/') + "`"))`r`n(princ)`r`n")
  $comp += "  <Components>`r`n    <RuntimeRequirements OS=`"Win64`" Platform=`"AutoCAD*`" SeriesMin=`"R22.0`" SeriesMax=`"R26.9`" />`r`n    <ComponentEntry AppName=`"SteveAILisp`" ModuleName=`"./Contents/SteveAI.lsp`" AppType=`"Lisp`" LoadOnAutoCADStartup=`"True`" />`r`n  </Components>`r`n"
  $xml = "<?xml version=`"1.0`" encoding=`"utf-8`"?>`r`n<ApplicationPackage SchemaVersion=`"1.0`" AutodeskProduct=`"AutoCAD`" ProductType=`"Application`" Name=`"Steve AI`" Description=`"Steve AI Connect`" AppVersion=`"$($script:Version -replace '^v', '')`" Author=`"$($script:Author)`" ProductCode=`"{5B0D7D63-2C1E-4B4E-9F0B-6F3B1A7C9E21}`" UpgradeCode=`"{B7C2A1E4-88D3-4E7A-A6F5-0D1C2E3F4A55}`">`r`n  <CompanyDetails Name=`"$($script:Author)`" Url=`"$($script:RepoUrl)`" />`r`n$comp</ApplicationPackage>`r`n"
  [IO.File]::WriteAllText((Join-Path $script:AcadBundle 'PackageContents.xml'), $xml, $script:Utf8)
}
function Remove-AcadBundle { if ($env:STEVECAD_DRYRUN) { return }; if (Test-Path $script:AcadBundle) { Remove-Item $script:AcadBundle -Recurse -Force -ErrorAction SilentlyContinue } }
# earlier versions used the Startup Suite for AutoCAD: take those entries out
function Remove-AcadStartup {
  if ($env:STEVECAD_DRYRUN) { return }   # tests never touch the CAD settings of this PC
  foreach ($k in Get-StartupKeys 'autocad') {
    $all = @(Get-StartupList $k)
    if ($all -match 'SteveAI\.lsp$') { Set-StartupList $k @($all | Where-Object { $_ -notmatch 'SteveAI\.lsp$' }) }
  }
}

# Options > Files > Trusted Locations (variable TRUSTEDPATHS): added by default (the owner's decision, said in the README and the log;
# setting TrustAcad = $false, the tick in the gear menu, keeps it off), only Steve AI's own three folders, never their subfolders; other entries stay as they are. AutoCAD must be closed: it writes the list on exit.
function Get-AcadTrustDirs {   # with the short names of Get-LispPath when the account has accents: AutoCAD compares the path as it is written
  $d = @($script:AppHome, (Join-Path $script:ToolDir 'chat\bin'), (Join-Path $script:AcadBundle 'Contents'))
  return @(@($d) + @($d | ForEach-Object { Get-LispPath $_ }) | Select-Object -Unique)
}
function Set-AcadTrust([bool]$On) {
  if ($env:STEVECAD_DRYRUN) { return $true }   # tests
  $mine = @(Get-AcadTrustDirs)
  # AutoCAD open: it writes its own list back on exit, over the registry. So set it in the running session too
  # (AutoCAD then keeps it). Without this, installing while AutoCAD was open left the folders untrusted and AutoCAD
  # asked "Load / Do not load"; one click on "Do not load" and the AI command was missing. Never asks the customer:
  # agreeing to install covers it. A busy AutoCAD does not hang the app: 5 s at most, then the registry alone.
  if (@(Get-CadProcess 'autocad').Count) {
    $ps = [PowerShell]::Create()
    [void]$ps.AddScript({ param($mine, $on)
      $d = [Runtime.InteropServices.Marshal]::GetActiveObject('AutoCAD.Application').ActiveDocument
      $old = [string]$d.GetVariable('TRUSTEDPATHS')
      $have = @($old -split ';' | ForEach-Object { $_.Trim().TrimEnd('\') } | Where-Object { $_ })
      $new = if ($on) { (@($have) + @($mine | Where-Object { $have -notcontains $_ })) -join ';' } else { @($have | Where-Object { $mine -notcontains $_ }) -join ';' }
      if ($new -ne ($have -join ';')) { $d.SetVariable('TRUSTEDPATHS', $new) } }).AddArgument($mine).AddArgument($On)
    $h = $ps.BeginInvoke()
    if ($h.AsyncWaitHandle.WaitOne(5000)) { try { $ps.EndInvoke($h) } catch {} }
  }
  foreach ($k in @(Get-Item 'HKCU:\Software\Autodesk\AutoCAD\R*\ACAD-*\Profiles\*' -ErrorAction SilentlyContinue)) {
    $v = Join-Path $k.PSPath 'Variables'
    if (-not (Test-Path -LiteralPath $v)) { continue }
    $old = [string](Get-Item -LiteralPath $v).GetValue('TRUSTEDPATHS', '')
    $miss = @($mine | Where-Object { @($old -split ';' | ForEach-Object { $_.Trim().TrimEnd('\') }) -notcontains $_ })
    if ($On) {
      if (-not $miss) { continue }
      $new = (@($old.TrimEnd(';')) + $miss | Where-Object { $_ }) -join ';'
    } else {
      if ($miss.Count -eq $mine.Count) { continue }
      $new = @($old -split ';' | Where-Object { $mine -notcontains $_.Trim().TrimEnd('\') }) -join ';'
    }
    Set-ItemProperty -LiteralPath $v -Name 'TRUSTEDPATHS' -Value $new -Type String
  }
  return $true
}

# Adds SteveAI.lsp to the Startup Suite of ZWCAD (AutoCAD: plug-in bundle) and loads it into a running session.
function Install-CadAddon([string[]]$Cads) {
  if ($env:STEVECAD_DRYRUN) { return }   # tests never touch the CAD settings of this PC
  Write-CadLisp
  $want = @(@(Get-Setting 'CadAddon' @()) + @($Cads | ForEach-Object { if ($_ -eq 'adscivil') { 'zwcad' } else { $_ } } | Where-Object { $_ -in 'zwcad', 'autocad' }) | Select-Object -Unique)
  Set-Setting 'CadAddon' $want
  foreach ($c in @($Cads | Where-Object { $_ -in 'zwcad', 'autocad', 'adscivil' })) {
    $cad = if ($c -eq 'adscivil') { 'zwcad' } else { $c }
    $keys = @()
    if ($cad -eq 'autocad') { Write-AcadBundle; Remove-AcadStartup; if (Get-Setting 'TrustAcad' $true) { try { [void](Set-AcadTrust $true) } catch {} } } else { $keys = @(Get-StartupKeys $cad); if (-not $keys) { continue } }
    foreach ($k in $keys) {
      $items = @(Get-StartupList $k | Where-Object { $_ -notmatch 'SteveAI\.lsp$' }) + $script:CadLisp
      Set-StartupList $k $items
    }
    # running session: load now (best effort, only when the command line is idle)
    $progid = if ($cad -eq 'zwcad') { 'ZWCAD.Application' } else { 'AutoCAD.Application' }
    try {
      $app = [Runtime.InteropServices.Marshal]::GetActiveObject($progid)
      $doc = $app.ActiveDocument
      if ($doc -and [string]$doc.GetVariable('CMDNAMES') -eq '') {
        $doc.SendCommand("(load `"$($script:CadLisp -replace '\\', '/')`") ")
        Write-Log "  $($script:CadLabel[$cad]) đang mở: đã nạp lệnh AI và tab ribbon Steve AI." 'ok'
      }
    } catch {}
  }
}
function Remove-CadAddon {
  foreach ($cad in 'zwcad', 'autocad') {
    foreach ($k in Get-StartupKeys $cad) {
      $all = @(Get-StartupList $k)
      if ($all -match 'SteveAI\.lsp$') { Set-StartupList $k @($all | Where-Object { $_ -notmatch 'SteveAI\.lsp$' }) }
    }
  }
  Remove-Item $script:CadLisp, ($script:CadMenu -replace '\.cuix$', '.mnl') -Force -ErrorAction SilentlyContinue
  Remove-CadMenu
  [void](Set-AcadTrust $false)
  Remove-AcadBundle
  Set-Setting 'CadAddon' @()
}
# ZWCAD / AutoCAD write their in-memory Startup Suite back to the registry when they close, so an entry
# added while the CAD was open is lost. Put it back when that CAD is not running (GUI start, before Start-Cad).
function Repair-CadAddon {
  if ($env:STEVECAD_SELFTEST -or $env:STEVECAD_SNAPSHOT -or $env:STEVECAD_DRYRUN) { return }   # tests never touch the CAD settings of this PC
  # commands and ribbon for every CAD on this PC, also before anything is connected (the tables need no assistant)
  if (-not (Test-Path $script:CadLisp)) { Write-CadLisp }
  # installs from before SteveAI.mnl existed: write it (with the current lsp / menu) so AI loads with the menu
  if (-not (Test-Path ($script:CadMenu -replace '\.cuix$', '.mnl'))) { try { Write-CadLisp } catch {} }
  $st = Get-CadStatus
  $cads = @(@('zwcad', 'autocad') | Where-Object { $st[$_].ok })
  # v1.12: the customer picks which software to connect; once a choice exists, only those get the commands and ribbon
  $chosen = @(Get-Setting 'CadChosen' @())
  if ($chosen.Count) { $cads = @($cads | Where-Object { $_ -in $chosen -or ($_ -eq 'zwcad' -and 'adscivil' -in $chosen) }) }
  if (-not $cads) { return }
  Set-Setting 'CadAddon' $cads
  foreach ($cad in $cads) {
    if ($cad -eq 'autocad') {
      try {
        # an older cuix run has no ribbon.txt yet
        if (-not (Test-Path (Join-Path $script:AppHome 'ribbon.txt'))) { Write-CadLisp }
        Write-AcadBundle; if (-not @(Get-CadProcess 'autocad').Count) { Remove-AcadStartup }
        if (Get-Setting 'TrustAcad' $true) { [void](Set-AcadTrust $true) }
      } catch { Write-Log "Không ghi được plugin AutoCAD: $($_.Exception.Message)" 'warn' }
      continue
    }
    # a left-over process without a window (older than 2 minutes) does not count as running
    $run = @(Get-CadProcess $cad | Where-Object { $_.MainWindowHandle -ne [IntPtr]::Zero -or ((Get-Date) - $_.StartTime).TotalMinutes -lt 2 })
    if ($run) { continue }
    # every profile by itself: a version installed later (e.g. Civil 3D 2027) has its own, still without the entry
    # (an entry that points at another SteveAI.lsp, e.g. an old folder, is replaced)
    $miss = @(Get-StartupKeys $cad | Where-Object { @(Get-StartupList $_) -notcontains $script:CadLisp })
    if (-not $miss) { continue }
    foreach ($k in $miss) { Set-StartupList $k (@(Get-StartupList $k | Where-Object { $_ -notmatch 'SteveAI\.lsp$' }) + $script:CadLisp) }
    Write-Log "Đã đăng ký lại lệnh AI cho $($script:CadLabel[$cad])." 'detail'
  }
}
# A running ZWCAD without the Steve AI menu: load it there, once per ZWCAD session. The CAD remembers the menu, and the menu loads
# the commands (SteveAI.mnl), so this also works when the Startup Suite entry was lost. Returns '' (nothing to do), 'ok' or 'busy'.
$script:LiveTry = @{}
$script:LiveLog = New-Object Collections.ArrayList
function Update-RunningZwcad {
  if (-not (Test-Path $script:CadMenu)) { return '' }
  foreach ($p in @(Get-CadProcess 'zwcad' | Where-Object { $_.MainWindowHandle -ne [IntPtr]::Zero })) {
    if ([int]$script:LiveTry[$p.Id] -ge 6 -or ((Get-Date) - $p.StartTime).TotalSeconds -lt 20) { continue }
    $note = { param($m) [void]$script:LiveLog.Add("$((Get-Date).ToString('HH:mm:ss')) $m"); while ($script:LiveLog.Count -gt 8) { $script:LiveLog.RemoveAt(0) } }
    try {
      $app = [Runtime.InteropServices.Marshal]::GetActiveObject('ZWCAD.Application')
      $has = { [bool](@($app.MenuGroups) | Where-Object { $_.Name -eq 'STEVEAI' }) }
      if (& $has) { $script:LiveTry[$p.Id] = 99; return '' }
      $doc = $app.ActiveDocument
      if (-not $doc -or [string]$doc.GetVariable('CMDNAMES') -ne '') { & $note 'dang do lenh'; return 'busy' }
      $script:LiveTry[$p.Id] = [int]$script:LiveTry[$p.Id] + 1
      # the menu itself, straight through COM; loading it runs SteveAI.mnl, which loads the commands
      try { [void]$app.MenuGroups.Load($script:CadMenu) } catch { & $note "Load: $($_.Exception.Message)" }
      if (& $has) { & $note 'Load ok'; return 'ok' }
      # otherwise the LISP way
      $doc.SendCommand("(progn (setq *steveai-from-menu* nil) (load `"$($script:CadLisp -replace '\', '/')`")) ")
      Start-Sleep -Milliseconds 1500
      if (& $has) { & $note 'lisp ok'; return 'ok' }
      & $note 'chua thay menu'
      return 'busy'
    } catch { & $note $_.Exception.Message; return 'busy' }
  }
  return ''
}

# what support needs to know; no personal data (no e-mail, name, phone, drawing names)
function Get-Diagnostics {
  $o = @("Steve AI Connect $($script:Version)", "Windows $([Environment]::OSVersion.Version) 64-bit=$([Environment]::Is64BitOperatingSystem)")
  $st = Get-CadStatus; foreach ($c in $script:CadListAll) { $o += "CAD $c`: $($st[$c].info)" }
  $con = Get-Connections; foreach ($c in $script:ClientList) { $o += "AI $c`: $(@($con[$c]) -join ',')" }
  $o += "lisp=$(Test-Path $script:CadLisp) cuix=$(Test-Path $script:CadMenu) mnl=$(Test-Path ($script:CadMenu -replace '\.cuix$', '.mnl')) venv=$(Test-Path $script:VenvPy) server=$(Test-Path (Join-Path $script:ServerDir 'panel.py')) bundle=$(Test-Path $script:AcadBundle)"
  $o += "chat=$(Test-ChatWindow) terminal=$(Get-Setting 'UseTerminal' $false) trust=$(Get-Setting 'TrustAcad' $null)"
  foreach ($k in Get-StartupKeys 'zwcad') { $o += "ZW startup $(($k -replace '.*\\ZWSOFT\\', '') -replace '\\Dialogs.*', ''): $(@(Get-StartupList $k).Count) muc, SteveAI=$([bool](@(Get-StartupList $k) -match 'SteveAI\.lsp$'))" }
  foreach ($p in @(Get-Process ZWCAD, acad -ErrorAction SilentlyContinue)) {
    $dll = ''; try { $dll = @($p.Modules | Where-Object { $_.ModuleName -like 'SteveAI*' } | ForEach-Object { $_.ModuleName }) -join ',' } catch { $dll = 'khong doc duoc' }
    $o += "dang chay: $($p.ProcessName) $($p.FileVersion) dll=[$dll]"
  }
  try {
    $app = [Runtime.InteropServices.Marshal]::GetActiveObject('ZWCAD.Application')
    $o += "ZWCAD COM $($app.Version) menu STEVEAI=$([bool](@($app.MenuGroups) | Where-Object { $_.Name -eq 'STEVEAI' })) workspace=$($app.ActiveDocument.GetVariable('WSCURRENT'))"
  } catch { $o += "ZWCAD COM: $($_.Exception.Message)" }
  try { $f = Join-Path (Split-Path (Get-Process ZWCAD -ErrorAction Stop | Select-Object -First 1).Path) 'ZwManaged.dll'; $o += "ZwManaged $([Reflection.AssemblyName]::GetAssemblyName($f).Version)" } catch {}
  try { $o += "PROGRAM=$($app.ActiveDocument.GetVariable('PROGRAM')) CMDNAMES=[$($app.ActiveDocument.GetVariable('CMDNAMES'))] menus=$(@($app.MenuGroups | ForEach-Object { $_.Name }) -join ',')" } catch {}
  $o += @($script:LiveLog | ForEach-Object { "nap: $_" })
  if (Get-Command Protect-Text -ErrorAction SilentlyContinue) {
    if (Test-Path $script:ErrorLog) { foreach ($l in @(Get-Content $script:ErrorLog -Encoding UTF8 -Tail 5)) { try { $e = $l | ConvertFrom-Json; $o += "loi: $($e.t) $($e.src) $(Protect-Text ([string]$e.msg))" } catch {} } }
  }
  return ($o -join "`r`n")
}
function Test-CadAddon([string]$cad) {
  if ($cad -eq 'autocad') { return (Test-Path (Join-Path $script:AcadBundle 'PackageContents.xml')) }
  foreach ($k in Get-StartupKeys $cad) { if (@(Get-StartupList $k) -match 'SteveAI\.lsp$') { return $true } }
  return $false
}

# the chat window (chat\bin\SteveAIChat.exe) needs Windows 10 1809+, 64-bit, and the WebView2 runtime
function Get-ChatExe { return (Join-Path $script:Root 'chat\bin\SteveAIChat.exe') }
function Test-ChatWindow {
  if ((Get-Setting 'UseTerminal' $false) -or -not (Test-Path (Get-ChatExe)) -or -not [Environment]::Is64BitOperatingSystem) { return $false }
  if ([int](Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion').CurrentBuildNumber -lt 17763) { return $false }
  $g = '{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}'
  foreach ($k in "HKLM:\SOFTWARE\WOW6432Node\Microsoft\EdgeUpdate\Clients\$g", "HKCU:\Software\Microsoft\EdgeUpdate\Clients\$g") {
    $v = [string](Get-ItemProperty $k -ErrorAction SilentlyContinue).pv
    if ($v -and $v -ne '0.0.0.0') { return $true }
  }
  return $false
}

# Opens Steve AI: the chat window, or the AI terminal window.
function Start-SteveAI([string]$Client = '', [string]$Skill = '') {
  $l = $script:Launcher
  if (-not (Test-Path $l)) { $l = Join-Path $PSScriptRoot 'SteveAI.ps1' }
  $a = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$l`""
  if ($Client) { $a += " -Client $Client" }
  if ($Skill) { $a += " -Skill $Skill" }
  if ($env:STEVECAD_DRYRUN) { Write-Log "DRYRUN Start-SteveAI $Client $Skill" 'ok'; return }   # self-test
  Start-Process (Join-Path $PSHOME 'powershell.exe') -ArgumentList $a -WindowStyle Hidden
}

# ======================= ADSCivil 2026 auto-load =======================
function Set-Ads2026Autoload([switch]$Remove) {
  if ($env:STEVECAD_DRYRUN) { Write-Log 'DRYRUN ADSCivil 2026 autoload' 'ok'; return }   # writes in the real ADSCivil folder: no sandbox folder redirects it, so never in a test, also not with STEVECAD_TESTMOCK
  $st = (Get-CadStatus).adscivil
  if (-not $st.dir2026) { Write-Log "  Không có ADSCivil 2026, bỏ qua." ; return }
  if (-not $Remove -and -not $st.dir2027) { throw "Cần ADSCivil 2027 để chép trợ lý AI sang 2026." }
  $script2026 = Join-Path $script:Root 'CAD\ADSCivil\install-2026-autoload.ps1'
  $src = if ($st.dir2027) { $st.dir2027 } else { $st.dir2026 }
  $writable = $true
  try { $t = Join-Path $st.dir2026 "__w$PID.tmp"; [IO.File]::WriteAllText($t, 'x'); Remove-Item $t } catch { $writable = $false }
  $a = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $script2026, '-Source', $src, '-Target', $st.dir2026)
  if ($Remove) { $a += '-Uninstall' }
  if ($writable) {
    $code = Invoke-Exe (Join-Path $PSHOME 'powershell.exe') $a
  } else {
    Write-Log "  Cần quyền admin để ghi vào $($st.dir2026) - Windows sẽ hỏi xác nhận..."
    $q = $a | ForEach-Object { if ($_ -match '\s') { "`"$_`"" } else { $_ } }
    $p = Start-Process powershell -Verb RunAs -ArgumentList ($q + '-PauseAtEnd') -Wait -PassThru
    $code = $p.ExitCode
  }
  if ($code -ne 0) { throw "Cài/gỡ tự nạp ADSCivil 2026 báo lỗi (mã $code)." }
}
function Test-Ads2026Autoload([string]$Dir = '-') {   # $Dir: the 2026 folder when the caller has it already ('' = none)
  $d = $(if ($Dir -eq '-') { (Get-CadStatus).adscivil.dir2026 } else { $Dir })
  if (-not $d) { return $false }
  $lsp = Join-Path $d 'ZWCAD.lsp'
  return ((Test-Path $lsp) -and ([IO.File]::ReadAllText($lsp).Contains('(defun ads-ai-autoload')))
}

# ======================= the tool itself =======================
# the program's mark: app\logos\steve.ico (16-256 px; steve.png is the same picture)
function New-AppIcon { Add-Type -AssemblyName System.Drawing; return (New-Object Drawing.Icon (Join-Path $PSScriptRoot 'logos\steve.ico'), 64, 64) }

function Install-Self {
  New-Item -ItemType Directory -Force $script:AppHome | Out-Null
  $same = ((Resolve-Path $script:Root).Path.TrimEnd('\') -eq $script:ToolDir)
  if (-not $same) {
    # copy over the old files instead of deleting the folder: the GUI (or a CAD-launched Steve AI)
    # may be running from it, and Windows will not delete a folder that is a process's current directory
    New-Item -ItemType Directory -Force $script:ToolDir | Out-Null
    $items = 'app', 'CAD', 'server', 'kcs', 'templates', 'chat', 'revit', 'offline', 'VERSION', 'README.md', 'LICENSE', 'NOTICE', 'Uninstall.cmd', 'Steve AI Connect.cmd'   # kcs, offline: only in the release build
    Get-ChildItem $script:ToolDir -Force | Where-Object { $items -notcontains $_.Name } | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
    foreach ($i in $items) {
      $p = Join-Path $script:Root $i
      if (-not (Test-Path $p)) { continue }
      if (Test-Path $p -PathType Container) { Sync-Folder $p (Join-Path $script:ToolDir $i) }
      else { Copy-Item $p $script:ToolDir -Force }
    }
  }
  $ico = Join-Path $script:AppHome 'app.ico'
  try { $icon = New-AppIcon; $fs = [IO.File]::Create($ico); $icon.Save($fs); $fs.Close() } catch {}
  $ps1 = Join-Path $script:ToolDir 'app\SteveCADConnect.ps1'
  if ($env:STEVECAD_DRYRUN) { return }   # tests: the Start menu, Desktop and Apps list are the real ones of this PC
  $sh = New-Object -ComObject WScript.Shell
  # v1.10: everything is done inside the CAD, so nothing goes on the Desktop any more; the Start menu keeps both
  # (repair, advanced options, AI outside the CAD). Shortcuts of earlier versions are taken off the Desktop.
  $desk = [Environment]::GetFolderPath('Desktop')
  foreach ($n in "$($script:AppName).lnk", 'Steve AI.lnk') { Remove-Item (Join-Path $desk $n) -Force -ErrorAction SilentlyContinue }
  $lnks = @((Join-Path ([Environment]::GetFolderPath('Programs')) "$($script:AppName).lnk"))
  foreach ($l in $lnks) {
    $s = $sh.CreateShortcut($l)
    $s.TargetPath = Join-Path $PSHOME 'powershell.exe'
    $s.Arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -STA -File `"$ps1`""
    $s.WorkingDirectory = $script:ToolDir
    $s.Description = 'Kết nối ZWCAD, AutoCAD, ADSCivil với Claude, ChatGPT, Gemini'
    if (Test-Path $ico) { $s.IconLocation = $ico }
    $s.Save()
  }
  # "Steve AI": opens the AI terminal window in the workspace (replaces the v2 "Gemini CAD AI" shortcut)
  Remove-Item (Join-Path ([Environment]::GetFolderPath('Desktop')) 'Gemini CAD AI.lnk') -Force -ErrorAction SilentlyContinue
  # the product was called "Steve CAD-AI Connect" in early builds: drop the shortcuts with the old name
  foreach ($d0 in [Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('Programs')) { Remove-Item (Join-Path $d0 'Steve CAD-AI Connect.lnk') -Force -ErrorAction SilentlyContinue }
  foreach ($l in @((Join-Path ([Environment]::GetFolderPath('Programs')) 'Steve AI.lnk'))) {
    $s = $sh.CreateShortcut($l)
    $s.TargetPath = Join-Path $PSHOME 'powershell.exe'
    $s.Arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$($script:Launcher)`""
    $s.WorkingDirectory = $script:Workspace
    $s.Description = 'Mở cửa sổ trợ lý AI làm việc với ZWCAD / AutoCAD / ADSCivil'
    if (Test-Path $ico) { $s.IconLocation = $ico }
    $s.Save()
  }
  # Settings > Apps entry, so it can be removed like any program
  $k = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\$($script:AppId)"
  New-Item $k -Force | Out-Null
  $vals = @{ DisplayName = $script:AppName; DisplayVersion = ($script:Version -replace '^v', ''); Publisher = $script:Author;
             Contact = $script:Author; HelpTelephone = $script:Phone; HelpLink = $script:RepoUrl;
             UninstallString = "`"$(Join-Path $script:ToolDir 'Uninstall.cmd')`""; InstallLocation = $script:AppHome;
             DisplayIcon = $ico; URLInfoAbout = $script:RepoUrl }
  foreach ($n in $vals.Keys) { Set-ItemProperty $k $n $vals[$n] }
  Set-ItemProperty $k NoModify 1 -Type DWord; Set-ItemProperty $k NoRepair 1 -Type DWord
}

# Clean up the earlier separate ZWCAD-MCP package once nothing points to it any more.
function Remove-OldInstalls {
  # v1 packages: reuse their Gemini key, drop their desktop shortcuts
  foreach ($w in 'ADSCivil-Gemini', 'ZWCAD-AI') {
    $envOld = Join-Path $env:USERPROFILE "$w\.env"
    if ((Test-Path $envOld) -and -not (Test-Path (Join-Path $script:Workspace '.env'))) {
      New-Item -ItemType Directory -Force $script:Workspace | Out-Null
      Copy-Item $envOld $script:Workspace
    }
  }
  foreach ($l in 'Gemini ADSCivil.lnk', 'Gemini ZWCAD.lnk') { Remove-Item (Join-Path ([Environment]::GetFolderPath('Desktop')) $l) -Force -ErrorAction SilentlyContinue }
  # v2 used the third-party CAD-MCP server; v3 has its own
  $cadmcp = Join-Path $script:AppHome 'cadmcp'
  if (Test-Path $cadmcp) {
    $files0 = @((Join-Path $env:USERPROFILE '.codex\config.toml'), (Join-Path $env:USERPROFILE '.gemini\settings.json'), (Join-Path $env:USERPROFILE '.claude.json')) + @(Get-ClaudeDesktopConfigs)
    $used = $false
    foreach ($f in $files0) { if ((Test-Path $f) -and ([IO.File]::ReadAllText($f) -match 'SteveCADConnect\\{1,2}cadmcp')) { $used = $true } }
    if (-not $used) { Remove-Item $cadmcp -Recurse -Force -ErrorAction SilentlyContinue; Write-Log "  Đã dọn server CAD-MCP cũ (v2)." }
  }
  $old = Join-Path $env:LOCALAPPDATA 'ZWCAD-MCP'
  if (-not (Test-Path $old)) { return }
  $files = @((Join-Path $env:USERPROFILE '.codex\config.toml'), (Join-Path $env:USERPROFILE '.gemini\settings.json'), (Join-Path $env:USERPROFILE '.claude.json')) + @(Get-ClaudeDesktopConfigs)
  foreach ($f in $files) { if ((Test-Path $f) -and ([IO.File]::ReadAllText($f) -match 'AppData\\{1,2}Local\\{1,2}ZWCAD-MCP')) { return } }
  Remove-Item $old -Recurse -Force -ErrorAction SilentlyContinue
  Remove-Item (Join-Path ([Environment]::GetFolderPath('Desktop')) 'Gemini ZWCAD.lnk') -Force -ErrorAction SilentlyContinue
  Write-Log "  Đã dọn bản ZWCAD-MCP cũ."
}

# v2 -> v3: AI assistants that still point at the old CAD-MCP copy are switched to the new server.
function Update-OldServerRefs {
  $files = @{ codex = @(Join-Path $env:USERPROFILE '.codex\config.toml'); gemini = @(Join-Path $env:USERPROFILE '.gemini\settings.json');
              claudecode = @(Join-Path $env:USERPROFILE '.claude.json'); claude = @(Get-ClaudeDesktopConfigs) }
  $conn = Get-Connections
  foreach ($cl in $script:ClientList) {
    $old = $false
    foreach ($f in $files[$cl]) { if ($f -and (Test-Path $f) -and ([IO.File]::ReadAllText($f) -match 'SteveCADConnect\\{1,2}cadmcp')) { $old = $true } }
    if (-not $old) { continue }
    foreach ($c in @('zwcad', 'autocad')) {
      if ($conn[$cl] -notcontains $c) { continue }
      try {
        Install-Server
        $spec = Get-ServerSpec $c
        switch ($cl) {
          'codex'      { Add-ToCodex $c $spec }
          'gemini'     { Add-ToGemini $c $spec }
          'claude'     { Add-ToClaudeDesktop $c $spec }
          'claudecode' { Add-ToClaudeCode $c $spec }
        }
        Write-Log "  Nâng cấp $($script:ClientLabel[$cl])/$c lên server mới." 'ok'
      } catch { Write-Log "  Lỗi nâng cấp $($script:ClientLabel[$cl])/$c : $($_.Exception.Message)" 'error' }
    }
  }
}

# v1.15 dropped our Office server (Claude and ChatGPT have their own add-ins in Office): takes out the 'office' entry an older
# version wrote. Only ours (it runs SteveCADConnect\server\run.py); an 'office' server the person added stays.
function Test-OurOffice([string]$client, [string]$file = '') {   # $file: only this one of the assistant's files
  $ours = { param($t) $t -match 'SteveCADConnect' -and $t -match 'run\.py' }
  if ($client -eq 'codex') {
    $f = Join-Path $env:USERPROFILE '.codex\config.toml'; if (-not (Test-Path $f)) { return $false }
    $m = [regex]::Match([IO.File]::ReadAllText($f), '(?m)^\[mcp_servers\.office\][^\r\n]*\r?\n(?:(?!\[)[^\r\n]*(?:\r?\n|$))*'); return ($m.Success -and (& $ours $m.Value))
  }
  $files = switch ($client) { 'antigravity' { Join-Path $env:USERPROFILE '.gemini\config\mcp_config.json' } 'claude' { Get-ClaudeDesktopConfigs } 'claudecode' { Join-Path $env:USERPROFILE '.claude.json' } }
  foreach ($f in $(if ($file) { $file } else { @($files) })) {
    if (-not $f -or -not (Test-Path $f)) { continue }
    try { $j = Read-Json $f } catch { continue }
    if ($j.PSObject.Properties['mcpServers'] -and $j.mcpServers.PSObject.Properties['office'] -and (& $ours (ConvertTo-Json $j.mcpServers.office -Compress -Depth 5))) { return $true }
  }
  return $false
}
function Remove-OfficeLink {
  if ($env:STEVECAD_DRYRUN -and -not $env:STEVECAD_TESTMOCK) { return }   # tests never touch the real settings of this PC
  foreach ($cl in $script:ClientList) {
    try {
      if (-not (Test-OurOffice $cl)) { continue }
      switch ($cl) { 'codex' { Remove-FromCodex 'office' } 'antigravity' { Remove-FromAntigravity 'office' } 'claude' { Remove-FromClaudeDesktop 'office' @(Get-ClaudeDesktopConfigs | Where-Object { Test-OurOffice 'claude' $_ }) } 'claudecode' { Remove-FromClaudeCode 'office' } }
      if (Test-OurOffice $cl) { throw 'gỡ tay mục office trong cài đặt MCP của trợ lý' }   # e.g. its program was not found
      Write-Log "  Đã gỡ kết nối Office cũ khỏi $($script:ClientLabel[$cl])." 'ok'
    } catch { Write-Log "  Chưa gỡ được kết nối Office cũ ($($script:ClientLabel[$cl])): $($_.Exception.Message)" 'warn' }
  }
}

# ======================= main actions =======================
# Revit: copy the add-in DLL and write the .addin for every Revit found (the copy fails while that Revit is open)
function Install-RevitAddinStep {
  if ($env:STEVECAD_DRYRUN) { Write-Log 'DRYRUN Revit add-in' 'ok'; return }
  # the add-in comes from the installed tool folder (revit\bin), never from the repository of whoever runs this
  foreach ($r in Install-RevitAll) { Write-Log "  $($r.text)" $(if ($r.ok) { 'ok' } else { 'warn' }) }
  if (-not @(Get-RevitInstalls).Count) { Write-Log '  Không thấy Revit 20xx nào trong Program Files.' 'warn' }
  else { Write-Log '  Lần đầu mở Revit sẽ hỏi tin cậy add-in: chọn "Always Load".' }
}

# STEVECAD_DRYRUN: the same log lines, nothing is installed or written. STEVECAD_DRYSTEP = ms per step; STEVECAD_DRYFAIL = 'connect' | 'test'
function Invoke-DryConnect([string[]]$Cads, [string[]]$Clients) {
  $nap = { if ($env:STEVECAD_DRYSTEP) { Start-Sleep -Milliseconds ([int]$env:STEVECAD_DRYSTEP) } }
  Write-Log "== CONNECT (DRYRUN): $($Cads -join ',') -> $($Clients -join ',')" 'title'
  foreach ($c in $Cads) { Write-Log "[$($script:CadLabel[$c])] chuẩn bị MCP server..."; & $nap }
  foreach ($cl in $Clients) { Write-Log "[$($script:ClientLabel[$cl])]"; & $nap; foreach ($c in $Cads) { Write-Log "  + $c" 'ok' } }
  if ($env:STEVECAD_DRYFAIL -eq 'connect') { Write-Log '  Lỗi: Cài thư viện Python thất bại: máy cần Internet.' 'error'; return $false }
  Write-Log 'XONG (DRYRUN)' 'ok'
  return $true
}

function Invoke-Connect([string[]]$Cads, [string[]]$Clients, [bool]$Ads2026 = $false, [string]$GeminiKey = '') {
  if (-not $Cads) { throw "Chưa chọn phần mềm CAD nào." }
  if (-not $Clients) { throw "Chưa chọn trợ lý AI nào." }
  if ($env:STEVECAD_DRYRUN -and -not $env:STEVECAD_TESTMOCK) { return (Invoke-DryConnect $Cads $Clients) }   # tests never write the assistants' real settings
  Write-Log "== CONNECT: $(($Cads | ForEach-Object { $script:CadLabel[$_] }) -join ', ')  ->  $(($Clients | ForEach-Object { $script:ClientLabel[$_] }) -join ', ')" 'title'
  if (-not $script:InSetup) { $script:ServerError = $null }   # a new click of Kết nối tries Python again
  $specs = @{}; $ok = 0; $fail = 0
  foreach ($c in $Cads) {
    Write-Log "[$($script:CadLabel[$c])] chuẩn bị MCP server..."
    # a Python failure is reported once and the rest goes on (assistant settings, CAD tab), never ends the whole Setup
    if ($c -ne 'adscivil') {
      $had = [bool]$script:ServerError
      try { Install-Server } catch { if (-not $had) { Write-Log "  Lỗi: $($_.Exception.Message)" 'error' }; if (-not $had -or -not $script:InSetup) { $fail++ } }
    }
    $specs[$c] = Get-ServerSpec $c
    if ($c -eq 'revit') { Install-RevitAddinStep }
  }
  foreach ($cl in $Clients) {
    Write-Log "[$($script:ClientLabel[$cl])]"
    try {
      if ($cl -eq 'claudecode') { Install-ClaudeCode }
      if ($cl -eq 'codex') { Install-CodexCli }
      if ($cl -eq 'antigravity') { Install-Antigravity }
      if ($cl -eq 'gemini') { Install-GeminiCli; Save-GeminiKey $GeminiKey }
      foreach ($c in $Cads) {
        switch ($cl) {
          'codex'      { Add-ToCodex $c $specs[$c] }
          'antigravity' { Add-ToAntigravity $c $specs[$c] }
          'gemini'     { Add-ToGemini $c $specs[$c] }
          'claude'     { Add-ToClaudeDesktop $c $specs[$c] }
          'claudecode' { Add-ToClaudeCode $c $specs[$c] }
        }
        Write-Log "  + $c" 'ok'
      }
      if ($cl -eq 'gemini' -and -not (Test-GeminiKey)) { Write-Log "  Chưa có Gemini API key: dán key vào ô Gemini rồi bấm Connect lại." 'warn' }
      $ok++
    } catch { Write-Log "  Lỗi: $($_.Exception.Message)" 'error'; $fail++ }
  }
  if ($Cads -contains 'adscivil' -and $Ads2026) {
    Write-Log "[ADSCivil 2026] tự nạp trợ lý ADSAI..."
    try { Set-Ads2026Autoload; Write-Log "  Đã bật tự nạp." 'ok' } catch { Write-Log "  Lỗi: $($_.Exception.Message)" 'error'; $fail++ }
  }
  Update-OldServerRefs
  Remove-OfficeLink
  Update-Workspace
  if ($Clients -contains 'claudecode') { try { $n = Sync-ToolRules; if ($n) { Write-Log "  Claude Code: $n công cụ đọc và vẽ (hoàn tác được) không hỏi lại; xoá, lưu, chạy lệnh vẫn hỏi." 'ok' } } catch { Write-Log "  Không ghi được quyền công cụ: $($_.Exception.Message)" 'warn' } }
  Install-Self
  Remove-OldInstalls
  Write-Log "[Steve AI] lệnh AI và tab Steve AI trong CAD..."
  try { Install-CadAddon $Cads; Write-Log "  Xong. Trong ZWCAD/AutoCAD gõ AI (mở trợ lý) hoặc STEVEAI-SKILL (chạy skill)." 'ok' }
  catch { Write-Log "  Lỗi: $($_.Exception.Message)" 'error'; $fail++ }
  Write-Log ""
  if ($fail -eq 0) { Write-Log "XONG. Trong CAD bấm Steve AI trên tab Steve AI (hoặc gõ AI) để bắt đầu làm việc. Trợ lý đang mở sẵn thì thoát hẳn rồi mở lại để nhận kết nối mới." 'ok' }
  else { Write-Log "Xong, có $fail lỗi - xem các dòng đỏ ở trên. Cần hỗ trợ: $($script:Contact)" 'warn' }
  return ($fail -eq 0)
}

# Setup.exe without arguments (v1.10): installs everything without a window. Registration and the choice of assistant
# happen later inside the CAD panel (view "Thiết lập"), so the person never has to use this tool's own window.
# Returns @{ cads = @(@{ cad; label; id }); clients; errors }
# the CADs with a chat panel that are on this PC and were chosen at install time; nothing chosen (or none of them left): every one found
function Get-UsedCads($st) {
  $ok = @($script:CadList | Where-Object { $st[$_].ok }); $ch = @(Get-Setting 'CadChosen' @()); $u = @($ok | Where-Object { $_ -in $ch })
  return $(if ($u) { $u } else { $ok })
}
# What the picker in Setup.exe shows: every program found on this PC (also Revit), without installing anything.
# Returns @(@{ cad; label; info; running })
function Get-DetectedSoftware {
  $st = Get-CadStatus
  return @(foreach ($c in $script:CadListAll) {
    if ($st[$c].ok) { @{ cad = $c; label = [string]$script:CadLabel[$c]; info = [string]$st[$c].info; running = [bool]@(Get-CadProcess $c).Count; icon = [string](Export-LogoPng "cad-$c" (Get-CadIconSource $c)) } }
  })
}
# The program's own icon as a png the picker (C#) can load. $key names the file; returns the path or '' (picker then draws a letter badge)
function Export-LogoPng([string]$key, [string]$source) {
  try {
    if (-not $source) { return '' }
    $dir = Join-Path $env:TEMP 'SteveAI-logos'; New-Item -ItemType Directory -Force $dir | Out-Null
    $bmp = Get-IconBitmap $source 96; if (-not $bmp) { return '' }
    $out = Join-Path $dir "$key.png"; $bmp.Save($out, [Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
    return $out
  } catch { return '' }
}
# The exe whose icon stands for a program: the first launcher found (ADSCivil <year>.exe, ZWCAD.exe, acad.exe, Revit.exe)
function Get-CadIconSource([string]$cad) {
  try {
    $l = @(Get-CadLaunchers $cad) | Where-Object { $_ } | Sort-Object { [int]$_.year } -Descending | Select-Object -First 1
    if ($l) { return [string]$l.file }
  } catch { }
  return $null
}
# Vietnamese steps for the first start of an assistant: its own screens are in English
function Get-LoginGuide([string]$client) {
  $common = "Trợ lý hỏi bằng tiếng Anh, chọn bằng phím mũi tên ↑ ↓ (hoặc số 1, 2, 3) rồi Enter:"
  $trust = "• Do you trust ... this folder / project?  →  chọn Yes (bấm 1), Enter. Đây là thư mục Steve-CAD-AI của Steve AI."
  $perm = "• Do you want to proceed / Allow ... ?  →  AI xin phép dùng công cụ CAD: bấm 1 (Yes), hoặc chọn dòng 'don't ask again' để không hỏi lại."
  $g = switch ($client) {
    'codex'       { @("• Sign in with ChatGPT  →  Enter. Trình duyệt mở ra: đăng nhập tài khoản ChatGPT trả phí (Plus/Pro), bấm Continue, rồi quay lại cửa sổ.") }
    'antigravity' { @("• Trình duyệt mở trang đăng nhập Google: chọn tài khoản Gmail, bấm Allow / Cho phép, rồi quay lại cửa sổ.", "• Không thấy trình duyệt mở: chọn đường link trong cửa sổ, Ctrl+C, dán vào trình duyệt.") }
    'claudecode'  { @("• Choose the text style  →  Enter (giữ mặc định).", "• Chưa có tài khoản Claude: đăng ký ở trang Claude vừa mở trong trình duyệt (cần gói Pro hoặc Max), rồi quay lại đây.", "• Select login method  →  1 (tài khoản Claude Pro/Max), Enter. Trình duyệt mở ra để đăng nhập.", "• Login successful. Press Enter  →  Enter.") }
    'gemini'      { @("• Gemini dùng API key đã lưu (dự án Google đã bật thanh toán). Lỗi 403 / free tier: đổi sang ChatGPT hoặc Antigravity.") }
    default       { @() }
  }
  return (@($common) + $g + $trust + $perm) -join "`n"
}
# The assistants the Setup picker offers (the ones that work inside the CAD), in the order shown. Returns @(@{ id; label; installed })
function Get-DetectedAi {
  $ks = Get-ClientStatus
  return @(foreach ($c in 'claudecode', 'codex', 'antigravity') { @{ id = $c; label = [string]$script:ClientLabel[$c]; installed = [bool]$ks[$c].ok; icon = [string](Export-LogoPng "ai-$c" (Get-AiIconSource $c)) } })
}
# $Install: assistants the customer picked in Setup.exe; they are installed (official installers) and connected
function Invoke-Setup([string[]]$Only = @(), [string[]]$Install = @()) {
  $script:NoAsk = $true; $script:ConfirmSink = { param($q) $true }   # running Setup.exe is the consent (e.g. Python from winget)
  $script:InSetup = $true; $script:ServerError = $null
  Write-Log 'Đang chép chương trình…' 'title'
  Install-Self
  $st = Get-CadStatus
  $cads = @($script:CadListAll | Where-Object { $st[$_].ok })
  # the customer ticked what to connect (Setup.exe); without a list (old command lines) it is every program found
  if ($Only.Count) { $cads = @($cads | Where-Object { $_ -in $Only }); if (-not $env:STEVECAD_DRYRUN) { Set-Setting 'CadChosen' $cads } }
  $res = @{ cads = @(); clients = @(); errors = 0 }
  # found CADs are listed first: a later failure in the steps below must not make the window say there is no CAD
  $res.cads = @(foreach ($c in $cads) { try { $l = Get-CadLauncher $c; if ($l) { @{ cad = $c; label = [string]$l.label; id = [string]$l.id } } } catch {} })
  $script:SetupRes = $res   # SteveCADConnect.ps1 -Setup reports these programs even if a later step throws
  if (-not $cads) { Write-Log 'Chưa chọn phần mềm nào (hoặc máy chưa có ZWCAD, AutoCAD, ADSCivil, Revit).' 'warn'; return $res }
  $ks = Get-ClientStatus
  $clis = @($script:ClientList | Where-Object { $ks[$_].ok -and ($_ -ne 'gemini' -or (Test-GeminiKey)) })
  $Install = @($Install | Where-Object { $_ -in $script:LaunchClients -and $_ -ne 'gemini' })
  if ($Install) {
    $clis = @(@($clis) + $Install | Select-Object -Unique)
    if (-not $env:STEVECAD_DRYRUN) { Set-Setting 'DefaultAI' $Install[0] }
    Write-Log "Đang cài trợ lý AI: $(($Install | ForEach-Object { $script:ClientLabel[$_] }) -join ', ')…" 'title'
  }
  # the server also runs the tables in the panel (no assistant needed), and ADSCivil runs on ZWCAD
  Write-Log 'Đang chuẩn bị Python cho Steve CAD MCP (lần đầu khoảng 1-3 phút)…' 'title'
  $res.clients = $clis
  if ($env:STEVECAD_DRYRUN) { Write-Log "DRYRUN setup: $($cads -join ',') / $($clis -join ',')" 'ok' }   # tests: no Python, no assistant config
  else { try { Install-Server } catch { Write-Log "Lỗi: $($_.Exception.Message)" 'error'; $res.errors++ } }
  Write-Log 'Đang nạp tab Steve AI vào CAD…' 'title'
  if ($env:STEVECAD_DRYRUN) {}
  elseif ($clis) { if (-not (Invoke-Connect $cads $clis)) { $res.errors++ } }
  else {
    try { Update-Workspace; Install-CadAddon $cads } catch { Write-Log "Lỗi: $($_.Exception.Message)" 'error'; $res.errors++ }
  }
  if ('revit' -in $cads -and -not $clis) { try { Install-RevitAddinStep } catch { Write-Log "Lỗi Revit: $($_.Exception.Message)" 'error' } }   # with assistants, Invoke-Connect did it
  try { Repair-CadAddon } catch {}
  if (-not $env:STEVECAD_DRYRUN -and $null -eq (Get-Setting 'TrustAcad' $null) -and (Test-CadAddon 'autocad')) { Set-Setting 'TrustAcad' $true }
  if (-not $env:STEVECAD_DRYRUN) { try { [void](Update-RunningZwcad) } catch {} }
  # each CAD with the version picked last time (else the first one found)
  $res.cads = @(foreach ($c in $cads) { try { $l = Get-CadLauncher $c; if ($l) { @{ cad = $c; label = [string]$l.label; id = [string]$l.id } } } catch {} })
  return $res
}

function Invoke-Disconnect([string[]]$Cads, [string[]]$Clients, [bool]$Ads2026 = $false) {
  if ($env:STEVECAD_DRYRUN -and -not $env:STEVECAD_TESTMOCK) { Write-Log 'DRYRUN disconnect' 'ok'; return }   # tests never touch the real settings of this PC
  Write-Log "== DISCONNECT: $(($Cads | ForEach-Object { $script:CadLabel[$_] }) -join ', ')  khỏi  $(($Clients | ForEach-Object { $script:ClientLabel[$_] }) -join ', ')" 'title'
  foreach ($cl in $Clients) {
    foreach ($c in $Cads) {
      try {
        switch ($cl) {
          'codex'      { Remove-FromCodex $c }
          'antigravity' { Remove-FromAntigravity $c }
          'gemini'     { Remove-FromGemini $c }
          'claude'     { Remove-FromClaudeDesktop $c }
          'claudecode' { Remove-FromClaudeCode $c }
        }
      } catch { Write-Log "  Lỗi $($script:ClientLabel[$cl])/$c : $($_.Exception.Message)" 'error' }
    }
    Write-Log "  - $($script:ClientLabel[$cl])" 'ok'
  }
  if ($Cads -contains 'adscivil' -and $Ads2026 -and (Test-Ads2026Autoload)) {
    try { Set-Ads2026Autoload -Remove; Write-Log "  Đã tắt tự nạp ADSCivil 2026." 'ok' } catch { Write-Log "  Lỗi: $($_.Exception.Message)" 'error' }
  }
  if (Test-Path $script:Workspace) { Update-Workspace }
  if ($Clients -contains 'claudecode') { try { [void](Sync-ToolRules) } catch { Write-Log "  Không gỡ được quyền công cụ: $($_.Exception.Message)" 'warn' } }
  Write-Log "XONG. Khởi động lại trợ lý AI để áp dụng." 'ok'
}

function Invoke-Uninstall {
  if ($env:STEVECAD_DRYRUN -and -not $env:STEVECAD_TESTMOCK) { Write-Log 'DRYRUN uninstall' 'ok'; return }   # tests never touch the real settings of this PC
  Write-Log "== UNINSTALL: gỡ toàn bộ $($script:AppName)" 'title'
  Remove-OfficeLink
  Invoke-Disconnect $script:CadListAll $script:ClientList $true
  try { [void](Sync-ToolRules -Off) } catch { Write-Log "  Không gỡ được quyền công cụ: $($_.Exception.Message)" 'warn' }
  # the list of our rules goes with the settings below: say what is left while it is still known
  if (@(Get-Setting 'ToolRules' @() | Where-Object { $_ }).Count) { Write-Log "  Chưa gỡ được quyền đã cấp cho Claude Code. Mở $(Join-Path $script:Workspace '.claude\settings.json'), xoá các dòng bắt đầu bằng mcp__zwcad, mcp__autocad, mcp__revit trong mục allow." 'error' }
  try { Remove-RevitAddinAll; Write-Log '  Đã gỡ add-in Revit.' } catch {}
  $desk = [Environment]::GetFolderPath('Desktop'); $progs = [Environment]::GetFolderPath('Programs')
  foreach ($l in "$desk\$($script:AppName).lnk", "$progs\$($script:AppName).lnk", "$desk\Gemini CAD AI.lnk", "$desk\Steve AI.lnk", "$progs\Steve AI.lnk", "$desk\Steve CAD-AI Connect.lnk", "$progs\Steve CAD-AI Connect.lnk") { Remove-Item $l -Force -ErrorAction SilentlyContinue }
  try { Remove-CadAddon; Write-Log "  Đã gỡ lệnh STEVEAI khỏi ZWCAD/AutoCAD (Startup Suite)." } catch { Write-Log "  Lỗi gỡ STEVEAI: $($_.Exception.Message)" 'error' }
  Remove-Item "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\$($script:AppId)" -Recurse -Force -ErrorAction SilentlyContinue
  if (Test-Path $script:AppHome) { Remove-Item $script:AppHome -Recurse -Force -ErrorAction SilentlyContinue; Write-Log "  Đã xóa $script:AppHome" }
  Remove-OldInstalls
  Write-Log "  Thư mục $script:Workspace (có .env chứa API key) được giữ lại, xóa tay nếu muốn."
  Write-Log "ĐÃ GỠ XONG." 'ok'
}

# Talks MCP over stdio to one server: handshake, list tools, optionally call one tool.
function Test-McpServer($spec, [string]$call = '', [int]$timeoutSec = 60) {
  $psi = New-Object Diagnostics.ProcessStartInfo
  $psi.FileName = $spec.command
  $psi.Arguments = ($spec.args | ForEach-Object { "`"$_`"" }) -join ' '
  $psi.WorkingDirectory = $spec.cwd
  $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
  $psi.RedirectStandardInput = $true; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
  $psi.EnvironmentVariables['PYTHONIOENCODING'] = 'utf-8'
  # .NET Framework writes Console.InputEncoding's preamble to the child's stdin at start; with the
  # system UTF-8 code page that is a BOM, which breaks the first JSON-RPC message. Use UTF-8 without BOM.
  $oldIn = $null
  try { $oldIn = [Console]::InputEncoding; [Console]::InputEncoding = $script:Utf8 } catch {}
  try { $p = [Diagnostics.Process]::Start($psi) } finally { if ($oldIn) { try { [Console]::InputEncoding = $oldIn } catch {} } }
  $null = $p.StandardError.ReadToEndAsync()
  $w = New-Object IO.StreamWriter($p.StandardInput.BaseStream, $script:Utf8)
  $rd = New-Object IO.StreamReader($p.StandardOutput.BaseStream, $script:Utf8)
  $send = { param($o) $w.WriteLine(($o | ConvertTo-Json -Depth 20 -Compress)); $w.Flush() }
  # wait for the response with this id; skip notifications and log messages
  $recv = {
    param($id)
    $end = (Get-Date).AddSeconds($timeoutSec)
    while ((Get-Date) -lt $end) {
      $t = $rd.ReadLineAsync()
      while (-not $t.IsCompleted -and (Get-Date) -lt $end) { Start-Sleep -Milliseconds 100; Invoke-UiPump }
      if (-not $t.IsCompleted -or $null -eq $t.Result) { break }
      try { $o = $t.Result | ConvertFrom-Json } catch { continue }
      if ($o.PSObject.Properties['id'] -and $o.id -eq $id) { return $o }
    }
    throw "server không trả lời"
  }
  try {
    & $send @{ jsonrpc = '2.0'; id = 1; method = 'initialize'; params = @{ protocolVersion = '2025-06-18'; capabilities = @{}; clientInfo = @{ name = 'steve-cad-ai-test'; version = '1' } } }
    $null = & $recv 1
    & $send @{ jsonrpc = '2.0'; method = 'notifications/initialized' }
    & $send @{ jsonrpc = '2.0'; id = 2; method = 'tools/list' }
    $tools = @((& $recv 2).result.tools)
    $res = @{ tools = $tools.Count; text = '' }
    if ($call) {
      & $send @{ jsonrpc = '2.0'; id = 3; method = 'tools/call'; params = @{ name = $call; arguments = @{} } }
      $o = & $recv 3
      $res.text = if ($o.error) { 'LỖI: ' + $o.error.message } else { (@($o.result.content) | ForEach-Object { $_.text }) -join ' ' }
    }
    return $res
  } finally {
    try { $w.Close() } catch {}
    $p.WaitForExit(2000) | Out-Null; if (-not $p.HasExited) { $p.Kill() }
  }
}

# After connecting: does every server start and answer? (handshake only, the CAD need not be open). Returns @(@{ cad; ok; tools; error })
function Test-Servers([string[]]$Cads) {
  return @(foreach ($c in $Cads) {
    Write-Log "[$($script:CadLabel[$c])] kiểm tra kết nối..."
    if ($env:STEVECAD_DRYRUN) {
      if ($env:STEVECAD_DRYSTEP) { Start-Sleep -Milliseconds ([int]$env:STEVECAD_DRYSTEP) }
      @{ cad = $c; ok = ($env:STEVECAD_DRYFAIL -ne 'test'); tools = 1; error = 'server không trả lời' }; continue
    }
    try {
      $n = (Test-McpServer (Get-ServerSpec $c) '' 60).tools
      Write-Log "  Máy chủ $($script:CadLabel[$c]) chạy tốt, $n công cụ." 'ok'
      @{ cad = $c; ok = ($n -gt 0); tools = $n; error = 'server không có công cụ nào' }
    } catch { Write-Log "  Lỗi: $($script:CadLabel[$c]): $($_.Exception.Message)" 'error'; @{ cad = $c; ok = $false; tools = 0; error = $_.Exception.Message } }
  })
}

function Invoke-Test([string[]]$Cads) {
  Write-Log "== KIỂM TRA" 'title'
  foreach ($c in $Cads) {
    try {
      $spec = Get-ServerSpec $c
      if (-not (Test-Path $spec.command) -or ($spec.args -and -not (Test-Path $spec.args[0]))) { Write-Log "[$($script:CadLabel[$c])] chưa cài - bấm Connect trước." 'warn'; continue }
      $proc = @{ zwcad = 'ZWCAD'; adscivil = 'ZWCAD'; autocad = 'acad'; revit = 'Revit' }[$c]
      $running = [bool]$(if ($proc) { Get-Process $proc -ErrorAction SilentlyContinue })
      $call = if (-not $running) { '' } elseif ($c -eq 'adscivil') { 'get_drawing_info' } else { 'info' }
      $r = Test-McpServer $spec $call
      Write-Log "[$($script:CadLabel[$c])] server chạy, $($r.tools) tool." 'ok'
      if (-not $running) { Write-Log "  $($script:CadLabel[$c]) chưa mở - mở phần mềm và một bản vẽ để thử đọc bản vẽ." 'warn' }
      elseif ($c -eq 'adscivil') { Write-Log ("  " + ($r.text -replace '\s+', ' ').Substring(0, [Math]::Min(220, ($r.text -replace '\s+', ' ').Length))) }
      else {
        try { $j = $r.text | ConvertFrom-Json } catch { $j = $null }
        if ($c -eq 'revit') {
          if ($j -and $j.document) { Write-Log "  Đọc được dự án $($j.document) (Revit $($j.revit))." 'ok' }
          else { Write-Log "  Chưa đọc được dự án: $($r.text)" 'warn' }
        }
        elseif ($j -and $j.drawing) { Write-Log "  Đọc được bản vẽ $(Split-Path $j.drawing -Leaf): $($j.modelspace_objects) đối tượng, layer hiện hành '$($j.current_layer)', đơn vị $($j.units)." 'ok' }
        else { Write-Log "  Chưa đọc được bản vẽ: $($r.text)" 'warn' }
      }
    } catch { Write-Log "[$($script:CadLabel[$c])] lỗi: $($_.Exception.Message)" 'error' }
  }
}
