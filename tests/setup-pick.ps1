# Setup with a picked list: only the ticked programs are connected; -Detect lists what is on the PC (also Revit).
# Sandboxed (fake Revit folder, APPDATA/LOCALAPPDATA/USERPROFILE in a temp folder, DRYRUN): nothing of this PC changes.
# Run: powershell -ExecutionPolicy Bypass -File tests\setup-pick.ps1
$ErrorActionPreference = 'Stop'
$tmp = Join-Path $env:TEMP 'setup-pick-test'; Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force "$tmp\fake\Revit 2026", "$tmp\roaming", "$tmp\local", "$tmp\home" | Out-Null
'x' | Set-Content "$tmp\fake\Revit 2026\Revit.exe"
$env:APPDATA = "$tmp\roaming"; $env:LOCALAPPDATA = "$tmp\local"; $env:USERPROFILE = "$tmp\home"
$env:STEVECAD_REVITDIRS = "2026=$tmp\fake\Revit 2026"; $env:STEVECAD_DRYRUN = '1'
. (Join-Path (Split-Path $PSScriptRoot) 'app\core.ps1')
$script:LogSink = { param($m, $l) }
$fail = 0
function Check($name, $ok) { if ($ok) { "PASS  $name" } else { "FAIL  $name"; $script:fail++ } }
$d = @(Get-DetectedSoftware)
Check 'detect: Revit nằm trong danh sách' (@($d | Where-Object { $_.cad -eq 'revit' }).Count -eq 1)
Check 'detect: có nhãn và thông tin' ($d[-1].label -and $d[-1].info)
Check 'detect: Office luôn có (làm với file)' (@($d | Where-Object { $_.cad -eq 'office' }).Count -eq 1)
$r3 = Invoke-Setup @('office')
Check 'setup chọn Office: có trong kết quả dù không có chương trình để mở' ((@($r3.cads | ForEach-Object { $_.cad }) -join ',') -eq 'office')
$r = Invoke-Setup @('revit')
Check 'setup chọn Revit: chỉ Revit được nối' ((@($r.cads | ForEach-Object { $_.cad }) -join ',') -eq 'revit')
$r2 = Invoke-Setup @()
Check 'setup không có danh sách: mọi phần mềm tìm thấy (tương thích lệnh cũ)' (@($r2.cads).Count -ge 1 -and 'revit' -in @($r2.cads | ForEach-Object { $_.cad }))
Check 'setup không có danh sách: không tự nối Office' ('office' -notin @($r2.cads | ForEach-Object { $_.cad }))
Check 'Get-CadProcess office: rỗng (không phải mọi tiến trình)' (@(Get-CadProcess 'office').Count -eq 0)
$r4 = Invoke-Setup @('revit') @('codex', 'antigravity')
Check 'setup chọn 2 trợ lý (v1.13.2): cả hai được cài và nối' ('codex' -in @($r4.clients) -and 'antigravity' -in @($r4.clients))
Check 'Find-Python nhận tham số bản con' ((Get-Command Find-Python).Parameters.ContainsKey('Minor'))
if ($fail) { "FAILED: $fail"; exit 1 } else { '=== ALL PASSED ===' }
