<#
.SYNOPSIS
  Steve AI Connect - kết nối ZWCAD, AutoCAD, ADSCivil với Claude, ChatGPT (Codex), Antigravity (Gemini) qua MCP.

.DESCRIPTION
  Không tham số: mở giao diện (chọn CAD + trợ lý AI, Kết nối / Kiểm tra / Ngắt kết nối, mở Steve AI, xem danh sách tool).
  Dòng lệnh (cho IT):
    -Connect | -Disconnect | -Test | -Uninstall
    -Cad zwcad,autocad,adscivil,revit  (mặc định: những phần mềm có trên máy)
    -Client claude,claudecode,codex,antigravity   (mặc định: những trợ lý có trên máy)
    -Ads2026                            (ADSCivil 2026 tự nạp trợ lý ADSAI)
    -GeminiKey <key>
    -AllowScript / -AllowScript:$false  (cho AI chạy script Python trong ZWCAD/AutoCAD - nâng cao)
    -Launch zwcad|autocad|adscivil|revit [-CadVersion <chữ trong tên bản, ví dụ 2026>]   khởi động CAD; nhiều bản thì hỏi chọn
    -ListVersions                        liệt kê các bản CAD đã cài
    -Detect                              liệt kê phần mềm có trên máy (JSON, Setup.exe dùng để cho khách tích chọn)
    -Setup [-Cad a,b]                    cài không cần cửa sổ (Setup.exe dùng): nối các phần mềm đã chọn (không có -Cad = mọi phần mềm tìm thấy) với các trợ lý đã có;
                                         đăng ký và chọn trợ lý làm trong khung chat của CAD
#>
param(
  [switch]$Connect, [switch]$Disconnect, [switch]$Test, [switch]$Uninstall,
  [string[]]$Cad, [string[]]$Client, [switch]$Ads2026, [string]$GeminiKey = '', [switch]$AllowScript,
  [string]$Launch = '', [string]$CadVersion = '', [switch]$ListVersions, [switch]$FirstRun, [switch]$Setup, [switch]$Detect,
  [ValidateSet('', 'home', 'share', 'feature', 'diag', 'help', 'update', 'options')][string]$Open = ''   # used by the CAD ribbon
)
. (Join-Path $PSScriptRoot 'core.ps1')
. (Join-Path $PSScriptRoot 'account.ps1')
. (Join-Path $PSScriptRoot 'report.ps1')
Get-ChildItem $script:Root -Recurse -File -ErrorAction SilentlyContinue | Unblock-File -ErrorAction SilentlyContinue

# ======================= Setup.exe (no window) =======================
# Every line on stdout is progress for the Setup window; the last one is "@@DONE {json}".
if ($Detect) {
  $out = New-Object IO.StreamWriter ([Console]::OpenStandardOutput()), (New-Object Text.UTF8Encoding $false)
  $out.WriteLine('@@DETECT ' + (ConvertTo-Json -InputObject @(Get-DetectedSoftware) -Compress))
  $out.WriteLine('@@AI ' + (ConvertTo-Json -InputObject @(Get-DetectedAi) -Compress)); $out.Flush()
  exit 0
}
if ($Setup) {
  $out = New-Object IO.StreamWriter ([Console]::OpenStandardOutput()), (New-Object Text.UTF8Encoding $false)
  $out.AutoFlush = $true
  $script:LogSink = { param($m, $lvl) if ($m -and $lvl -ne 'detail') { $out.WriteLine(($m -replace '\s+', ' ').Trim()) } }
  $code = 0; $res = @{ cads = @(); clients = @(); errors = 1 }
  try { $only = @($Cad -split ',' | ForEach-Object { $_.Trim().ToLower() } | Where-Object { $_ }); $inst = @($Client -split ',' | ForEach-Object { $_.Trim().ToLower() } | Where-Object { $_ -in $script:LaunchClients }); $res = Invoke-Setup $only $inst; if ($res.errors) { $code = 1 } }
  catch {
    Write-Log "LỖI: $($_.Exception.Message)" 'error'; Add-ErrorLog 'setup' $_.Exception.Message $_.ScriptStackTrace; $code = 1
    if ($script:SetupRes) { $res = $script:SetupRes; $res.errors++ }   # keep the programs found: the window must not say none was chosen
  }
  $res.version = [string]$script:Version
  $out.WriteLine('@@DONE ' + ($res | ConvertTo-Json -Depth 5 -Compress))
  exit $code
}

# ======================= command line =======================
if ($Connect -or $Disconnect -or $Test -or $Uninstall -or $Launch -or $ListVersions) {
  try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch {}
  $script:LogSink = {
    param($m, $lvl)
    $col = @{ ok = 'Green'; warn = 'Yellow'; error = 'Red'; title = 'Cyan'; detail = 'DarkGray' }[$lvl]
    if ($col) { Write-Host $m -ForegroundColor $col } else { Write-Host $m }
  }
  $cs = Get-CadStatus; $ks = Get-ClientStatus
  if (-not $Cad)    { $Cad    = @($script:CadListAll | Where-Object { $cs[$_].ok -and $_ -ne 'office' }) }   # Office only when named: -Cad office
  if (-not $Client) { $Client = @($script:ClientList | Where-Object { $ks[$_].ok }) }
  $Cad = @($Cad -split ',' | ForEach-Object { $_.Trim().ToLower() } | Where-Object { $_ })
  $Client = @($Client -split ',' | ForEach-Object { $_.Trim().ToLower() } | Where-Object { $_ })
  $code = 0
  if ($PSBoundParameters.ContainsKey('AllowScript')) { Set-Setting 'AllowScript' ([bool]$AllowScript) }
  try {
    if ($ListVersions) {
      foreach ($c in $script:CadListAll) { Write-Log $script:CadLabel[$c] 'title'; Get-CadLaunchers $c | ForEach-Object { Write-Log "  $($_.label)   $($_.file)" } }
    }
    if ($Launch) {
      $c = $Launch.Trim().ToLower(); $list = @(Get-CadLaunchers $c)
      if (-not $list) { throw "Không tìm thấy $Launch trên máy." }
      if ($CadVersion) {
        $same = @($list | Where-Object { $_.label -eq $CadVersion })   # the exact name (Setup.exe) before a part of it
        $list = @(if ($same) { $same } else { $list | Where-Object { $_.label -like "*$CadVersion*" } })   # @(): one hit stays a list
        if (-not $list) { throw "Không có bản nào khớp '$CadVersion'." }
      }
      $pick = $list[0]
      if ($list.Count -gt 1 -and [Environment]::UserInteractive -and -not [Console]::IsInputRedirected) {
        for ($i = 0; $i -lt $list.Count; $i++) { Write-Log "  $($i + 1). $($list[$i].label)" }
        $n = Read-Host "Chọn bản [1-$($list.Count)] (Enter = 1)"
        if ($n -match '^\d+$' -and [int]$n -ge 1 -and [int]$n -le $list.Count) { $pick = $list[[int]$n - 1] }
      }
      Start-Cad $c $pick.id
    }
    if ($Uninstall)  { Invoke-Uninstall }
    elseif ($Disconnect) { Invoke-Disconnect $Cad $Client ([bool]$Ads2026) }
    elseif ($Connect) {
      # the email code needs a person: an unattended install gets the trial, the window asks to register later
      if (-not (Test-AccessOk)) {
        if (Get-Setting 'TrialStart' '') { throw "Hết thời gian dùng tạm. Mở $($script:AppName) để đăng ký (miễn phí) rồi chạy lại." }
        Start-Trial; Write-Log "Chưa đăng ký: được dùng tạm $($script:TrialDays) ngày. Mở $($script:AppName) để đăng ký (miễn phí)." 'warn'
      }
      if (-not (Invoke-Connect $Cad $Client ([bool]$Ads2026) $GeminiKey)) { $code = 1 }
    }
    if ($Test) { Invoke-Test $Cad }
  } catch { Write-Log "LỖI: $($_.Exception.Message)" 'error'; Add-ErrorLog 'cli' $_.Exception.Message $_.ScriptStackTrace; $code = 1 }
  exit $code
}

# ======================= GUI =======================
# One window per installed build: a second start (shortcut, or -Open from a CAD button) hands its request to the window that
# is already open (gui.ps1 reads the file). The names carry the build, so a window left over from an older build, which still
# runs the old code, never takes a request.
function Get-BuildStamp {
  $t = $PSScriptRoot.ToLower()
  foreach ($n in 'SteveCADConnect.ps1', 'gui.ps1', 'update.ps1', 'core.ps1') { try { $t += '|' + [IO.File]::GetLastWriteTimeUtc((Join-Path $PSScriptRoot $n)).Ticks } catch {} }
  return (Get-Sha256 ([Text.Encoding]::UTF8.GetBytes($t))).Substring(0, 16)
}
$script:BuildStamp = Get-BuildStamp
$script:OpenNext = $Open
$script:OpenFile = Join-Path $script:AppHome "open-request-$($script:BuildStamp).txt"
$mutexName = "Local\SteveAIConnectWindow-$($script:BuildStamp)"
$ask = $Open
if (-not $ask -and -not ($FirstRun -or $env:STEVECAD_SELFTEST -or $env:STEVECAD_SNAPSHOT)) { $ask = 'home' }   # plain second start
if ($ask) {
  $running = $null
  try { $running = [Threading.Mutex]::OpenExisting($mutexName) } catch {}
  if ($running) {
    $running.Dispose()
    try {
      Add-Type -Namespace SteveCad -Name Fg -MemberDefinition '[DllImport("user32.dll")] public static extern bool AllowSetForegroundWindow(int pid);'
      [void][SteveCad.Fg]::AllowSetForegroundWindow(-1)
    } catch {}
    try {
      [IO.File]::WriteAllText($script:OpenFile, $ask)
      for ($i = 0; $i -lt 100 -and (Test-Path $script:OpenFile); $i++) { Start-Sleep -Milliseconds 100 }
      if (Test-Path $script:OpenFile) {
        Remove-Item $script:OpenFile -Force
        Add-Type -AssemblyName System.Windows.Forms
        [void][Windows.Forms.MessageBox]::Show('Steve AI Connect đang mở và đang bận hoặc chờ bạn trả lời một câu hỏi. Chuyển sang cửa sổ đó rồi thử lại.', $script:AppName, 'OK', 'Information')
      }
    } catch { Add-ErrorLog 'open' $_.Exception.Message $_.ScriptStackTrace }
    exit 0
  }
}
Remove-Item (Join-Path $script:AppHome 'open-request*.txt') -Force -ErrorAction SilentlyContinue
$script:WindowMutex = New-Object Threading.Mutex $false, $mutexName   # lives as long as this window
# started by Setup.exe: create the desktop / Start-menu shortcuts and the Apps entry right away
# (done once the window is up, see gui.ps1: drawing the icon before the GUI turns on DPI awareness makes Windows keep 96 dpi)
$script:FirstRun = [bool]$FirstRun
. (Join-Path $PSScriptRoot 'gui.ps1')
