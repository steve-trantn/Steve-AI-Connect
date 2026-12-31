# Setup with a picked list: only the ticked programs are connected; -Detect lists what is on the PC (also Revit).
# Sandboxed (fake Revit folder, APPDATA/LOCALAPPDATA/USERPROFILE in a temp folder, DRYRUN): nothing of this PC changes.
# Run: powershell -ExecutionPolicy Bypass -File tests\setup-pick.ps1
try { [Console]::OutputEncoding = New-Object Text.UTF8Encoding $false } catch {}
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
Check 'detect: không còn Office' (-not @($d | Where-Object { $_.cad -eq 'office' }).Count)
$r = Invoke-Setup @('revit')
Check 'setup chọn Revit: chỉ Revit được nối' ((@($r.cads | ForEach-Object { $_.cad }) -join ',') -eq 'revit')
$r2 = Invoke-Setup @()
Check 'setup không có danh sách: mọi phần mềm tìm thấy (tương thích lệnh cũ)' (@($r2.cads).Count -ge 1 -and 'revit' -in @($r2.cads | ForEach-Object { $_.cad }))
Check 'setup không có danh sách: không tự nối Office' ('office' -notin @($r2.cads | ForEach-Object { $_.cad }))
$r4 = Invoke-Setup @('revit') @('codex', 'antigravity')
Check 'setup chọn 2 trợ lý (v1.13.2): cả hai được cài và nối' ('codex' -in @($r4.clients) -and 'antigravity' -in @($r4.clients))
# v1.16.1: a program Windows refuses to start ("Access is denied": Store app, antivirus) must not end the step with a bare .NET message
$rc = $null; $thrown = ''; try { $rc = Invoke-Exe "$tmp\fake" @('--version') -Quiet } catch { $thrown = $_.Exception.Message }
Check 'chương trình bị Windows chặn: trả mã lỗi, không dừng cả bước' (-not $thrown -and $rc -is [int] -and $rc -ne 0)
Check 'chương trình bị Windows chặn: lý do ghi tên chương trình' ((Get-ExeReason) -match 'fake')
Check 'Find-Python nhận tham số bản con' ((Get-Command Find-Python).Parameters.ContainsKey('Minor'))
# Claude sign-up page: opens once, only when Claude Code says nobody is signed in
$script:urls = @(); function Open-InChrome([string]$url) { $script:urls += $url }
foreach ($n in 'ANTHROPIC_API_KEY', 'ANTHROPIC_AUTH_TOKEN', 'CLAUDE_CODE_OAUTH_TOKEN') { [Environment]::SetEnvironmentVariable($n, $null) }
function FakeClaude($n, $body) { $f = "$tmp\$n.cmd"; [IO.File]::WriteAllText($f, "@echo off`r`n$body`r`n"); return $f }
$out = FakeClaude 'out' "echo { `"loggedIn`": false }`r`nexit /b 1"; $in = FakeClaude 'in' 'echo { "loggedIn": true }'; $old = FakeClaude 'old' "echo unknown command`r`nexit /b 1"
function Signup($exe) { $script:urls = @(); Set-Setting 'ClaudeSignupDone' $false; [void](Open-ClaudeSignup $exe); return $script:urls.Count }
Check 'đăng ký Claude: đã đăng nhập thì không mở' ((Signup $in) -eq 0)
Check 'đăng ký Claude: bản cũ không trả lời được thì không mở' ((Signup $old) -eq 0)
Check 'đăng ký Claude: file không chạy được thì không mở, không báo lỗi' ((Signup "$tmp\khong-co.exe") -eq 0)
Check 'đăng ký Claude: chưa đăng nhập thì mở đúng link' ((Signup $out) -eq 1 -and $script:urls[0] -eq $script:ClaudeSignupUrl)
[void](Open-ClaudeSignup $out); Check 'đăng ký Claude: chỉ mở một lần' ($script:urls.Count -eq 1)
if ($fail) { "FAILED: $fail"; exit 1 } else { '=== ALL PASSED ===' }
