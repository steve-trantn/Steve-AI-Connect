<#
.SYNOPSIS
  Steve AI - mở cửa sổ làm việc với trợ lý AI (Claude Code / ChatGPT Codex / Antigravity),
  trỏ sẵn vào thư mục làm việc Steve-CAD-AI, đã nối với ZWCAD / AutoCAD / ADSCivil.

.DESCRIPTION
  Gọi từ shortcut "Steve AI", từ lệnh STEVEAI trong ZWCAD/AutoCAD, hoặc từ Steve AI Connect.
    -Client claudecode|codex|antigravity   (mặc định: trợ lý đã chọn trong Steve AI Connect)
    -Skill <tên skill>                (mở và chạy ngay skill, ví dụ cong-3d)
#>
param([string]$Client = '', [string]$Skill = '', [switch]$Info, [switch]$Prepare, [switch]$Resume, [switch]$SendErrors)   # -Info / -Prepare: JSON for the chat panel (chat\SteveAIChat.cs)
. (Join-Path $PSScriptRoot 'core.ps1')
. (Join-Path $PSScriptRoot 'account.ps1')
. (Join-Path $PSScriptRoot 'report.ps1')
if ($SendErrors) { [void](Send-ErrorReports); exit 0 }
$script:LogSink = { param($m, $lvl) }
if ($Info -or $Prepare) { [Console]::OutputEncoding = New-Object Text.UTF8Encoding $false }

function Show-Msg([string]$m) {
  if ($Info -or $Prepare) { [Console]::Out.Write((@{ error = $m } | ConvertTo-Json -Compress)); return }   # the chat panel shows it itself
  Add-Type -AssemblyName System.Windows.Forms
  # crisp text on screens scaled 125-200 % (else Windows stretches the box as a picture)
  try { if (-not ('SteveAI.MsgDpi' -as [type])) { Add-Type -Namespace SteveAI -Name MsgDpi -MemberDefinition '[DllImport("user32.dll")] public static extern bool SetProcessDPIAware();' }; [void][SteveAI.MsgDpi]::SetProcessDPIAware() } catch {}
  [void][Windows.Forms.MessageBox]::Show($m, 'Steve AI', 'OK', 'Information')
}

try {
  # the chat window (it calls this script back with -Info / -Prepare). Terminal window when it cannot run, or when the user prefers it.
  if (-not ($Info -or $Prepare) -and (Test-ChatWindow)) {
    $chatExe = Get-ChatExe
    if (-not $Client -and -not $Skill) {
      $open = @(Get-Process SteveAIChat -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne [IntPtr]::Zero })[0]
      if ($open) { [void](New-Object -ComObject WScript.Shell).AppActivate($open.Id); exit 0 }   # already open: bring it to the front
    }
    $ca = @()
    if ($Client) { $ca += '-Client', ($Client -replace '[^\w\-]', '') }
    if ($Skill) { $ca += '-Skill', ($Skill -replace '[^\w\-]', '') }
    if ($ca) { Start-Process $chatExe -ArgumentList $ca } else { Start-Process $chatExe }
    exit 0
  }
  $exe = @{ claudecode = (Find-Exe 'claude'); codex = (Find-Codex); antigravity = (Find-Exe 'agy') }
  if ($Info) {
    $o = @{ default = [string](Get-Setting 'DefaultAI' ''); skills = @(Get-SkillList | Where-Object { -not $_.hide } | ForEach-Object { @{ name = $_.name; title = $_.title; description = $_.description } })
      clients = @($script:LaunchClients | ForEach-Object { @{ id = $_; label = $script:ClientLabel[$_]; ok = [bool]$exe[$_] } }) }
    [Console]::Out.Write(($o | ConvertTo-Json -Depth 5 -Compress)); exit 0
  }
  $Client = $Client.Trim().ToLower()
  $asked = [bool]$Client
  if (-not $Client) { $Client = [string](Get-Setting 'DefaultAI' '') }
  if ($Client -eq 'gemini') { $Client = 'antigravity' }   # Gemini CLI was dropped (v1.13): Antigravity serves Gemini now
  if (-not $Client -or -not $exe[$Client]) {
    $Client = @($script:LaunchClients | Where-Object { $exe[$_] } | Select-Object -First 1)[0]
  }
  if (-not $Client) {
    Show-Msg "Máy chưa có trợ lý AI dạng cửa sổ lệnh (Claude Code, ChatGPT Codex hoặc Antigravity).`n`nMở Steve AI Connect và tích phần mềm rồi bấm 'Kết nối' ở bước 1.`n`nHỗ trợ: $($script:Contact)"
    exit 1
  }
  New-Item -ItemType Directory -Force $script:Workspace | Out-Null

  # first message: run the skill. Claude Code has native skills (/name); the others read it via get_skill.
  $prompt = ''
  if ($Skill) {
    $Skill = ($Skill -replace '[^\w\-]', '')
    $prompt = if ($Client -eq 'claudecode') { "/$Skill" }
              else { "Dùng skill $Skill`: gọi tool get_skill với name=$Skill của server CAD đang nối, đọc hướng dẫn rồi làm theo từng bước. Hỏi tôi những thông tin còn thiếu trước khi vẽ." }
  }
  $args0 = @()
  # codex.exe bundled with the Codex desktop app (Microsoft Store) has no local CLI package and
  # stops with "no complete local package" unless it runs without the background server
  if ($Client -eq 'codex' -and $exe.codex -match '\\WindowsApps\\') { $args0 += '--no-daemon' }
  # continue an earlier conversation: the assistant shows its own list (Claude Code, Codex)
  if ($Resume -and $Client -eq 'claudecode') { $args0 += '--resume' }
  if ($Resume -and $Client -eq 'codex') { $args0 = @('resume') + $args0 }
  if ($Resume -and $Client -eq 'antigravity') { $args0 += '--continue' }
  if ($prompt) { $args0 += $(if ($Client -eq 'antigravity') { @('-i', $prompt) } else { @($prompt) }) }

  $title = "Steve AI - $($script:ClientLabel[$Client])" + $(if ($Skill) { " - $Skill" } else { '' })
  # Write the command into a .cmd file and open that: passing paths with spaces (Codex lives in
  # C:\Program Files\WindowsApps) through wt.exe loses the quotes. Windows 11 opens .cmd files in
  # the default terminal (Windows Terminal), older Windows in a console window.
  $q = { param($s) '"' + ($s -replace '%', '%%' -replace '"', '""') + '"' }
  $line = { param($a) $l = (@($exe[$Client]) + $a | ForEach-Object { & $q $_ }) -join ' '; if ($exe[$Client] -match '\.(cmd|bat)$') { "call $l" } else { $l } }
  $run = @(& $line $args0)
  # Codex can stop with "failed to open daemon process: Access is denied" when Windows blocks its
  # background server: start it once more without that server (the screen cannot be read, so on any error)
  if ($Client -eq 'codex' -and $args0 -notcontains '--no-daemon') {
    $again = if ($Resume) { @('resume', '--no-daemon') + @($args0 | Select-Object -Skip 1) } else { @('--no-daemon') + $args0 }
    $run += 'if not errorlevel 1 goto :eof', 'echo.', 'echo Codex dung vi loi. Dang mo lai, khong dung tien trinh nen...', (& $line $again)
  }
  $runDir = Join-Path $script:AppHome 'run'
  New-Item -ItemType Directory -Force $runDir | Out-Null
  $bat = Join-Path $runDir "SteveAI-$Client.cmd"
  $body = @(
    '@echo off', 'chcp 65001 >nul', "title $title", "cd /d `"$($script:Workspace)`"") + $run + @(
    'if errorlevel 1 (', '  echo.', "  echo Tro ly AI dung voi loi. Can ho tro: $((ConvertTo-Ascii $script:Contact) -replace '\|', '-')", '  pause', ')'
  ) -join "`r`n"
  [IO.File]::WriteAllText($bat, $body + "`r`n", $script:Utf8)
  # no Claude account yet: the sign-up page opens in the browser, beside the sign-in screen
  if ($Client -eq 'claudecode' -and -not $env:STEVECAD_DRYRUN -and -not $env:STEVECAD_SELFTEST) { [void](Open-ClaudeSignup $exe.claudecode) }
  if ($Prepare) { [Console]::Out.Write((@{ bat = $bat; dir = $script:Workspace; client = $Client; label = $script:ClientLabel[$Client] } | ConvertTo-Json -Compress)); exit 0 }
  # the first time an assistant opens in its own window: the Vietnamese steps for its English sign-in screens
  $seen = @(Get-Setting 'GuideShown' @())
  if ($seen -notcontains $Client -and -not $env:STEVECAD_DRYRUN -and -not $env:STEVECAD_SELFTEST) {
    Show-Msg ("Lần đầu mở $($script:ClientLabel[$Client]): cần đăng nhập tài khoản.`n`n" + (Get-LoginGuide $Client) + "`n`nĐăng nhập xong, gõ yêu cầu bằng tiếng Việt.")
    Set-Setting 'GuideShown' @(@($seen) + $Client)
  }
  Start-Process $bat -WorkingDirectory $script:Workspace
} catch {
  Add-ErrorLog 'launcher' $_.Exception.Message $_.ScriptStackTrace
  Show-Msg "Không mở được cửa sổ AI: $($_.Exception.Message)`n`nHỗ trợ: $($script:Contact)"
  exit 1
}
