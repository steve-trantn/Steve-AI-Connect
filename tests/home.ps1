# The one-screen window (gui.ps1): preselection, the one button through every state, menu, keyboard, text fits.
# Runs inside the real window (STEVECAD_REGTEST) in a sandbox with STEVECAD_DRYRUN; alone: tests\home-run.ps1. No server needed.
# STEVECAD_SHOTS = a folder: also saves a picture of every state.
$realOpen = ${function:Start-SteveAI}
$script:opened = @(); function script:Start-SteveAI([string]$Client = '', [string]$Skill = '') { $script:opened += "$Client|$Skill" }
function Pump([double]$sec, [scriptblock]$until = { $false }) { $e = [DateTime]::Now.AddSeconds($sec); while ([DateTime]::Now -lt $e -and -not (& $until)) { [Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 10 } }
function Shot($n) { if ($env:STEVECAD_SHOTS) { Save-Shot (Join-Path $env:STEVECAD_SHOTS "$n.png") } }
function PC($cads, $ais, $conn = @{}, $server = $true) {   # a made-up PC
  $v = @{ cad = @{}; ai = @{}; conn = @{}; server = $server; dir2026 = ''; ads26 = $false; on26 = $false }
  foreach ($c in $script:CadListAll) { $v.cad[$c] = @{ ok = ($c -in $cads); info = "$c 2026" } }
  foreach ($c in $script:ClientList) { $v.ai[$c] = @{ ok = ($c -in $ais); hint = '' }; $v.conn[$c] = @($conn[$c] | Where-Object { $_ }) }
  return $v
}
function Fresh($v) { $script:Touched = $false; $script:Failed = ''; $script:Phase = ''; $script:ShowOther = $false; $script:AiPick = ''; $script:OpenedAt = [DateTime]::MinValue; $script:opened = @(); Set-View $v }
function On { return (@($script:CadListAll | Where-Object { $chipCad[$_].Checked }) + '/' + @($script:ClientList | Where-Object { $chipAi[$_].Checked })) -join ' ' }
function Eq($a, $b) { if ("$a" -ne "$b") { throw "có '$a', cần '$b'" } }
$all = 'zwcad', 'autocad', 'adscivil'; $keepSet = $script:Settings; $script:Settings = Join-Path $script:AppHome 'home-test.json'
function Saved($h) { if ($h) { Write-Json $script:Settings $h } else { Remove-Item $script:Settings -Force -ErrorAction SilentlyContinue } }

& $try 'MỞ LẦN ĐẦU: phần mềm và trợ lý tìm thấy đã chọn sẵn, một nút Kết nối' {
  Saved $null; Fresh (PC $all @('claudecode', 'codex')); Eq (On) 'zwcad autocad adscivil / claudecode codex'
  Eq $bMain.Text 'Kết nối'; if (-not $bMain.Enabled -or $chipCad.revit.Visible -or $chipAi.claude.Visible) { throw 'ẩn/hiện sai' }; Shot 'chua-ket-noi' }
& $try 'LỰA CHỌN ĐÃ LƯU thắng mặc định' { Saved @{ CadChosen = @('autocad'); AiChosen = @('codex') }; Fresh (PC $all @('claudecode', 'codex')); Eq (On) 'autocad / codex' }
& $try 'LỰA CHỌN ĐÃ LƯU không còn trên máy: về mặc định' { Saved @{ CadChosen = @('revit'); AiChosen = @('antigravity') }; Fresh (PC @('zwcad') @('codex')); Eq (On) 'zwcad / codex' }
& $try 'OFFICE đã bỏ: lựa chọn cũ có Office vẫn mở được' {
  Saved @{ CadChosen = @('zwcad', 'office') }; Fresh (PC $all @('codex')); Eq (On) 'zwcad / codex'; Saved @{ CadChosen = @('office') }; Fresh (PC @('zwcad') @('codex')); Eq (On) 'zwcad / codex'; if ($chipCad.office) { throw 'còn ô Office' } }
& $try 'ĐÃ CHỌN LÚC CÀI: không bắt chọn lại, chỉ còn logo và một nút; muốn đổi thì vào menu' {
  $chips = { @(@($chipCad.Values) + @($chipAi.Values) + $cap1 + $cap2 + $otherLink | Where-Object { $_.Visible }).Count }
  Saved @{ CadChosen = @('zwcad', 'autocad') }; $script:Choose = $false; Fresh (PC $all @('codex') @{ codex = @('zwcad', 'autocad') })
  Eq (& $chips) 0; Eq $sumLogo.Visible $true; Eq $script:Phase 'open'; Eq (On) 'zwcad autocad / codex'; Shot 'gon'; $bMain.PerformClick(); Eq $script:opened 'codex|'
  Fresh (PC $all @('codex')); Eq (& $chips) 0; Eq $script:Phase 'ready'; Eq $bMain.Enabled $true   # not connected yet: still one click, no choosing
  $script:Failed = 'Lỗi thử.'; Update-Home; Eq $bMain.Text 'Thử lại'; Eq (& $chips) 0; $script:Failed = ''; Update-Home
  $m = @($menu.Items | Where-Object { $_.Text -eq 'Đổi phần mềm, trợ lý' })[0]; $m.PerformClick(); Eq $sumLogo.Visible $false; Eq $chipCad.zwcad.Visible $true; if (-not $chipCad.zwcad.Logo) { throw 'thiếu logo' }; Shot 'doi-lua-chon'
  $script:Choose = $false; Saved @{ CadChosen = @('revit') }; Fresh (PC @('zwcad') @('codex')); Eq $chipCad.zwcad.Visible $true; Eq $sumLogo.Visible $false }
Saved $null
& $try 'TRỢ LÝ ĐÃ GỠ nhưng còn cấu hình cũ: cài lại, không báo đã xong' { Saved @{ AiChosen = @('codex') }; Fresh (PC @('zwcad') @() @{ codex = @('zwcad') }); Eq $script:Phase 'ready'; $p = Get-Pick; Eq $p.install 'codex'; Eq $p.todoCads 'zwcad'; Eq $p.todoClis 'codex'; Saved $null }
& $try 'BỎ BỚT PHẦN MỀM rồi bấm Mở trợ lý: lần sau vẫn nhớ' {
  $env:STEVECAD_TESTPICK = '1'
  try { Fresh (PC @('zwcad', 'autocad') @('codex') @{ codex = @('zwcad', 'autocad') }); $chipCad.autocad.Toggle(); Eq $bMain.Text 'Mở trợ lý'; $bMain.PerformClick(); Eq (Get-Setting 'CadChosen' @()) 'zwcad'; Fresh $script:View; Eq (On) 'zwcad / codex' } finally { $env:STEVECAD_TESTPICK = $null; Saved $null } }
& $try 'ĐỌC MÁY HỎNG LẦN ĐẦU: Thử lại thì đọc lại, không chờ mãi' {
  $o = ${function:Update-View}; $script:looks = 0
  function script:Update-View { $script:looks++; if ($script:looks -gt 1) { $script:Ready = $true; Set-View (PC @('zwcad') @('codex') @{ codex = @('zwcad') }) } }
  try { Fresh (PC @('zwcad') @('codex')); $script:Ready = $false; $script:Failed = 'Chưa đọc được phần mềm trên máy.'; Update-Home
    $bMain.PerformClick(); Eq $script:looks 1; Eq $script:Phase 'fail'; $bMain.PerformClick(); Eq $script:looks 2; Eq $script:Phase 'open' } finally { Set-Item function:script:Update-View $o; $script:Ready = $true; $script:Failed = '' } }
& $try 'CHƯA CÓ TRỢ LÝ: chọn sẵn một loại, đổi loại thì thay thế, nói rõ cần tài khoản' {
  Fresh (PC @('zwcad') @()); Eq (On) 'zwcad / codex'; foreach ($c in $script:LaunchClients) { if (-not $chipAi[$c].Visible) { throw "ẩn $c" } }
  if ($status.Text -notlike '*tự cài ChatGPT*trả phí*') { throw $status.Text }; Shot 'chua-co-tro-ly'
  $chipAi.antigravity.Toggle(); Eq (On) 'zwcad / antigravity' }
& $try 'CHỈ CÓ CLAUDE DESKTOP: thêm một trợ lý chạy trong CAD' { Fresh (PC @('zwcad') @('claude')); Eq (On) 'zwcad / claude codex' }
& $try 'TRỢ LÝ CHƯA CÀI nằm sau một liên kết' { Fresh (PC @('zwcad') @('codex')); if (-not $otherLink.Visible -or $chipAi.antigravity.Visible) { throw 'x' }; $script:ShowOther = $true; Set-ChipLayout; if ($otherLink.Visible -or -not $chipAi.antigravity.Visible) { throw 'y' }; Eq (On) 'zwcad / codex' }
& $try 'ĐÃ KẾT NỐI: nút là Mở trợ lý, bấm một lần là mở, bấm đúp không mở hai' {
  Fresh (PC @('zwcad') @('codex') @{ codex = @('zwcad') }); Eq $script:Phase 'open'; Eq $bMain.Text 'Mở trợ lý'; $bMain.PerformClick(); $bMain.PerformClick(); Eq $script:opened 'codex|' }
& $try 'BẬT THÊM phần mềm: về Kết nối, chỉ nối phần còn thiếu; tắt đi: lại Mở trợ lý' {
  Fresh (PC $all @('codex') @{ codex = @('zwcad', 'autocad') }); Eq $script:Phase 'ready'; Eq (Get-Pick).todoCads 'adscivil'; $chipCad.adscivil.Toggle(); Eq $script:Phase 'open'; $chipCad.adscivil.Toggle(); Eq $script:Phase 'ready' }
& $try 'THIẾU MÁY CHỦ dù đã nối: nối lại hết' { Fresh (PC @('zwcad') @('codex') @{ codex = @('zwcad') } $false); Eq $script:Phase 'ready'; Eq (Get-Pick).todoCads 'zwcad' }
& $try 'KHÔNG CHỌN GÌ: nút tắt, có câu chỉ dẫn' { Fresh (PC @('zwcad') @('codex')); $chipCad.zwcad.Toggle(); if ($bMain.Enabled -or $status.Text -notlike 'Chọn ít nhất*') { throw $status.Text } }
& $try 'MÁY KHÔNG CÓ CAD: nói rõ' { Fresh (PC @() @('codex')); if ($status.Text -notlike 'Máy chưa có*') { throw $status.Text }; Shot 'khong-co-cad' }
& $try 'MỘT CLICK: nối, kiểm tra, tự mở trợ lý; cửa sổ vẫn sống' {
  $env:STEVECAD_DRYSTEP = '250'; Fresh (PC $all @('claudecode', 'codex')); $script:LogLines.Clear(); $script:seenP = @(); $script:seenT = @(); $script:ticks = 0
  $w = New-Object Windows.Forms.Timer; $w.Interval = 40; $w.add_Tick({ $script:ticks++; $script:seenP += $script:Phase; $script:seenT += $status.Text; if ($script:ticks -eq 12) { Shot 'dang-lam' } }); $w.Start()
  $t0 = [DateTime]::Now; $bMain.PerformClick(); $sec = ([DateTime]::Now - $t0).TotalSeconds; $w.Stop()
  Eq (@($script:seenP | Select-Object -Unique) -join ' ') 'work'; Eq $script:opened 'claudecode|'; Eq $script:Phase 'open'
  Eq (@($script:LastJob.cads) + '/' + @($script:LastJob.clis)) 'zwcad autocad adscivil / claudecode codex'
  if ($script:ticks -lt $sec * 10) { throw "cửa sổ đứng: $($script:ticks) nhịp / $sec s" }
  foreach ($q in 'Đang chuẩn bị ZWCAD…', 'Đang nối Claude Code…', 'Đang kiểm tra AutoCAD…') { if ($script:seenT -notcontains $q) { throw "thiếu '$q': $(@($script:seenT | Select-Object -Unique) -join ' | ')" } }
  $script:HoldText = [DateTime]::MinValue; Update-Home; Shot 'da-ket-noi' }
$env:STEVECAD_DRYSTEP = ''
& $try 'CHỌN TRỢ LÝ để mở khi có nhiều' { if ($moreLink.Text -notlike 'Mở bằng Claude Code*') { throw $moreLink.Text }; $script:AiPick = 'codex'; Update-Home; if ($moreLink.Text -notlike 'Mở bằng ChatGPT*') { throw $moreLink.Text }; $script:OpenedAt = [DateTime]::MinValue; $script:opened = @(); $bMain.PerformClick(); Eq $script:opened 'codex|' }
& $try 'LỖI: một câu, nút Thử lại, có Xem chi tiết; thử lại thì xong' {
  Fresh (PC @('zwcad') @('codex')); $env:STEVECAD_DRYFAIL = 'connect'; $bMain.PerformClick()
  Eq $script:Phase 'fail'; Eq $bMain.Text 'Thử lại'; Eq $moreLink.Text 'Xem chi tiết'; if ($status.Text -notlike '*Internet*Thử lại.' -or $script:opened) { throw $status.Text }; Shot 'loi'
  Show-Page 'conn'; if ($log.Text -notlike '*Python thất bại*') { throw 'nhật ký thiếu lỗi' }; Shot 'nang-cao'; Show-Page 'home'
  $env:STEVECAD_DRYFAIL = 'test'; $bMain.PerformClick(); Eq $script:Phase 'fail'; if ($status.Text -notlike '*ZWCAD chưa trả lời*') { throw $status.Text }
  $env:STEVECAD_DRYFAIL = ''; $bMain.PerformClick(); Eq $script:Phase 'open'; Eq $script:opened 'codex|' }
$env:STEVECAD_DRYFAIL = ''
& $try 'BẤM SỚM khi đang tìm: nhớ lệnh, tìm xong tự làm' {
  Fresh (PC @('zwcad') @('codex')); $script:Ready = $false; Update-Home; Eq $script:Phase 'find'; $bMain.PerformClick(); Eq $script:Phase 'work'; if ($script:opened) { throw 'làm sớm' }
  $script:Ready = $true; Pump 8 { $script:opened.Count }; Eq $script:opened 'codex|' }
& $try 'KHÔNG CÒN ĐĂNG KÝ: không có hàm, câu hỏi hay thời gian dùng tạm; góp ý vẫn gửi được' {
  foreach ($f in 'Test-AccessOk', 'Test-Registered', 'Get-TrialLeft', 'Start-Trial', 'Save-Account', 'Show-Register', 'Confirm-Access') { if (Get-Command $f -ErrorAction SilentlyContinue) { throw "còn $f" } }
  if (-not (Get-Command Invoke-Register) -or -not (Test-EmailText 'a@b.vn') -or -not $script:RegErrors.email) { throw 'thiếu phần gửi góp ý' } }
# ---- terms of use. $press runs while the dialog is open
function Terms([scriptblock]$press, [switch]$Read) {
  $script:tErr = ''; $script:tPress = $press; $script:TermsUi = $null; $script:tTm = New-Object Windows.Forms.Timer; $script:tTm.Interval = 60
  $script:tTm.add_Tick({ $u = $script:TermsUi; if ($u -and $u.d.Visible) { $script:tTm.Stop(); try { & $script:tPress $u } catch { $script:tErr = "$_" }; if ($u.d.Visible -and $u.d.DialogResult -eq 'None') { $u.d.Close() } } })
  $script:tTm.Start(); $r = Show-Terms -Read:$Read; $script:tTm.Dispose(); if ($script:tErr) { throw $script:tErr }; return $r
}
& $try 'ĐIỀU KHOẢN: ô chưa tích, nút tắt tới khi tích; phần TÓM TẮT hiện trước; Thoát không ghi gì' {
  Saved $null
  $r = Terms { param($u) if ($u.ck.Checked -or $u.report.Checked -or $u.go.Enabled) { throw 'tích sẵn hoặc nút bật sẵn' }
    if ($u.text.GetCharIndexFromPosition((New-Object Drawing.Point 2, 2)) -lt $u.text.Text.IndexOf('TÓM TẮT') - 2) { throw 'không cuộn tới TÓM TẮT' }
    if ($env:STEVECAD_SHOTS) { Save-Shot (Join-Path $env:STEVECAD_SHOTS 'dieu-khoan.png') $u.d }
    $u.report.Checked = $true; if ($u.go.Enabled) { throw 'ô phụ bật nút' }; $u.ck.Checked = $true; if (-not $u.go.Enabled) { throw 'nút vẫn tắt' }
    if ($env:STEVECAD_SHOTS) { Save-Shot (Join-Path $env:STEVECAD_SHOTS 'dieu-khoan-da-tich.png') $u.d }
    foreach ($c in $u.ck, $u.report, $u.go) { if ([Windows.Forms.TextRenderer]::MeasureText($c.Text, $c.Font).Width -gt $c.Width) { throw "cắt chữ $($c.Text)" } }
    $u.no.PerformClick() }
  Eq $r $false; if (Test-Path $script:Settings) { throw 'đã ghi settings' }; Eq (Test-Eula) $false }
& $try 'ĐIỀU KHOẢN: đồng ý thì ghi phiên bản, giờ và lựa chọn báo lỗi; đổi phiên bản thì hỏi lại' {
  Saved $null; Eq (Terms { param($u) $u.ck.Checked = $true; $u.go.PerformClick() }) $true
  Eq (Get-Setting 'EulaVersion') '2026-12-23'; if (-not (Get-Setting 'EulaAt')) { throw 'thiếu giờ' }; Eq (Get-Setting 'SendErrors') $false; Eq (Test-Eula) $true
  Set-Setting 'EulaVersion' '2020-01-01'; Eq (Test-Eula) $false
  [void](Terms { param($u) if ($u.report) { throw 'hỏi lại báo lỗi dù đã chọn' } }) }
& $try 'ĐIỀU KHOẢN: xem lại từ menu không đổi gì' { Saved $null; [void](Terms { param($u) if ($u.ck -or $u.go) { throw 'có ô đồng ý' }; if ($env:STEVECAD_SHOTS) { Save-Shot (Join-Path $env:STEVECAD_SHOTS 'dieu-khoan-xem-lai.png') $u.d } } -Read); if (Test-Path $script:Settings) { throw 'đã ghi' } }
& $try 'CÀI THÀNH PHẦN: hỏi khi chưa đồng ý, đồng ý rồi thì không hỏi' {
  $cs = $script:ConfirmSink; $na = $script:NoAsk; $script:qn = 0; $script:NoAsk = $false; $script:ConfirmSink = { param($q) $script:qn++; $false }
  try { Saved $null; Eq (Confirm-Install 'x') $false; Eq $script:qn 1; Set-Eula; Eq (Confirm-Install 'x') $true; Eq $script:qn 1 } finally { $script:ConfirmSink = $cs; $script:NoAsk = $na } }
$keepWs = $script:Workspace; $script:Workspace = Join-Path $script:AppHome 'ws-rules'; $script:TestRules = $true; $rf = Join-Path $script:Workspace '.claude\settings.json'
function Rules { return @((Read-Json $rf).permissions.allow) }
function UserFile { Remove-Item (Split-Path $rf) -Recurse -Force -ErrorAction SilentlyContinue; New-Item -ItemType Directory -Force (Split-Path $rf) | Out-Null; Write-Json $rf ([pscustomobject]@{ model = 'x'; permissions = [pscustomobject]@{ allow = @('Bash(ls:*)', 'mcp__zwcad__info'); deny = @('mcp__zwcad__line'); ask = @('mcp__zwcad__circle') } }) }
try {
  & $try 'KHÔNG HỎI LẠI: chưa đồng ý điều khoản thì không thêm gì' { Saved $null; UserFile; $o = [IO.File]::ReadAllText($rf); [void](Sync-ToolRules -Servers 'zwcad'); Eq ([IO.File]::ReadAllText($rf)) $o }
  & $try 'KHÔNG HỎI LẠI: thêm đúng công cụ an toàn, giữ mục của người dùng, tôn trọng deny và ask, có sao lưu' {
    Saved $null; Set-Eula; UserFile; $n = Sync-ToolRules -Servers 'zwcad'; $a = Rules
    if ($n -lt 20 -or $a[0] -ne 'Bash(ls:*)' -or 'mcp__zwcad__move' -notin $a) { throw "$n / $a" }
    foreach ($q in 'line', 'circle', 'delete', 'save', 'command', 'run_script', 'lisp_save', 'export_ifc', 'export_xlsx') { if ("mcp__zwcad__$q" -in $a) { throw "có $q" } }
    if (@($a | Where-Object { $_ -like '*`**' -and $_ -ne 'Bash(ls:*)' }).Count) { throw 'có ký tự đại diện' }; if (@($a | Where-Object { $_ -like 'mcp__autocad*' }).Count) { throw 'thêm server không nối' }
    Eq @($a | Where-Object { $_ -eq 'mcp__zwcad__info' }).Count 1; $j = Read-Json $rf; Eq $j.model 'x'; Eq $j.permissions.deny 'mcp__zwcad__line'; Eq $j.permissions.ask 'mcp__zwcad__circle'
    if (-not @(Get-ChildItem "$rf.bak-*").Count) { throw 'không sao lưu' }
    $o = [IO.File]::ReadAllText($rf); [void](Sync-ToolRules -Servers 'zwcad'); Eq ([IO.File]::ReadAllText($rf)) $o }
  & $try 'KHÔNG HỎI LẠI: tắt, ngắt hoặc gỡ thì chỉ gỡ mục do mình thêm' {
    Set-Setting 'AllowTools' $false; [void](Sync-ToolRules -Servers 'zwcad'); Eq ((Rules) -join ' ') 'Bash(ls:*) mcp__zwcad__info'
    Set-Setting 'AllowTools' $true; [void](Sync-ToolRules -Servers 'zwcad', 'autocad'); [void](Sync-ToolRules -Servers 'autocad'); if (@(Rules | Where-Object { $_ -like 'mcp__zwcad*' }).Count -ne 1 -or 'mcp__autocad__line' -notin (Rules)) { throw "$(Rules)" }
    [void](Sync-ToolRules -Off); Eq ((Rules) -join ' ') 'Bash(ls:*) mcp__zwcad__info' }
  & $try 'KHÔNG HỎI LẠI: file hỏng thì để nguyên' { [IO.File]::WriteAllText($rf, '{ hỏng'); [void](Sync-ToolRules -Servers 'zwcad'); Eq ([IO.File]::ReadAllText($rf)) '{ hỏng' }
  & $try 'KHOÁ THỨ HAI: danh sách an toàn có tên nguy hiểm cũng bị loại' {
    $or = $script:Root; $script:Root = Join-Path $script:AppHome 'fakeroot'; New-Item -ItemType Directory -Force "$($script:Root)\server" | Out-Null
    try { Write-Json "$($script:Root)\server\safe-tools.json" ([pscustomobject]@{ zwcad = @('info', 'delete', 'save', 'lisp_save', 'run_script', 'export_ifc', 'command', '*', 'list_*') }); Eq (Get-SafeToolRules 'zwcad') 'mcp__zwcad__info' } finally { $script:Root = $or } }
} finally { $script:Workspace = $keepWs; $script:TestRules = $false; Saved $null }
& $try 'BÀN PHÍM: Enter là nút chính, Space bật tắt ô, ô vào được bằng Tab' {
  Fresh (PC @('zwcad') @('codex')); if ($form.AcceptButton -ne $bMain) { throw 'Enter' }
  $m = [SteveCad.Chip].GetMethod('OnKeyDown', [Reflection.BindingFlags]'Instance,NonPublic'); $k = New-Object Windows.Forms.KeyEventArgs ([Windows.Forms.Keys]::Space); $m.Invoke($chipCad.zwcad, [object[]](, $k.PSObject.BaseObject)); if ($chipCad.zwcad.Checked) { throw 'Space' }
  if (-not $chipCad.zwcad.TabStop -or -not $chipCad.zwcad.CanSelect -or $chipCad.zwcad.AccessibleName -ne 'ZWCAD') { throw 'Tab' } }
& $try 'MENU: đủ mọi chức năng cũ' {
  $tx = @(); $walk = { param($i) foreach ($m in $i) { if ($m -is [Windows.Forms.ToolStripMenuItem]) { $script:tx2 += $m.Text; & $walk $m.DropDownItems } } }; $script:tx2 = @(); & $walk $menu.Items
  foreach ($q in 'Đổi phần mềm, trợ lý', 'Công cụ*Skill', 'Câu lệnh mẫu*', 'Thư mục làm việc AI', 'Kết nối nâng cao*', 'ADSCivil 2026*', '*script Python*', '*Trusted Locations*', '*terminal*', 'Tự động cập nhật*', 'Báo bản mới*', 'Tự gửi báo lỗi*', 'Trợ lý không hỏi*', 'Điều khoản sử dụng', 'Giao diện sáng', 'Kiểm tra bản cập nhật',
    'Chia sẻ skill*', 'Đề xuất tính năng', 'Báo lỗi cho Steve', 'Hướng dẫn*', '*ly cà phê', 'Giới thiệu*', "*$($script:Contact)", 'Gỡ cài đặt*') { if ($script:Theme -eq 'light') { $q = $q -replace 'diện sáng', 'diện tối' }; if (-not @($script:tx2 | Where-Object { $_ -like $q }).Count) { throw "thiếu $q" } }
  if (@($menu.Items)[-1] -ne $bUninstall) { throw 'Gỡ cài đặt phải ở cuối' }
  if ($env:STEVECAD_SHOTS) { Show-Menu; Pump 0.4; Save-Shot (Join-Path $env:STEVECAD_SHOTS 'menu.png') $menu; $menu.Close(); $miOpt.DropDown.Show(0, 0); Pump 0.4; Save-Shot (Join-Path $env:STEVECAD_SHOTS 'menu-tuy-chon.png') $miOpt.DropDown; $miOpt.DropDown.Close(); Show-Page 'tools'; Shot 'cong-cu'; Show-Page 'home' } }
& $try 'CHỮ không bị cắt: tên ô, dòng trạng thái, nút' {
  foreach ($h in @($chipCad.Values) + @($chipAi.Values)) { $tw = [Windows.Forms.TextRenderer]::MeasureText($h.Text, $Fnt.chip, [Drawing.Size]::Empty, [Windows.Forms.TextFormatFlags]::NoPadding).Width; if ($tw -gt (S 84)) { throw "$($h.Text): $tw > $(S 84)" } }
  foreach ($n in @(), @('claude')) { Fresh (PC @() $n); if ($moreLink.Bottom -gt $pgHome.Height) { throw 'tràn' } }
  Fresh (PC @('zwcad') @()); $script:Failed = 'Chưa kết nối được: ' + ('một câu lỗi khá dài ' * 5) + '.'; Update-Home; if ($status.Bottom -gt $moreLink.Top -or $moreLink.Bottom -gt $pgHome.Height - (S 8)) { throw "$($status.Bottom) $($moreLink.Top) $($moreLink.Bottom) $($pgHome.Height)" } }
& $try 'NHỚ lần trước: đọc lại đúng trạng thái đã lưu' { $v = PC @('zwcad') @('codex') @{ codex = @('zwcad') }; Save-CachedView $v; $r = Get-CachedView; if (-not $r) { throw 'không đọc được' }; Fresh $r; Eq (On) 'zwcad / codex'; Eq $script:Phase 'open'; if ($chipAi.antigravity.Linked) { throw 'nối nhầm' } }
& $try 'CHẠY THỬ không bao giờ đụng thư mục ADSCivil thật, kể cả khi có TESTMOCK' {
  $env:STEVECAD_TESTMOCK = 'x'; $script:ran = 0; $oi = ${function:Invoke-Exe}; function script:Invoke-Exe { $script:ran++; 0 }; function script:Start-Process { $script:ran++ }
  try { Set-Ads2026Autoload -Remove; Set-Ads2026Autoload } finally { $env:STEVECAD_TESTMOCK = $null; Set-Item function:script:Invoke-Exe $oi; Remove-Item function:script:Start-Process }
  if ($script:ran) { throw "đã chạy $($script:ran) lệnh" } }
& $try 'TRANG NÂNG CAO có đủ phần mềm để ngắt, cả Revit' {
  Fresh (PC @('zwcad', 'revit') @('codex') @{ codex = @('revit') }); Show-Page 'conn'
  try { foreach ($c in 'revit') { $cadTile[$c].chk.Checked = $true; $aiTile.codex.chk.Checked = $true; if (-not $bDisconnect.Enabled) { throw "không ngắt được $c" }; $cadTile[$c].chk.Checked = $false } } finally { $aiTile.codex.chk.Checked = $false; Show-Page 'home' } }
& $try 'TÌM ZWCAD nhanh, kết quả đúng như cách cũ' {
  $s = [Diagnostics.Stopwatch]::StartNew(); $n = Get-ZwcadProgId; $ms = $s.ElapsedMilliseconds
  $o = @(Get-ChildItem Registry::HKEY_CLASSES_ROOT -ErrorAction SilentlyContinue | Where-Object { $_.PSChildName -match '^ZWCAD\.Application\.\d+$' } | ForEach-Object { $_.PSChildName } | Sort-Object { [int]($_ -replace '\D', '') } -Descending)[0]
  if ($o -and $n -ne $o) { throw "$n / $o" }; if ($ms -gt 600) { throw "$ms ms" } }

$script:Settings = $keepSet; Set-Item function:script:Start-SteveAI $realOpen
$script:Touched = $false; $script:Failed = ''; $script:Phase = ''; Update-View
