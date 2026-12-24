# Setup.exe windows, without installing anything: compiles build\SteveCADSetup.cs + app\ui.cs with the options of build-exe.ps1 (payload = app\ only),
# builds the picker, the progress and the final window by reflection and checks them.  powershell -ExecutionPolicy Bypass -File tests\setup-window.ps1 [-Shots <folder>]
param([string]$Root = (Split-Path $PSScriptRoot), [string]$Shots = '', [string]$Scale = '')   # Setup has one theme (light)
try { [Console]::OutputEncoding = New-Object Text.UTF8Encoding $false } catch {}
$ErrorActionPreference = 'Stop'; $fail = 0
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
$tmp = Join-Path ([IO.Path]::GetTempPath()) "steveai-setupwin-$PID"; New-Item -ItemType Directory -Force $tmp | Out-Null
$fw = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319'
$src = "$tmp\s.cs"; [IO.File]::WriteAllText($src, [IO.File]::ReadAllText("$Root\build\SteveCADSetup.cs").Replace('@VERSION@', '9.9.9'), (New-Object Text.UTF8Encoding $true))
Add-Type -AssemblyName System.IO.Compression.FileSystem; Add-Type -AssemblyName System.IO.Compression
$z = [IO.Compression.ZipFile]::Open("$tmp\p.zip", 'Create'); Get-ChildItem "$Root\app" -Recurse -File | ForEach-Object { [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($z, $_.FullName, $_.FullName.Substring($Root.TrimEnd('\').Length + 1).Replace('\', '/')) }; $z.Dispose()
& "$fw\csc.exe" /nologo /target:winexe "/out:$tmp\s.exe" "/reference:$fw\System.IO.Compression.dll" "/reference:$fw\System.IO.Compression.FileSystem.dll" /reference:System.Windows.Forms.dll /reference:System.Drawing.dll "/reference:$fw\System.Web.Extensions.dll" "/resource:$tmp\p.zip,payload.zip" $src "$Root\app\ui.cs"
if ($LASTEXITCODE) { Write-Host 'FAIL  Setup.exe không biên dịch được'; exit 1 }
$asm = [Reflection.Assembly]::Load([IO.File]::ReadAllBytes("$tmp\s.exe")); $pt = $asm.GetType('Program'); $any = [Reflection.BindingFlags]'Static,NonPublic,Public'
[void]$asm.GetType('SteveCad.Win').GetMethod('SetProcessDPIAware').Invoke($null, @()); [Windows.Forms.Application]::EnableVisualStyles()
$g = [Drawing.Graphics]::FromHwnd([IntPtr]::Zero); $dpi = $g.DpiX / 96; $g.Dispose(); if ($Scale) { $dpi = [double]::Parse($Scale, [Globalization.CultureInfo]::InvariantCulture) }; $pt.GetField('K', $any).SetValue($null, [float]$dpi)
function Raw($a) { $o = New-Object object[] $a.Count; for ($i = 0; $i -lt $a.Count; $i++) { if ($null -ne $a[$i]) { $o[$i] = $a[$i].PSObject.BaseObject } }; return , $o }   # reflection does not accept PowerShell's wrappers
function Call($name, [object[]]$a) { return $pt.GetMethod($name, $any).Invoke($null, (Raw $a)) }
function Dict($h) { $d = New-Object 'Collections.Generic.Dictionary[string,object]'; foreach ($k in $h.Keys) { $d[$k] = $h[$k] }; return $d }
function List($items) { $l = New-Object 'Collections.Generic.List[Collections.Generic.Dictionary[string,object]]'; foreach ($i in $items) { $l.Add((Dict $i)) }; return , $l }
function Check($name, [scriptblock]$t) { try { & $t; Write-Host "PASS  $name" } catch { Write-Host "FAIL  $name : $($_.Exception.Message)"; $script:fail++ } }
function Eq($a, $b) { if ("$a" -ne "$b") { throw "có '$a', cần '$b'" } }
function Show-Off($f) { $f.StartPosition = 'Manual'; $f.Left = -6000; $f.Top = -6000; $f.ShowInTaskbar = $false; $f.Show(); [Windows.Forms.Application]::DoEvents() }   # controls draw only once shown: far outside the screen
function Shot($f, $n) { if ($Shots) { Show-Off $f; New-Item -ItemType Directory -Force $Shots | Out-Null; $b = New-Object Drawing.Bitmap $f.Width, $f.Height; $f.DrawToBitmap($b, (New-Object Drawing.Rectangle 0, 0, $f.Width, $f.Height)); $b.Save((Join-Path $Shots "$n.png")); $b.Dispose(); $f.Hide() } }
function Picker($found, $ais, $eula = $null) { $a = Raw @($found, $ais, $Root, $eula, $null, $null, $null); $f = $pt.GetMethod('BuildPicker', $any).Invoke($null, $a); [void]$f.Handle; return @{ f = $f; cads = $a[4]; ais = $a[5]; report = $a[6]; ok = $f.AcceptButton } }
function Fits($f) {   # every label shows all its text, nothing leaves the window
  foreach ($l in $f.Controls) { if ($l.Left -lt 0) { continue }; if ($l.Right -gt $f.ClientSize.Width -or $l.Bottom -gt $f.ClientSize.Height) { throw "tràn: $($l.Text)" }
    if ($l -is [Windows.Forms.Label]) { $h = [Windows.Forms.TextRenderer]::MeasureText($l.Text, $l.Font, (New-Object Drawing.Size $l.Width, 0), [Windows.Forms.TextFormatFlags]::WordBreak).Height; if ($h -gt $l.Height + 2) { throw "cắt chữ: $($l.Text)" } } } }
$cad = @(@{ cad = 'zwcad'; label = 'ZWCAD 2026'; info = 'ZWCAD 2026'; running = $true }, @{ cad = 'autocad'; label = 'AutoCAD 2026'; info = '' }, @{ cad = 'adscivil'; label = 'ADSCivil 2027'; info = '' }, @{ cad = 'revit'; label = 'Revit 2027'; info = '' })
foreach ($c in $cad) { $q = Join-Path $env:TEMP "SteveAI-logos\cad-$($c.cad).png"; if (Test-Path $q) { $c.icon = [string]::Copy($q) } }   # pictures of the last detection on this PC, when there are any
$ai0 = @(@{ id = 'claudecode'; label = 'Claude Code'; installed = $false }, @{ id = 'codex'; label = 'ChatGPT'; installed = $false }, @{ id = 'antigravity'; label = 'Antigravity'; installed = $false })
$ai1 = @(@{ id = 'codex'; label = 'ChatGPT'; installed = $false }, @{ id = 'claudecode'; label = 'Claude Code'; installed = $true })
Check 'mở ra: phần mềm đã chọn sẵn; một nút Cài đặt bấm được ngay' { $p = Picker (List $cad) (List $ai0); Eq ($p.cads.Invoke() -join ' ') 'zwcad autocad adscivil revit'; Eq $p.ok.Text 'Cài đặt'; Eq $p.ok.Enabled $true; Fits $p.f; Shot $p.f 'setup-chon' }
Check 'chưa có trợ lý nào: chọn sẵn Claude Code' { $p = Picker (List $cad) (List $ai0); Eq $p.ais.Invoke() 'claudecode' }
Check 'đã có trợ lý: không cài thêm, ô khoá' { $p = Picker (List $cad) (List $ai1); Eq $p.ais.Invoke() ''; $c = @($p.f.Controls | Where-Object { $_.Key -eq 'claudecode' })[0]; $c.Toggle(); Eq $c.Checked $true; Fits $p.f; Shot $p.f 'setup-chon-da-co-tro-ly' }
Check 'bỏ hết phần mềm: nút tắt' { $p = Picker (List @($cad[0])) (List $ai1); @($p.f.Controls | Where-Object { $_.Key -eq 'zwcad' })[0].Toggle(); Eq $p.ok.Enabled $false }
$eula = Call 'PayloadText' @('app/dieu-khoan.txt')
Check 'ĐIỀU KHOẢN nằm cùng màn cài: ô chưa tích, Cài đặt tắt tới khi tích' {
  Eq (Call 'EulaVersion' @(, $eula)) '2026-12-23'
  $p = Picker (List $cad) (List $ai0) $eula; $c = @{}; foreach ($x in $p.f.Controls) { if ($x.Name) { $c[$x.Name] = $x } }
  if ($c.agree.Checked -or $c.report.Checked -or $p.ok.Enabled) { throw 'tích sẵn' }; Fits $p.f; Shot $p.f 'setup-dieu-khoan'
  if ($p.f.Height -gt [Windows.Forms.Screen]::PrimaryScreen.WorkingArea.Height) { throw "cao quá màn hình: $($p.f.Height)" }
  $c.report.Checked = $true; Eq $p.ok.Enabled $false; $c.agree.Checked = $true; Eq $p.ok.Enabled $true; Eq $p.report.Invoke() $true; Shot $p.f 'setup-dieu-khoan-da-tich'; $c.agree.Checked = $false; Eq $p.ok.Enabled $false; if (-not $c.quit) { throw 'thiếu Thoát' } }
Check 'đã đồng ý phiên bản này: không hiện lại' { $p = Picker (List $cad) (List $ai0) $null; if (@($p.f.Controls | Where-Object { $_.Name -eq 'agree' }).Count) { throw 'còn hiện' }; Eq $p.ok.Enabled $true }
Check 'TÌM PHẦN MỀM và đọc lựa chọn cũ trước khi đồng ý: không ghi file nào' {
  $k = $env:LOCALAPPDATA, $env:APPDATA, $env:STEVECAD_DRYRUN; $sb = "$tmp\sb"; New-Item -ItemType Directory -Force "$sb\l", "$sb\a" | Out-Null
  try { $env:LOCALAPPDATA = "$sb\l"; $env:APPDATA = "$sb\a"; $env:STEVECAD_DRYRUN = '1'
    Eq (Call 'SavedEula' @()) ''; $a = Raw @("$env:WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe", "$sb\l\SteveCADConnect\tool", $null); $l = $pt.GetMethod('Detect', $any).Invoke($null, $a)
    if (-not $l.Count -or $a[2].Count -lt 3) { throw "không tìm thấy gì: $($l.Count) / $($a[2].Count)" }
    $w = @(Get-ChildItem $sb -Recurse -Force | Where-Object { $_.FullName -match 'SteveCADConnect' }); if ($w) { throw "đã ghi: $($w.FullName -join ' ')" }
    New-Item -ItemType Directory -Force "$sb\l\SteveCADConnect" | Out-Null; [IO.File]::WriteAllText("$sb\l\SteveCADConnect\settings.json", '{"EulaVersion":"2026-12-23"}'); Eq (Call 'SavedEula' @()) '2026-12-23'
    if (Test-Path "$sb\l\SteveCADConnect\tool") { throw 'đã giải nén' } } finally { $env:LOCALAPPDATA, $env:APPDATA, $env:STEVECAD_DRYRUN = $k } }
Check 'giới thiệu, phiên bản, tài khoản trả phí có ngay trên màn cài; không ghi tên, số điện thoại tác giả' { $p = Picker (List $cad) (List $ai0) $eula; $s = @($p.f.Controls | Where-Object { $_.Name -eq 'side' })[0]; $all = (@($s.Controls) + @($p.f.Controls) | ForEach-Object { $_.Text }) -join ' '
  foreach ($w in 'Phiên bản 9.9.9', 'không cần đăng ký', 'tài khoản trả phí', 'không cần quyền quản trị') { if ($all -notlike "*$w*") { throw "thiếu: $w" } }; foreach ($w in 'Steve Tran', '0987', 'Phát triển') { if ($all -like "*$w*") { throw "còn: $w" } }; Eq $s.Height $p.f.ClientSize.Height; Fits $s }
$none = New-Object 'Collections.Generic.List[string]'; $bad = New-Object 'Collections.Generic.List[string]'; $bad.Add('Lỗi: không tải được thư viện Python, kiểm tra mạng Internet rồi chạy lại bộ cài')
$js = '{"version":"v9.9.9","cads":[{"cad":"zwcad","label":"ZWCAD 2026"},{"cad":"revit","label":"Revit 2027"}],"clients":["claude","codex"]}'
function Words($f) { return ($f.Controls | ForEach-Object { $_.Text } | Where-Object { $_ }) -join '|' }
Check 'cài xong: chỉ báo thành công và nút Đóng; đóng là mở trợ lý' { $f = Call 'BuildDone' @($js, 0, $none); [void]$f.Handle; Eq (Words $f) 'Cài đặt thành công|Đóng'; Eq $f.AcceptButton.Text 'Đóng'; Eq $f.Tag 'ai'; Fits $f; Shot $f 'setup-xong' }
Check 'cài xong nhưng không có trợ lý chạy được: đóng thì thôi' { $f = Call 'BuildDone' @($js.Replace(',"codex"', ''), 0, $none); [void]$f.Handle; Eq (Words $f) 'Cài đặt thành công|Đóng'; Eq $f.Tag '' }
Check 'cài có lỗi: nêu lỗi và số hỗ trợ, không tự mở trợ lý' { $f = Call 'BuildDone' @($js, 1, $bad); [void]$f.Handle; $t = Words $f; if ($t -notlike '*thư viện Python*0987 779 228*') { throw $t }; Eq $f.Tag ''; Fits $f; Shot $f 'setup-loi' }
Check 'không có phần mềm nào: nói rõ, không tự mở trợ lý' { $f = Call 'BuildDone' @('{}', 0, $none); [void]$f.Handle; if ((Words $f) -notlike '*Chạy lại file cài*') { throw (Words $f) }; Eq $f.Tag ''; Fits $f }
Check 'màn hình thấp (1366x768, 125 %): nút Cài đặt vẫn nằm trong màn hình' { $lo = $pt.GetField('Low', $any); $lo.SetValue($null, [int]574)   # (768 - 50) / 1.25
  try { $p = Picker (List $cad) (List $ai0) $eula; $k = $pt.GetField('K', $any).GetValue($null); $h = $p.f.ClientSize.Height / $k; if ($h -gt 574 - 32) { throw "cao $h" }; Fits $p.f; Shot $p.f 'setup-man-thap' } finally { $lo.SetValue($null, [int]0) } }
Check 'cài đè: file bị khoá thì trả lại nguyên bản cũ; hết khoá thì cài được, dọn file thừa, giữ file lạ' {
  $d = "$tmp\un\tool"; New-Item -ItemType Directory -Force "$d\app", "$d\rieng" | Out-Null
  foreach ($n in 'app\core.ps1', 'app\gui.ps1', 'app\cu.txt', 'rieng\a.txt') { [IO.File]::WriteAllText("$d\$n", 'cu') }
  $l = [IO.File]::Open("$d\app\gui.ps1", 'Open', 'Read', 'None'); $threw = $false
  try { try { [void](Call 'Unpack' @($d)) } catch { $threw = $true } } finally { $l.Dispose() }
  Eq $threw $true; foreach ($n in 'app\core.ps1', 'app\gui.ps1', 'app\cu.txt', 'rieng\a.txt') { Eq ([IO.File]::ReadAllText("$d\$n")) 'cu' }; Eq @(Get-ChildItem "$d\app" -File).Count 3
  [void](Call 'Unpack' @($d)); if ([IO.File]::ReadAllText("$d\app\core.ps1") -eq 'cu' -or (Test-Path "$d\app\cu.txt")) { throw 'chưa thay' }; Eq ([IO.File]::ReadAllText("$d\rieng\a.txt")) 'cu'; Eq @(Get-ChildItem "$tmp\un").Count 1 }
Check 'dò phần mềm hỏng: khác với máy chưa có CAD' { $a = Raw @("$tmp\khong-co.exe", "$tmp\sb", $null); if ($null -ne $pt.GetMethod('Detect', $any).Invoke($null, $a)) { throw 'phải là null' } }
Check 'cửa sổ tiến độ' { $a = [object[]]@(, $null); $f = $pt.GetMethod('MakeSplash', $any).Invoke($null, $a); [void]$f.Handle; $a[0].Text = 'Đang tìm phần mềm trên máy…'; Fits $f; Shot $f 'setup-tien-do'; $f.Dispose() }
Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
Write-Host $(if ($fail) { "FAILED: $fail" } else { '=== ALL PASSED ===' }); exit $(if ($fail) { 1 } else { 0 })
