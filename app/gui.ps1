# Steve AI Connect - giao diện (WinForms). Dot-sourced by SteveCADConnect.ps1 after core.ps1.
# One screen, one button. Pages:
#   home  - logos of the programs and assistants found (preselected) and one button: Kết nối -> (progress) -> Mở trợ lý
#   conn  - advanced: connect / test / disconnect single pairs, log          (menu, or "Xem chi tiết" after an error)
#   tools - searchable list of the MCP tools and skills                       (menu)
# Speed: the window is drawn first from the last known state (cache\view.json); looking for programs, connecting and
# testing run in a second PowerShell thread (Invoke-Worker), so the window never freezes. conn / tools are built when opened.
. (Join-Path $PSScriptRoot 'update.ps1')
$script:IsGui = $true
Add-Type -AssemblyName System.Windows.Forms, System.Drawing

# drawn controls (ui.cs): compiled once per version of that file and kept as a dll, compiling at every start costs 0.2-0.3 s.
# Loaded from bytes, so the file is never locked (update, uninstall).
$script:CacheDir = Join-Path $script:AppHome 'cache'
function Import-UiTypes {
  if ('SteveCad.Chip' -as [type]) { return }
  $src = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'ui.cs'))
  $dll = Join-Path $script:CacheDir "ui-$((Get-Sha256 ([Text.Encoding]::UTF8.GetBytes($src))).Substring(0, 16)).dll"
  try { if ([IO.File]::Exists($dll)) { [void][Reflection.Assembly]::Load([IO.File]::ReadAllBytes($dll)); if ('SteveCad.Chip' -as [type]) { return } } } catch {}
  $ref = 'System.Windows.Forms', 'System.Drawing', 'Accessibility'
  if (Test-Eula) { try {   # nothing is written on this PC before the terms are accepted
    New-Item -ItemType Directory -Force $script:CacheDir | Out-Null
    Get-ChildItem $script:CacheDir -Filter 'ui-*.dll' | Remove-Item -Force -ErrorAction SilentlyContinue
    $tmp = Join-Path $script:CacheDir "new-$PID.dll"
    Add-Type -TypeDefinition $src -ReferencedAssemblies $ref -OutputAssembly $tmp -OutputType Library
    [void][Reflection.Assembly]::Load([IO.File]::ReadAllBytes($tmp)); Move-Item $tmp $dll -Force
  } catch {} }
  if (-not ('SteveCad.Chip' -as [type])) { Add-Type -TypeDefinition $src -ReferencedAssemblies $ref }   # folder not writable: only in memory
}
Import-UiTypes
# crisp text on high-DPI screens: every coordinate and font below is multiplied by K
try { [void][SteveCad.Win]::SetProcessDPIAware() } catch {}
[System.Windows.Forms.Application]::EnableVisualStyles()
$gr0 = [Drawing.Graphics]::FromHwnd([IntPtr]::Zero); $script:K = $gr0.DpiX / 96.0; $gr0.Dispose()
if ($env:STEVECAD_SCALE) { $script:K = [double]::Parse($env:STEVECAD_SCALE, [Globalization.CultureInfo]::InvariantCulture) }   # screenshots at another scale
function S([double]$v) { [int][Math]::Round($v * $script:K) }
function Put($c, $x, $y, $w, $h) { $c.SetBounds((S $x), (S $y), (S $w), (S $h)); return $c }

# ---------- theme ----------
# Setting 'Theme': 'dark' | 'light'. Dark by default; the menu switches and remembers it.
function Get-ThemeName {
  $t = [string](Get-Setting 'Theme' '')
  if ($env:STEVECAD_THEME) { $t = $env:STEVECAD_THEME }   # screenshots
  if ($t -in 'dark', 'light') { return $t }
  return 'dark'
}
$script:Theme = Get-ThemeName
$script:Dark = $script:Theme -eq 'dark'
function Rgb($r, $g, $b) { [Drawing.Color]::FromArgb($r, $g, $b) }
if ($script:Dark) {
  $Pal = @{
    header = (Rgb 17 24 39); headSub = (Rgb 255 196 0); headMuted = (Rgb 148 163 184); onAccent = [Drawing.Color]::White
    accent = (Rgb 96 165 250); accentBtn = (Rgb 37 99 235); accentHover = (Rgb 59 130 246); accentSoft = (Rgb 30 41 59)
    page = (Rgb 24 25 28); surface = (Rgb 36 38 42); input = (Rgb 46 48 53); line = (Rgb 60 63 69); hover = (Rgb 44 46 51)
    text = (Rgb 236 238 241); muted = (Rgb 170 175 183); faint = (Rgb 115 120 128)
    green = (Rgb 74 222 128); greenSoft = (Rgb 22 48 34)
    gold = (Rgb 255 196 0); goldHover = (Rgb 255 210 60); goldSoft = (Rgb 45 40 25); goldLine = (Rgb 120 96 30)
    red = (Rgb 248 113 113); warn = (Rgb 251 191 36); disabled = (Rgb 31 32 36); disabledLine = (Rgb 48 50 55)
  }
} else {
  $Pal = @{
    header = (Rgb 15 23 42); headSub = (Rgb 255 196 0); headMuted = (Rgb 148 163 184); onAccent = [Drawing.Color]::White
    accent = (Rgb 29 78 216); accentBtn = (Rgb 29 78 216); accentHover = (Rgb 30 64 175); accentSoft = (Rgb 239 245 255)
    page = (Rgb 244 246 249); surface = [Drawing.Color]::White; input = [Drawing.Color]::White; line = (Rgb 222 226 232); hover = (Rgb 248 250 252)
    text = (Rgb 17 24 39); muted = (Rgb 90 98 110); faint = (Rgb 150 157 167)
    green = (Rgb 22 140 70); greenSoft = (Rgb 232 246 237)
    gold = (Rgb 255 196 0); goldHover = (Rgb 255 210 60); goldSoft = (Rgb 255 250 235); goldLine = (Rgb 240 208 120)
    red = (Rgb 200 40 40); warn = (Rgb 190 105 0); disabled = (Rgb 246 247 249); disabledLine = (Rgb 232 234 238)
  }
}
# sizes in points at 96 DPI, made in whole pixels: they follow K like everything else and the letters are evenly spaced
function New-Font([string]$name, [double]$pt) { New-Object Drawing.Font $name, ([float][Math]::Round($pt * 96 / 72 * $script:K)), ([Drawing.FontStyle]::Regular), ([Drawing.GraphicsUnit]::Pixel) }
$Fnt = @{
  n = (New-Font 'Segoe UI' 9.5); b = (New-Font 'Segoe UI Semibold' 10); s = (New-Font 'Segoe UI' 8.75); cap = (New-Font 'Segoe UI Semibold' 8.25)
  h2 = (New-Font 'Segoe UI Semibold' 11.5); btn = (New-Font 'Segoe UI Semibold' 10); big = (New-Font 'Segoe UI Semibold' 12.5); chip = (New-Font 'Segoe UI' 9)
}
$sk0 = [SteveCad.Skin]
$sk0::K = [float]$script:K; $sk0::Page = $Pal.page; $sk0::Surface = $Pal.surface; $sk0::Line = $Pal.line; $sk0::Hover = $Pal.hover; $sk0::Text = $Pal.text; $sk0::Muted = $Pal.muted
$sk0::Faint = $Pal.faint; $sk0::Accent = $Pal.accentBtn; $sk0::AccentHover = $Pal.accentHover; $sk0::Soft = $Pal.accentSoft; $sk0::OnAccent = $Pal.onAccent; $sk0::Green = $Pal.green
$sk0::Disabled = $Pal.line; $sk0::Name = $Fnt.chip; $sk0::Button = $Fnt.big
# badge colours (initials on a rounded square), same as the ribbon icons in CAD
$Badge = @{
  zwcad = @('ZW', (Rgb 0 120 200), [Drawing.Color]::White); autocad = @('A', (Rgb 196 40 48), [Drawing.Color]::White)
  adscivil = @('ADS', (Rgb 255 196 0), (Rgb 17 24 39)); revit = @('R', (Rgb 0 96 168), [Drawing.Color]::White)
  claude = @('C', (Rgb 204 120 92), [Drawing.Color]::White); claudecode = @('CC', (Rgb 204 120 92), [Drawing.Color]::White)
  codex = @('GPT', (Rgb 16 163 127), [Drawing.Color]::White); antigravity = @('AG', (Rgb 52 168 83), [Drawing.Color]::White)
}

function Set-DarkScroll($ctl) { if ($script:Dark) { try { [void][SteveCad.Win]::SetWindowTheme($ctl.Handle, 'DarkMode_Explorer', $null) } catch {} } }
function New-Label($text, $font, $color) {
  $l = New-Object Windows.Forms.Label; $l.Text = $text; $l.Font = $font; $l.ForeColor = $color
  $l.BackColor = [Drawing.Color]::Transparent; $l.AutoSize = $false; $l.UseMnemonic = $false; return $l
}
function New-Link($text, $font, $color) {
  $l = New-Object Windows.Forms.LinkLabel; $l.Text = $text; $l.Font = $font; $l.UseMnemonic = $false
  $l.LinkColor = $color; $l.ActiveLinkColor = $color; $l.VisitedLinkColor = $color
  $l.LinkBehavior = 'HoverUnderline'; $l.BackColor = [Drawing.Color]::Transparent; return $l
}
# kind: primary | gold | ghost (outlined) | seg (segmented toggle)
function Set-ButtonLook($b, [string]$kind, [bool]$on = $false) {
  # the kind is kept in AccessibleDescription, NOT in Tag: Tag belongs to the button's owner (the CAD launch
  # buttons keep their card there, and a click with a lost Tag failed with "array index evaluated to null")
  $b.AccessibleDescription = $kind
  if (-not $b.Enabled) {
    $b.BackColor = $Pal.disabled; $b.ForeColor = $Pal.faint; $b.FlatAppearance.BorderColor = $Pal.disabledLine; return
  }
  switch ($kind) {
    'primary' { $b.BackColor = $Pal.accentBtn; $b.ForeColor = $Pal.onAccent; $b.FlatAppearance.BorderColor = $Pal.accentBtn; $b.FlatAppearance.MouseOverBackColor = $Pal.accentHover }
    'gold'    { $b.BackColor = $Pal.gold; $b.ForeColor = (Rgb 17 24 39); $b.FlatAppearance.BorderColor = $Pal.gold; $b.FlatAppearance.MouseOverBackColor = $Pal.goldHover }
    'seg'     {
      if ($on) { $b.BackColor = $Pal.accentBtn; $b.ForeColor = $Pal.onAccent; $b.FlatAppearance.BorderColor = $Pal.accentBtn; $b.FlatAppearance.MouseOverBackColor = $Pal.accentHover }
      else { $b.BackColor = $Pal.surface; $b.ForeColor = $Pal.text; $b.FlatAppearance.BorderColor = $Pal.line; $b.FlatAppearance.MouseOverBackColor = $Pal.accentSoft }
    }
    default   { $b.BackColor = $Pal.surface; $b.ForeColor = $Pal.accent; $b.FlatAppearance.BorderColor = $Pal.line; $b.FlatAppearance.MouseOverBackColor = $Pal.accentSoft }
  }
}
function New-Button($text, [string]$kind = 'ghost') {
  $b = New-Object Windows.Forms.Button
  $b.Text = $text; $b.Font = $Fnt.btn; $b.FlatStyle = 'Flat'; $b.Cursor = 'Hand'; $b.UseMnemonic = $false
  $b.FlatAppearance.BorderSize = 1
  # disabled flat buttons get grey text from Windows; re-apply our colours when the state changes
  $b.add_EnabledChanged({ Set-ButtonLook $this ([string]$this.AccessibleDescription) ($this.BackColor -eq $Pal.accentBtn) })
  # Windows draws the text of a disabled flat button embossed (black on the dark theme): draw it plainly over that
  $b.add_Paint({ param($o, $e) if (-not $o.Enabled) {
      $r = $o.ClientRectangle; $r.Inflate(-2, -2); $br = New-Object Drawing.SolidBrush $o.BackColor; $e.Graphics.FillRectangle($br, $r); $br.Dispose()
      [Windows.Forms.TextRenderer]::DrawText($e.Graphics, $o.Text, $o.Font, $r, $Pal.faint, [Windows.Forms.TextFormatFlags]'HorizontalCenter, VerticalCenter, NoPrefix') } })
  Set-ButtonLook $b $kind
  return $b
}
function New-Combo {
  $c = New-Object Windows.Forms.ComboBox; $c.DropDownStyle = 'DropDownList'; $c.FlatStyle = 'Flat'
  $c.BackColor = $Pal.input; $c.ForeColor = $Pal.text; $c.Font = $Fnt.n
  $c.DrawMode = 'OwnerDrawFixed'; $c.ItemHeight = (S 22)
  $c.add_DrawItem({
    param($s, $e)
    if ($e.Index -lt 0) { return }
    $sel = ($e.State -band [Windows.Forms.DrawItemState]::Selected) -ne 0
    $edit = ($e.State -band [Windows.Forms.DrawItemState]::ComboBoxEdit) -ne 0
    $bg = if ($sel -and -not $edit) { $Pal.accentBtn } else { $Pal.input }
    $e.Graphics.FillRectangle((New-Object Drawing.SolidBrush $bg), $e.Bounds)
    $r = New-Object Drawing.Rectangle ($e.Bounds.X + (S 6)), $e.Bounds.Y, ($e.Bounds.Width - (S 6)), $e.Bounds.Height
    $fg = if ($sel -and -not $edit) { $Pal.onAccent } else { $Pal.text }
    [Windows.Forms.TextRenderer]::DrawText($e.Graphics, [string]$s.Items[$e.Index], $s.Font, $r, $fg, [Windows.Forms.TextFormatFlags]'VerticalCenter, Left, EndEllipsis')
  })
  return $c
}
# a card: outer panel = 1px border, inner panel = fill
function New-Card($parent, $x, $y, $w, $h, $fill = $null, $border = $null) {
  $o = Put (New-Object Windows.Forms.Panel) $x $y $w $h; $o.BackColor = $(if ($border) { $border } else { $Pal.line })
  $i = New-Object Windows.Forms.Panel; $i.SetBounds(1, 1, $o.Width - 2, $o.Height - 2); $i.BackColor = $(if ($fill) { $fill } else { $Pal.surface })
  $o.Controls.Add($i); $parent.Controls.Add($o)
  return @{ outer = $o; inner = $i }
}
function Add-Caption($parent, $text, $x, $y, $w = 400) {
  $l = Put (New-Label $text.ToUpper() $Fnt.cap $Pal.muted) $x $y $w 18; $parent.Controls.Add($l); return $l
}
# ---------- form ----------
$W = 560                                         # home page; conn and tools are wider
$PageSize = @{ home = @(560, 512); conn = @(760, 492); tools = @(760, 492) }
$form = New-Object Windows.Forms.Form
$form.Text = "$($script:AppName) $($script:Version)"
$form.AutoScaleMode = 'None'
$form.StartPosition = 'CenterScreen'; $form.FormBorderStyle = 'FixedSingle'; $form.MaximizeBox = $false
$form.ClientSize = New-Object Drawing.Size (S $PageSize.home[0]), (S $PageSize.home[1])
$form.Font = $Fnt.n; $form.BackColor = $Pal.page; $form.ForeColor = $Pal.text
try { $form.Icon = New-AppIcon } catch {}
$tip = New-Object Windows.Forms.ToolTip; $tip.AutoPopDelay = 15000; $tip.InitialDelay = 400
# Windows 11: the title bar takes the colour of the page, so the window is one surface
$form.add_HandleCreated({
  if ($script:Dark) { try { $v = 1; [void][SteveCad.Win]::DwmSetWindowAttribute($form.Handle, 20, [ref]$v, 4) } catch {} }
  foreach ($a in @(35, $Pal.page), @(36, $Pal.muted)) {
    try { $cr = [int]($a[1].R) -bor ([int]($a[1].G) -shl 8) -bor ([int]($a[1].B) -shl 16); [void][SteveCad.Win]::DwmSetWindowAttribute($form.Handle, $a[0], [ref]$cr, 4) } catch {}
  }
})

function Restart-Self {
  if ($script:WindowMutex) { $script:WindowMutex.Dispose(); $script:WindowMutex = $null }   # else the new start would hand over to this closing window
  Start-Process (Join-Path $PSHOME 'powershell.exe') -ArgumentList "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -STA -File `"$(Join-Path $PSScriptRoot 'SteveCADConnect.ps1')`"" -WindowStyle Hidden
  $form.Close()
}
# another build was installed over this one while the window was open
$script:Stale = $false
function Test-Stale {
  if (-not $script:Stale -and (Get-BuildStamp) -ne $script:BuildStamp) {
    $script:Stale = $true
    $updLink.Text = '⟳  Đã cài bản khác - bấm để mở lại cửa sổ này'; $updLink.Visible = $true; $updLink.BringToFront()
  }
  return $script:Stale
}

$pages = @{}
foreach ($pk in 'home', 'conn', 'tools') {   # not $k: PowerShell names ignore case, $k would overwrite the DPI scale $K
  $p = Put (New-Object Windows.Forms.Panel) 0 0 $PageSize[$pk][0] $PageSize[$pk][1]; $p.BackColor = $Pal.page; $p.Visible = ($pk -eq 'home')
  $form.Controls.Add($p); $pages[$pk] = $p
}
$pgHome = $pages.home; $pgConn = $pages.conn; $pgTools = $pages.tools
$script:Page = 'home'; $script:Built = @{ home = $true }
function Show-Page($which) {
  if (-not $script:Built[$which]) { $script:Built[$which] = $true; if ($which -eq 'conn') { Initialize-Conn } else { Initialize-Tools } }
  foreach ($pk in $pages.Keys) { $pages[$pk].Visible = ($pk -eq $which) }
  $size = New-Object Drawing.Size (S $PageSize[$which][0]), (S $PageSize[$which][1])
  if ($form.ClientSize -ne $size -and $form.WindowState -eq 'Normal') {   # grow around the centre, inside the screen
    $cx = $form.Left + $form.Width / 2; $form.ClientSize = $size
    $wa = [Windows.Forms.Screen]::FromControl($form).WorkingArea
    $form.Left = [int][Math]::Max($wa.Left, [Math]::Min($wa.Right - $form.Width, $cx - $form.Width / 2)); $form.Top = [int][Math]::Max($wa.Top, [Math]::Min($wa.Bottom - $form.Height, $form.Top))
  }
  $script:Page = $which
  if ($which -eq 'home') { $form.AcceptButton = $bMain; [void]$bMain.Focus() } else { $form.AcceptButton = $null }
}

function New-SmallDialog([string]$title, [int]$w, [int]$h) {
  $d = New-Object Windows.Forms.Form; $d.Text = $title; $d.AutoScaleMode = 'None'
  $d.FormBorderStyle = 'FixedDialog'; $d.MaximizeBox = $false; $d.MinimizeBox = $false; $d.StartPosition = 'CenterParent'; $d.ShowInTaskbar = $false
  $d.ClientSize = New-Object Drawing.Size (S $w), (S $h); $d.BackColor = $Pal.page; $d.ForeColor = $Pal.text; $d.Font = $Fnt.n
  try { $d.Icon = $form.Icon } catch {}
  if ($script:Dark) { $d.add_HandleCreated({ try { $v = 1; [void][SteveCad.Win]::DwmSetWindowAttribute($this.Handle, 20, [ref]$v, 4) } catch {} }) }
  return $d
}
function Show-Coffee {
  $d = New-SmallDialog 'Mời Steve ly cà phê' 380 590
  $t1 = Put (New-Label 'Steve AI Connect miễn phí cho mọi người.' $Fnt.b $Pal.text) 20 16 340 22
  $t2 = Put (New-Label 'Nếu công cụ giúp ích cho công việc của bạn, có thể mời Steve một ly cà phê để có thêm động lực làm tiếp. Cảm ơn bạn!' $Fnt.n $Pal.muted) 20 40 340 56
  $qrFile = Join-Path $PSScriptRoot 'donate-qr.png'
  $pb = Put (New-Object Windows.Forms.PictureBox) 80 102 220 220; $pb.SizeMode = 'Zoom'; $pb.BackColor = [Drawing.Color]::White
  if (Test-Path $qrFile) { $pb.Image = [Drawing.Image]::FromFile($qrFile) }
  $t3 = Put (New-Label 'Quét bằng MoMo hoặc app ngân hàng bất kỳ' $Fnt.s $Pal.muted) 20 328 340 18; $t3.TextAlign = 'TopCenter'
  $ln = Put (New-Object Windows.Forms.Panel) 20 356 340 1; $ln.BackColor = $Pal.line
  $t4 = Put (New-Label 'Hoặc bạn có thể mua phần mềm ủng hộ mình, mình có bán những món này nhé hihi ^_^' $Fnt.n $Pal.text) 20 366 340 40
  $t5 = Put (New-Label (($script:Products | ForEach-Object { "•  $_" }) -join "`r`n") $Fnt.n $Pal.muted) 32 408 190 130
  $t6 = Put (New-Label "Liên hệ:`r`n$($script:Author)`r`n$($script:Phone)" $Fnt.b $Pal.accent) 232 408 130 66
  $ok = Put (New-Button 'Đóng') 140 544 100 34; $ok.DialogResult = 'OK'
  $d.Controls.AddRange(@($t1, $t2, $pb, $t3, $ln, $t4, $t5, $t6, $ok)); $d.AcceptButton = $ok; $d.CancelButton = $ok
  [void]$d.ShowDialog($form)
  if ($pb.Image) { $pb.Image.Dispose() }
}
# the terms of use. Default: accept once ($true = accepted). -Read: from the menu, only to read
function Show-Terms([switch]$Read) {
  $d = New-SmallDialog 'Điều khoản sử dụng' 580 $(if ($Read) { 486 } else { 540 })
  $t1 = Put (New-Label $(if ($Read) { "Bản $(Get-EulaVersion)$(if (Test-Eula) { ", đã đồng ý $(([string](Get-Setting 'EulaAt' '') -split 'T')[0])" })" } else { 'Đọc và đồng ý một lần, sau đó Steve AI Connect không hỏi lại từng bước.' }) $Fnt.n $Pal.muted) 24 16 532 22
  $edge = Put (New-Object Windows.Forms.Panel) 24 46 532 374; $edge.BackColor = $Pal.line
  $in = New-Object Windows.Forms.Panel; $in.SetBounds(1, 1, $edge.Width - 2, $edge.Height - 2); $in.BackColor = $Pal.surface; $edge.Controls.Add($in)
  $tb = New-Object Windows.Forms.TextBox; $tb.Multiline = $true; $tb.ReadOnly = $true; $tb.ScrollBars = 'Vertical'; $tb.BorderStyle = 'None'; $tb.BackColor = $Pal.surface; $tb.ForeColor = $Pal.text; $tb.Font = $Fnt.n
  $tb.SetBounds((S 12), (S 10), ($in.Width - (S 14)), ($in.Height - (S 20))); $tb.Text = (Get-EulaText) -replace '\r?\n', "`r`n"; $tb.AccessibleName = 'Điều khoản sử dụng'; $in.Controls.Add($tb)
  $d.Controls.AddRange(@($t1, $edge)); $d.add_Shown({ [SteveCad.Win]::ScrollTo($tb, 'TÓM TẮT') }); $ck = $null; $cr = $null; $ok = $null
  if ($Read) { $no = Put (New-Button 'Đóng') 456 436 100 36 }
  else {
    $mk = { param($t, $y) $c = New-Object Windows.Forms.CheckBox; $c.Text = $t; $c.Font = $Fnt.n; $c.ForeColor = $Pal.text; $c.BackColor = [Drawing.Color]::Transparent; $c.UseMnemonic = $false; Put $c 25 $y 380 24 }
    $ck = & $mk 'Tôi đã đọc và đồng ý với điều khoản sử dụng' 432
    if ($null -eq (Get-Setting 'SendErrors' $null)) { $cr = & $mk 'Gửi báo lỗi ẩn danh để sửa lỗi nhanh hơn (không bắt buộc)' 460; $cr.Width = S 531; $d.Controls.Add($cr) }
    $ok = Put (New-Button 'Đồng ý' 'primary') 336 492 110 36; $ok.Enabled = $false; $ok.DialogResult = 'OK'
    $ck.add_CheckedChanged({ $ok.Enabled = $ck.Checked; if ($ck.Checked) { Set-ButtonLook $ok 'primary' } })
    $no = Put (New-Button 'Thoát') 456 492 100 36
    $d.Controls.AddRange(@($ck, $ok)); $d.AcceptButton = $ok
  }
  $no.DialogResult = 'Cancel'; $d.Controls.Add($no); $d.CancelButton = $no; $d.add_Shown({ [void]$(if ($ck) { $ck } else { $no }).Focus() })
  $script:TermsUi = @{ d = $d; ck = $ck; report = $cr; go = $ok; no = $no; text = $tb }   # tests
  if ($env:STEVECAD_DRYRUN -and $env:STEVECAD_TERMSTEST -eq 'decline') { $d.add_Shown({ $no.PerformClick() }) }   # tests
  $r = $d.ShowDialog($form) -eq 'OK' -and $ck -and $ck.Checked
  if ($r) { Set-Eula; if ($cr) { Set-Setting 'SendErrors' ([bool]$cr.Checked) } }
  return [bool]$r
}
# credit text people paste when they reuse or share the tool (Apache 2.0 asks them to keep the NOTICE)
function Get-CreditText { "Dựa trên Steve AI Connect $($script:Version) của Steve Tran - $($script:RepoUrl) (giấy phép Apache 2.0)." }
function Show-About {
  $d = New-SmallDialog 'Giới thiệu & ghi nguồn' 480 424
  $logo2 = Put (New-Object Windows.Forms.PictureBox) 20 18 44 44; $logo2.SizeMode = 'Zoom'; try { $logo2.Image = [Drawing.Image]::FromStream((New-Object IO.MemoryStream (, [IO.File]::ReadAllBytes((Join-Path $PSScriptRoot 'logos\steve.png'))))) } catch {}
  $a1 = Put (New-Label "$($script:AppName) $($script:Version)" $Fnt.h2 $Pal.text) 76 16 380 24
  $a2 = Put (New-Label "Tác giả: Trung Nguyên  ·  $($script:Phone)" $Fnt.n $Pal.muted) 76 42 380 20
  $a3 = Put (New-Link $script:RepoUrl $Fnt.n $Pal.accent) 76 64 380 20; $a3.add_LinkClicked({ Start-Process $script:RepoUrl })
  $a4 = Put (New-Label 'Miễn phí, mã nguồn mở theo giấy phép Apache 2.0. Bạn được dùng, sửa và chia sẻ lại, với điều kiện ghi nguồn tác giả. Khi chia sẻ hoặc dùng lại, vui lòng dán dòng sau:' $Fnt.n $Pal.text) 20 98 440 60
  $tb = Put (New-Object Windows.Forms.TextBox) 20 162 440 50; $tb.Multiline = $true; $tb.ReadOnly = $true; $tb.Text = Get-CreditText
  $tb.BackColor = $Pal.input; $tb.ForeColor = $Pal.text; $tb.BorderStyle = 'FixedSingle'
  $cp = Put (New-Button '⧉  Chép thông tin ghi nguồn' 'primary') 20 226 220 36
  $msg = Put (New-Label '' $Fnt.s $Pal.green) 250 236 210 20
  $cp.add_Click({ [Windows.Forms.Clipboard]::SetText((Get-CreditText)); $msg.Text = '✓ Đã chép, dán (Ctrl+V) vào bài viết.' })
  $b1 = Put (New-Label 'Ứng dụng AI vào công việc của doanh nghiệp' $Fnt.b $Pal.text) 20 278 440 22
  $b2 = Put (New-Label 'Đào tạo AI  ·  Làm app theo yêu cầu  ·  Triển khai BIM hạ tầng' $Fnt.n $Pal.text) 20 302 440 20
  $b3 = Put (New-Link 'Nhắn qua Facebook' $Fnt.n $Pal.accent) 20 326 440 20; $b3.add_LinkClicked({ Start-Process $script:FacebookUrl })
  $b4 = Put (New-Link 'S-Studio: xem và bàn giao mô hình IFC, miễn phí' $Fnt.n $Pal.accent) 20 350 440 20; $b4.add_LinkClicked({ Start-Process $script:SStudioUrl })
  $ok = Put (New-Button 'Đóng') 360 378 100 34; $ok.DialogResult = 'OK'
  $d.Controls.AddRange(@($logo2, $a1, $a2, $a3, $a4, $tb, $cp, $msg, $b1, $b2, $b3, $b4, $ok)); $d.AcceptButton = $ok; $d.CancelButton = $ok
  [void]$d.ShowDialog($form)
}

# =====================================================================
# home: programs, assistants, one button
# =====================================================================
$script:AiShort = @{ claude = 'Claude'; claudecode = 'Claude Code'; codex = 'ChatGPT'; antigravity = 'Antigravity' }
$script:AiNeed = @{ codex = 'tài khoản ChatGPT trả phí (Plus/Pro)'; antigravity = 'tài khoản Google trả phí (Google AI Plus trở lên)'; claudecode = 'tài khoản Claude trả phí' }
$updLink = Put (New-Link '' $Fnt.s $Pal.accent) 32 17 440 18; $updLink.Visible = $false   # newer release / another build
$updLink.add_LinkClicked({ if ($script:Stale) { if (-not $script:Busy) { Restart-Self } } elseif ($script:NewRelease -and -not $script:Busy) { Show-Update $script:NewRelease } })
$bMenu = Put (New-Object Windows.Forms.Button) 500 10 40 32
$bMenu.FlatStyle = 'Flat'; $bMenu.FlatAppearance.BorderSize = 0; $bMenu.Cursor = 'Hand'; $bMenu.BackColor = $Pal.page; $bMenu.ForeColor = $Pal.muted
$bMenu.FlatAppearance.MouseOverBackColor = $Pal.hover; $bMenu.FlatAppearance.MouseDownBackColor = $Pal.hover; $bMenu.Text = '•••'; $bMenu.Font = $Fnt.n; $bMenu.AccessibleName = 'Menu'
$tip.SetToolTip($bMenu, 'Công cụ, tùy chọn, hỗ trợ')
$bMenu.add_Click({ Show-Menu })
$pgHome.Controls.AddRange(@($updLink))
$cap1 = Put (New-Label 'Phần mềm' $Fnt.b $Pal.text) 32 50 300 22
$cap2 = Put (New-Label 'Trợ lý AI' $Fnt.b $Pal.text) 32 192 200 22
$otherLink = Put (New-Link 'Thêm trợ lý khác' $Fnt.s $Pal.muted) 328 194 200 18; $otherLink.TextAlign = 'TopRight'; $otherLink.Visible = $false
$otherLink.add_LinkClicked({ $script:ShowOther = $true; Set-ChipLayout; Update-Home })
$pgHome.Controls.AddRange(@($cap1, $cap2, $otherLink))
# chosen before (Setup.exe or this window): no second round of choosing, only the logo and the button
$sumLogo = Put (New-Object Windows.Forms.PictureBox) 232 184 96 96; $sumLogo.SizeMode = 'Zoom'; $sumLogo.Visible = $false
try { $sumLogo.Image = [Drawing.Image]::FromStream((New-Object IO.MemoryStream (, [IO.File]::ReadAllBytes((Join-Path $PSScriptRoot 'logos\steve.png'))))) } catch {}
$pgHome.Controls.Add($sumLogo); $script:Choose = $false
$chipCad = @{}; $chipAi = @{}; $script:Filling = $false; $script:ShowOther = $false; $script:Touched = $false
foreach ($c in $script:CadListAll) { $h = New-Object SteveCad.Chip; $h.Key = $c; $h.Text = $script:CadLabel[$c]; $h.Visible = $false; $chipCad[$c] = $h; $pgHome.Controls.Add($h) }
foreach ($c in $script:ClientList) { $h = New-Object SteveCad.Chip; $h.Key = $c; $h.Text = $script:AiShort[$c]; $h.Visible = $false; $chipAi[$c] = $h; $pgHome.Controls.Add($h) }
$bMain = Put (New-Object SteveCad.MainButton) 32 344 496 54; $bMain.Text = 'Kết nối'
$bar = Put (New-Object SteveCad.ThinBar) 32 412 496 3
$status = Put (New-Label '' $Fnt.n $Pal.muted) 32 426 496 40; $status.TextAlign = 'TopCenter'
$moreLink = Put (New-Link '' $Fnt.s $Pal.accent) 130 472 300 20; $moreLink.TextAlign = 'TopCenter'; $moreLink.Visible = $false
$pgHome.Controls.AddRange(@($bMain, $bar, $status, $moreLink, $bMenu))
$form.AcceptButton = $bMain; $form.ActiveControl = $bMain

# ---------- state ----------
# View: what is on this PC: @{ cad.<key>.ok/info; ai.<key>.ok/hint; conn.<assistant> = @(cads); server; dir2026; ads26; on26 }
$script:View = $null; $script:Ready = $false; $script:Phase = ''; $script:Busy = $false; $script:Failed = ''; $script:Queued = $false; $script:AiPick = ''
$script:LogLines = New-Object Collections.ArrayList

# the last detection, so the next start shows the logos and the state at once (it is checked again right after)
function Get-CachedView {
  if ($env:STEVECAD_FRESH) { return $null }
  try { $t = [IO.File]::ReadAllText((Join-Path $script:CacheDir 'view.json')) | ConvertFrom-Json; if ($t.cad.zwcad -and $t.ai.codex) { return $t } } catch {}
  return $null
}
function Save-CachedView($v) { if (-not $env:STEVECAD_FRESH) { try { New-Item -ItemType Directory -Force $script:CacheDir | Out-Null; Write-Json (Join-Path $script:CacheDir 'view.json') $v } catch {} } }
function Get-LogoFile([string]$key) { return (Join-Path $script:CacheDir "logo-$key-$(S 34)-$($script:Theme).png") }
function Set-ChipLogo($chip) {
  $f = Get-LogoFile $chip.Key
  try {
    if ([IO.File]::Exists($f)) { $bytes = [IO.File]::ReadAllBytes($f) }
    elseif (Test-Path (Join-Path $PSScriptRoot "logos\$($chip.Key).png")) { $bytes = [IO.File]::ReadAllBytes((Join-Path $PSScriptRoot "logos\$($chip.Key).png")) }
    else { $b = $Badge[$chip.Key]; $bytes = New-MenuIcon $b[0] $b[1] $b[2] (S 34) }   # no logo found: letters on a coloured square
    $chip.Logo = [Drawing.Image]::FromStream((New-Object IO.MemoryStream (, [byte[]]$bytes)))
  } catch {}
}

function Test-Linked([string]$cad, [string]$cl) { return @($script:View.conn.$cl) -contains $cad }
# no assistant that works inside the CAD (Claude Desktop alone cannot): one has to be installed
function Test-NoLaunchAi($v) { return -not @($script:LaunchClients | Where-Object { $v.ai.$_.ok }).Count }
# What is switched on when the window opens: @{ cads; clis }. The saved choice wins; else every CAD found and every assistant found.
function Get-DefaultPick($v) {
  $chosen = @(Get-Setting 'CadChosen' @()); $ai0 = @(Get-Setting 'AiChosen' @())
  $ok = @($script:CadListAll | Where-Object { $v.cad.$_.ok })
  $cads = @($ok | Where-Object { $_ -in $chosen })
  if (-not $cads) { $cads = $ok }
  $found = @($script:ClientList | Where-Object { $v.ai.$_.ok }); $clis = @($found | Where-Object { $_ -in $ai0 })
  if (-not $clis) { $clis = $found }
  if (Test-NoLaunchAi $v) { $d = [string](Get-Setting 'DefaultAI' ''); $clis = @($clis) + $(if ($d -in $script:LaunchClients) { $d } else { 'codex' }) }
  return @{ cads = $cads; clis = $clis }
}
# a program chosen earlier is still on this PC: the choice stands until menu ••• > "Đổi phần mềm, trợ lý"
function Test-Compact {
  if ($script:Choose -or -not $script:View) { return $false }
  return [bool]@(@(Get-Setting 'CadChosen' @()) | Where-Object { $_ -in $script:CadListAll -and $script:View.cad.$_.ok }).Count
}
function Show-Choose {
  if ($script:Busy -or $script:Phase -eq 'work') { return }
  if ($script:Page -ne 'home') { Show-Page 'home' }
  $script:Choose = $true; Set-ChipLayout
  foreach ($h in @($chipCad.Values) + @($chipAi.Values)) { if ($h.Visible) { Set-ChipLogo $h } }
  Update-Home
}
# visible chips side by side; programs that are not installed are left out, other assistants wait behind the link
function Set-ChipLayout {
  $v = $script:View; if (-not $v) { return }
  $compact = Test-Compact
  $sumLogo.Visible = $compact
  foreach ($h in $cap1, $cap2) { $h.Visible = -not $compact }
  if ($compact) { foreach ($h in @($chipCad.Values) + @($chipAi.Values) + $otherLink) { $h.Visible = $false }; return }
  $none = Test-NoLaunchAi $v; $hidden = 0
  $x = 32; foreach ($c in $script:CadListAll) { $h = $chipCad[$c]; $h.Visible = [bool]$v.cad.$c.ok; if ($v.cad.$c.ok) { [void](Put $h $x 78 92 92); $x += 101 } }
  $x = 32; foreach ($c in $script:ClientList) {
    $h = $chipAi[$c]; $can = $c -in $script:LaunchClients
    $show = [bool]$v.ai.$c.ok -or ($can -and ($none -or $script:ShowOther -or $h.Checked))
    if (-not $show -and $can) { $hidden++ }
    $h.Visible = $show; if ($show) { [void](Put $h $x 220 92 92); $x += 101 }
  }
  $otherLink.Visible = $hidden -gt 0
}
# show one detection result
function Set-View($v) {
  if ($env:STEVECAD_FRESH) { foreach ($k2 in @($v.conn.Keys)) { $v.conn[$k2] = @() } }   # screenshots / tests: look like a new PC
  if ($env:STEVECAD_FRESH -eq 'noai') { foreach ($k2 in $script:LaunchClients) { $v.ai.$k2.ok = $false } }   # tests: no assistant
  $script:View = $v; $script:Filling = $true
  try {
    if (-not $script:Touched) {
      $d = Get-DefaultPick $v
      foreach ($c in $script:CadListAll) { $chipCad[$c].Checked = $c -in $d.cads }
      foreach ($c in $script:ClientList) { $chipAi[$c].Checked = $c -in $d.clis }
    } else { foreach ($c in $script:CadListAll) { if (-not $v.cad.$c.ok) { $chipCad[$c].Checked = $false } } }
  } finally { $script:Filling = $false }
  Set-ChipLayout
  foreach ($h in @($chipCad.Values) + @($chipAi.Values)) { if ($h.Visible) { Set-ChipLogo $h } }
  Update-Home; Update-Options
  if ($script:Built.conn) { Update-Conn }
}
function Get-Pick {
  $v = $script:View
  $cads = @($script:CadListAll | Where-Object { $chipCad[$_].Checked -and $v.cad.$_.ok }); $clis = @($script:ClientList | Where-Object { $chipAi[$_].Checked })
  $miss = @(foreach ($cl in $clis) { foreach ($c in $cads) { if (-not (Test-Linked $c $cl)) { @{ cad = $c; cl = $cl } } } })
  $noSrv = -not $v.server -and [bool]@($cads | Where-Object { $_ -ne 'adscivil' }).Count
  $todoC = $cads; $todoA = $clis   # only what is missing; everything again when the server itself is missing
  if (-not $noSrv) { $todoC = @($cads | Where-Object { $_ -in @($miss | ForEach-Object { $_.cad }) }); $todoA = @($clis | Where-Object { $_ -in @($miss | ForEach-Object { $_.cl }) }) }
  $run = @($clis | Where-Object { $_ -in $script:LaunchClients })
  # an assistant that is gone from this PC can still have its connection in a config file: it has to be installed again
  $inst = @($run | Where-Object { -not $v.ai.$_.ok })
  if ($inst) { if (-not $todoC) { $todoC = $cads }; $todoA = @($clis | Where-Object { $_ -in $todoA -or $_ -in $inst }) }
  $main = $script:AiPick; if (-not $main) { $main = [string](Get-Setting 'DefaultAI' '') }
  if ($main -notin $run) { $main = $(if ($run) { $run[0] } else { '' }) }
  return @{ cads = $cads; clis = $clis; install = $inst; noServer = $noSrv; done = [bool]($cads -and $clis -and -not $miss.Count -and -not $noSrv -and -not $inst)
            todoCads = $todoC; todoClis = $todoA; run = $run; main = $main }
}

# phases: find (first look at the PC) | ready | work | open | fail | none (nothing selected)
$script:BtnText = @{ find = 'Kết nối'; ready = 'Kết nối'; work = 'Đang kết nối…'; open = 'Mở trợ lý'; fail = 'Thử lại'; none = 'Kết nối' }
function Set-Phase([string]$phase, [string]$text, $color = $null, [string]$more = '') {
  $was = $script:Phase; $script:Phase = $phase
  $bMain.Text = $script:BtnText[$phase]; $bMain.Enabled = $phase -notin 'work', 'none'
  $bar.Running = $phase -in 'work', 'find'
  foreach ($h in @($chipCad.Values) + @($chipAi.Values)) { $h.Enabled = $phase -ne 'work' }
  $bMenu.Visible = $phase -ne 'work'; if ($phase -eq 'work') { $otherLink.Visible = $false } elseif ($was -eq 'work') { Set-ChipLayout }
  Set-Status $text $color $more
  if ($was -eq 'work' -and $phase -ne 'work' -and $script:Page -eq 'home' -and $form.Visible) { [void]$bMain.Focus() }
}
# the only place with text about the state; the link sits right under it
function Set-Status([string]$text, $color = $null, [string]$more = '') {
  $status.Text = $text; $status.ForeColor = $(if ($color) { $color } else { $Pal.muted })
  $hpx = [Windows.Forms.TextRenderer]::MeasureText($(if ($text) { $text } else { ' ' }), $status.Font, (New-Object Drawing.Size $status.Width, 0), [Windows.Forms.TextFormatFlags]'WordBreak, NoPrefix').Height
  $status.Height = $hpx + 2; $moreLink.Top = $status.Bottom + (S 6)
  $moreLink.Text = $more; $moreLink.Visible = [bool]$more
}
function Update-Home {
  if (-not $script:View -or $script:Busy -or $script:Phase -eq 'work') { return }
  $p = Get-Pick; $v = $script:View
  foreach ($c in $script:CadListAll) {
    $h = $chipCad[$c]; $u = @($script:ClientList | Where-Object { Test-Linked $c $_ } | ForEach-Object { $script:ClientLabel[$_] }); $h.Linked = $u.Count -gt 0
    $tip.SetToolTip($h, "$($v.cad.$c.info)`n" + $(if ($u) { "Đã nối: $($u -join ', '). Muốn ngắt: menu ••• > Kết nối nâng cao." } else { 'Chưa kết nối' }))
  }
  foreach ($c in $script:ClientList) {
    $h = $chipAi[$c]; $n = @($v.conn.$c | Where-Object { $_ }); $h.Linked = $n.Count -gt 0
    $tip.SetToolTip($h, "$($script:ClientLabel[$c])`n" + $(if ($n) { "Đã nối: $(($n | ForEach-Object { $script:CadLabel[$_] }) -join ', ')" } elseif ($v.ai.$c.ok) { 'Chưa kết nối' } else { "Chưa cài. Bấm Kết nối sẽ tự cài; cần $($script:AiNeed[$c])." }))
  }
  if ($script:Failed) { Set-Phase 'fail' $script:Failed $Pal.red 'Xem chi tiết'; return }
  if (-not $p.cads) { Set-Phase 'none' $(if (@($script:CadListAll | Where-Object { $v.cad.$_.ok }).Count) { 'Chọn ít nhất một phần mềm.' } else { 'Máy chưa có ZWCAD, AutoCAD, ADSCivil hoặc Revit.' }); return }
  if (-not $p.clis) { Set-Phase 'none' 'Chọn ít nhất một trợ lý AI.'; return }
  if ($p.done) {
    $more = $(if (@($p.run).Count -gt 1) { "Mở bằng $($script:ClientLabel[$p.main])  ▾" } else { '' })
    Set-Phase 'open' (Get-ReadyText $p) $null $more; return
  }
  $t = if ($p.install) { "Sẽ tự cài $(($p.install | ForEach-Object { $script:ClientLabel[$_] }) -join ', '). Cần $(($p.install | ForEach-Object { $script:AiNeed[$_] }) -join '; ')." }
       elseif (-not $v.server) { 'Tự cài, nối, kiểm tra rồi mở trợ lý. Lần đầu khoảng 1-3 phút.' } else { 'Tự nối, kiểm tra rồi mở trợ lý.' }
  Set-Phase $(if ($script:Ready) { 'ready' } else { 'find' }) $t
}
function Get-ReadyText($p) {
  if (-not $p.run) { return 'Đã kết nối. Dùng ngay trong ứng dụng Claude (đang mở thì thoát hẳn rồi mở lại).' }
  $cad = @($p.cads)
  if (-not $cad) { return 'Đã kết nối.' }
  # ADSCivil runs inside ZWCAD.exe: the process is enough here (reading its modules takes 0.1 s, this runs every 3 s)
  $up = @($cad | Where-Object { @(Get-CadProcess $_).Count } | ForEach-Object { if ($_ -eq 'adscivil') { 'ZWCAD' } else { $script:CadLabel[$_] } } | Select-Object -Unique)
  if ($up) { return "Đã kết nối. $($up -join ', ') đang mở." }
  return "Đã kết nối. Nhớ mở bản vẽ trong $($script:CadLabel[$cad[0]]) trước khi ra lệnh."
}
$onChip = {
  if ($script:Filling) { return }
  $script:Touched = $true; $script:Failed = ''
  # nothing installed yet: one assistant is enough, so picking another one replaces the first
  if ($this.Checked -and $this.Key -in $script:LaunchClients -and (Test-NoLaunchAi $script:View)) {
    $script:Filling = $true; foreach ($c in $script:LaunchClients) { if ($c -ne $this.Key) { $chipAi[$c].Checked = $false } }; $script:Filling = $false
  }
  Update-Home
}
foreach ($h in @($chipCad.Values) + @($chipAi.Values)) { $h.add_CheckedChanged($onChip) }

# ---------- the button ----------
$bMain.add_Click({ Invoke-Main })
function Invoke-Main {
  if ($script:Busy) { return }
  if ($script:Phase -eq 'open') { if ($script:Touched) { Save-Pick (Get-Pick) }; Open-SteveAI; return }
  if ($script:Failed -and -not $script:Ready -and -not $script:Working) {   # the first look at the PC failed: look again, then go on
    $script:Failed = ''; Set-Phase 'work' 'Đang tìm phần mềm trên máy…'
    try { Update-View } catch { Write-Log "Lỗi đọc trạng thái: $($_.Exception.Message)" 'error' }
    if ($script:Closed) { return }
    $script:Phase = ''
    if (-not $script:Ready) { $script:Failed = 'Chưa đọc được phần mềm trên máy.'; Set-Phase 'fail' $script:Failed $Pal.red 'Xem chi tiết'; return }
    Set-ChipLayout; Update-Home; if ($script:Phase -eq 'ready') { Start-Connect }
    return
  }
  if (-not $script:Ready -or $script:Working) {   # still looking at the PC: the click is remembered, no second click needed
    $script:Queued = $true; Set-Phase 'work' 'Đang tìm phần mềm trên máy…'; $goTimer.Start(); return
  }
  Start-Connect
}
$goTimer = New-Object Windows.Forms.Timer; $goTimer.Interval = 60
$goTimer.add_Tick({
  if (-not $script:Queued) { $goTimer.Stop(); return }
  if (-not $script:Ready -or $script:Working) { return }
  $goTimer.Stop(); $script:Queued = $false; $script:Phase = ''; Update-Home
  if ($script:Phase -in 'ready', 'fail') { Start-Connect } elseif ($script:Phase -eq 'open') { Open-SteveAI }
})
function Save-Pick($p) {
  if (-not $env:STEVECAD_DRYRUN -or $env:STEVECAD_TESTPICK) {
    # remember the choice: only these get the CAD commands / ribbon (Repair-CadAddon); one chosen earlier but not on this PC now stays
    Set-Setting 'CadChosen' @(@($p.cads) + @(@(Get-Setting 'CadChosen' @()) | Where-Object { $_ -and -not $script:View.cad.$_.ok }) | Select-Object -Unique)
    Set-Setting 'AiChosen' @($p.clis)
    if ($p.main) { Set-Setting 'DefaultAI' $p.main }
  }
}
function Start-Connect {
  $p = Get-Pick; if (-not $p.cads -or -not $p.clis) { return }
  if ($p.done) { $p.todoCads = $p.cads; $p.todoClis = $p.clis }   # "Thử lại" after a failed test
  $script:Touched = $true; $script:Failed = ''
  Save-Pick $p
  $a = @{ cads = @($p.todoCads); clis = @($p.todoClis); ads26 = [bool]($mi26.Checked -and $script:View.ads26 -and -not $script:View.on26) }
  $script:LastJob = $a
  Set-Phase 'work' 'Đang chuẩn bị…'
  $r = Invoke-Busy {
    Invoke-Worker {
      $script:NoAsk = $true; $script:ConfirmSink = { param($q) $true }   # pressing the button is the consent, as in Setup.exe
      $ok = [bool]@(Invoke-Connect $a.cads $a.clis $a.ads26 '')[-1]
      $bad = @(); if ($ok) { $bad = @(Test-Servers $a.cads | Where-Object { -not $_.ok } | ForEach-Object { $_.cad }) }
      $conn = Get-Connections
      if ($env:STEVECAD_DRYRUN -and $ok) { foreach ($cl in $a.clis) { $conn[$cl] = @(@($conn[$cl]) + $a.cads | Select-Object -Unique) } }
      @{ ok = $ok; bad = $bad; conn = $conn; server = ([bool]$env:STEVECAD_DRYRUN -or (Test-ServerInstalled)) }
    } $a -Finish
  }
  if ($script:Closed) { return }
  $v = $script:View
  if ($r -and $r.conn) { $v.conn = $r.conn; $v.server = $r.server }
  if ($r -and $r.ok) { foreach ($c in $a.clis) { $v.ai.$c.ok = $true }; if ($a.ads26) { $v.on26 = $true } }
  if ($r -and $r.ok -and -not @($r.bad).Count) {
    Save-CachedView $v; $script:Phase = ''; $script:Choose = $false; Set-ChipLayout; Update-Home
    if ($script:Phase -eq 'open') { Open-SteveAI }
    return
  }
  $script:Failed = $(if ($r -and @($r.bad).Count) { "Đã nối, nhưng máy chủ $(($r.bad | ForEach-Object { $script:CadLabel[$_] }) -join ', ') chưa trả lời khi kiểm tra." } else { Get-PlainError })
  $script:Phase = ''; Update-Home
}
# one plain sentence for the last error; the full text is in the log ("Xem chi tiết")
function Get-PlainError {
  $e = @($script:LogLines | Where-Object { $_[1] -eq 'error' })
  $t = $(if ($e) { ([string]$e[-1][0]).Trim() -replace '^(LỖI|Lỗi)\s*:\s*', '' } else { '' })
  if ($t -match 'Internet|mạng|tải') { return 'Không tải được phần cần cài. Kiểm tra Internet rồi bấm Thử lại.' }
  if (-not $t) { return 'Chưa kết nối được.' }
  $t = ($t -split '(?<=\S)[.:] ')[0].TrimEnd('.'); if ($t.Length -gt 90) { $t = $t.Substring(0, 88).TrimEnd() + '…' }
  return "Chưa kết nối được: $t."
}
$script:OpenedAt = [DateTime]::MinValue
function Open-SteveAI([string]$skill = '') {
  $p = Get-Pick; $cl = $p.main
  if (([DateTime]::Now - $script:OpenedAt).TotalSeconds -lt 2) { return }   # a double click opens one window
  if (-not $cl -and -not $skill) {
    Write-Log 'Đang mở ứng dụng Claude...' 'ok'; $script:OpenedAt = [DateTime]::Now
    if (-not $env:STEVECAD_DRYRUN) { try { Start-Process 'claude://' } catch { Set-Status 'Đã kết nối. Mở ứng dụng Claude từ menu Start để dùng.' } }
    return
  }
  if (-not $cl) { Set-Status 'Chọn thêm Claude Code, ChatGPT hoặc Antigravity để chạy skill.' $Pal.warn; return }
  if (-not $env:STEVECAD_DRYRUN) { Set-Setting 'DefaultAI' $cl }
  $script:OpenedAt = [DateTime]::Now
  Start-SteveAI $cl $skill
  Write-Log "Đang mở Steve AI ($($script:ClientLabel[$cl])$(if ($skill) { ", skill $skill" }))..." 'ok'
  Set-Status "Đang mở $($script:ClientLabel[$cl])…" $null $moreLink.Text   # the 3 s timer brings the normal text back
}
$pickMenu = New-Object Windows.Forms.ContextMenuStrip; $pickMenu.Font = $Fnt.n
$moreLink.add_LinkClicked({
  if ($script:Phase -eq 'fail') { Show-Page 'conn'; return }
  $pickMenu.Renderer = New-Object SteveCad.MenuSkin; $pickMenu.Items.Clear(); $p = Get-Pick
  foreach ($c in $p.run) {
    $m = New-Object Windows.Forms.ToolStripMenuItem $script:ClientLabel[$c]; $m.ForeColor = $Pal.text; $m.Tag = $c; $m.Checked = ($c -eq $p.main)
    $m.add_Click({ $script:AiPick = $this.Tag; if (-not $env:STEVECAD_DRYRUN) { Set-Setting 'DefaultAI' $this.Tag }; Update-Home }); [void]$pickMenu.Items.Add($m)
  }
  $pickMenu.Show($moreLink, (New-Object Drawing.Point 0, $moreLink.Height))
})

# =====================================================================
# second PowerShell thread: finding programs, connecting, testing, repairing. Its log lines and questions come back here.
# =====================================================================
$script:WQ = [hashtable]::Synchronized(@{ log = [Collections.Queue]::Synchronized((New-Object Collections.Queue)); ask = ''; ans = $null })
$script:Working = $false; $script:Closed = $false
function Start-Worker {
  if ($script:WRs) { return }
  $rs = [Management.Automation.Runspaces.RunspaceFactory]::CreateRunspace([Management.Automation.Runspaces.InitialSessionState]::CreateDefault2())
  $rs.ApartmentState = 'STA'; $rs.ThreadOptions = 'ReuseThread'; $rs.Name = 'SteveAIWorker'; $rs.OpenAsync(); $script:WRs = $rs
}
# Runs $code there and returns its last value; the window stays alive meanwhile. $a = its argument (a hashtable).
# -Finish: goes on to the end when the window is closed in the middle (half an installation is worse than waiting)
function Invoke-Worker([scriptblock]$code, [hashtable]$arg = @{}, [switch]$Finish) {
  if ($script:Working) { throw 'Đang làm việc khác, thử lại sau ít giây.' }
  $script:Working = $true
  $ps = $null
  try {
    Start-Worker
    while ($script:WRs.RunspaceStateInfo.State -in 'BeforeOpen', 'Opening') { [Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 5 }
    $ps = [PowerShell]::Create(); $ps.Runspace = $script:WRs
    [void]$ps.AddScript(@'
param($a, $WQ, $AppDir, $Workspace)
$ErrorActionPreference = 'Stop'
try {
  if (-not $script:Loaded) {
    . "$AppDir\core.ps1"; . "$AppDir\account.ps1"; . "$AppDir\report.ps1"; $script:Loaded = $true
    $script:LogSink = { param($m, $lvl) $WQ.log.Enqueue(@([string]$m, [string]$lvl)) }
  }
  $script:WQ = $WQ; $script:Workspace = $Workspace; $script:NoAsk = $false
  $script:ConfirmSink = { param($q) $WQ.ans = $null; $WQ.ask = [string]$q; while ($null -eq $WQ.ans) { Start-Sleep -Milliseconds 50 }; [bool]$WQ.ans }
  $script:Out = @(. {
'@ + "`n" + $code.ToString() + "`n" + @'
  })
  if ($script:Out.Count) { , $script:Out[-1] }
} catch { @{ __err = $_.Exception.Message; __at = [string]$_.ScriptStackTrace } }
'@).AddArgument($arg).AddArgument($script:WQ).AddArgument($PSScriptRoot).AddArgument($script:Workspace)
    $h = $ps.BeginInvoke()
    while (-not $h.IsCompleted) {
      Read-WorkerLog
      if ($script:WQ.ask) { $q = $script:WQ.ask; $script:WQ.ask = ''; $script:WQ.ans = [bool](Confirm-User $q) }
      [Windows.Forms.Application]::DoEvents()
      if ($script:Closed -and -not $Finish) { [void]$ps.BeginStop($null, $null); $ps = $null; return $null }
      Start-Sleep -Milliseconds 12
    }
    $out = @($ps.EndInvoke($h)); Read-WorkerLog
    $r = $null; if ($out.Count) { $r = $out[-1]; if ($r -is [psobject] -and $r.BaseObject -is [hashtable]) { $r = $r.BaseObject } }
    if ($r -is [hashtable] -and $r.ContainsKey('__err')) { Write-Log "Lỗi: $($r.__err)" 'error'; Add-ErrorLog 'window' $r.__err $r.__at; return $null }
    return $r
  } finally { if ($ps) { $ps.Dispose() }; $script:Working = $false }
}
function Read-WorkerLog { while ($script:WQ.log.Count) { $l = $script:WQ.log.Dequeue(); Write-Log $l[0] $l[1] } }

function Update-View {   # look at the PC again
  $px = S 34
  $v = Invoke-Worker {
    $cs = Get-CadStatus; $ks = Get-ClientStatus; $conn = Get-Connections; $ads = $cs.adscivil
    $v = @{ cad = @{}; ai = @{}; conn = $conn; server = ([bool]$env:STEVECAD_DRYRUN -or (Test-ServerInstalled)); dir2026 = [string]$ads.dir2026
            ads26 = [bool]($ads.dir2026 -and $ads.dir2027); on26 = [bool](Test-Ads2026Autoload $ads.dir2026) }
    foreach ($c in $script:CadListAll) { $v.cad[$c] = @{ ok = [bool]$cs[$c].ok; info = [string]$cs[$c].info } }
    foreach ($c in $script:ClientList) { $v.ai[$c] = @{ ok = [bool]$ks[$c].ok; hint = [string]$ks[$c].hint } }
    # logos next to the state; -Refresh of the launchers finds a CAD installed while the window is open
    $script:LauncherCache = @{}; $script:AiIconCache = @{}; $script:Dark = $a.theme -eq 'dark'
    New-Item -ItemType Directory -Force $a.dir | Out-Null
    foreach ($c in $script:CadListAll + $script:ClientList) {
      try {
        $src = $null
        if ($v.cad[$c]) { if ($v.cad[$c].ok) { $src = Get-CadIconSource $c } } else { $script:IsGui = $true; try { $src = Get-AiIconSource $c } finally { $script:IsGui = $false } }
        $f = Join-Path $a.dir "logo-$c-$($a.px)-$($a.theme).png"
        $b = $(if ($src) { Get-IconBitmap $src $a.px }); if ($b) { $b.Save($f, [Drawing.Imaging.ImageFormat]::Png); $b.Dispose() }
      } catch {}
    }
    $v
  } @{ px = $px; theme = $script:Theme; dir = $script:CacheDir }
  if (-not $v -or $script:Closed) { return }
  $script:Ready = $true; Save-CachedView $v
  $queued = $script:Queued; if ($queued) { $script:Phase = '' }
  Set-View $v
  if ($queued) { Set-Phase 'work' 'Đang chuẩn bị…' }   # goTimer goes on
}

# =====================================================================
# log
# =====================================================================
function Add-LogText($m, $lvl) {
  $col = @{ ok = $Pal.green; warn = $Pal.warn; error = $Pal.red; title = $Pal.accent; detail = $Pal.faint }[$lvl]
  if (-not $col) { $col = $Pal.text }
  $log.SelectionStart = $log.TextLength; $log.SelectionLength = 0; $log.SelectionColor = $col
  $log.AppendText($m + "`n"); $log.ScrollToCaret()
}
# the log line -> one short sentence for the home page ('' = nothing new to say)
function Get-PlainStep([string]$m) {
  switch -Regex ($m.Trim()) {
    '^\[(.+?)\] chuẩn bị'                                  { return "Đang chuẩn bị $($Matches[1])…" }
    '^\[(.+?)\] kiểm tra'                                  { return "Đang kiểm tra $($Matches[1])…" }
    '^\[Steve AI\]'                                         { return 'Đang thêm nút Steve AI vào CAD…' }
    '^\[(.+?)\]$'                                           { return "Đang nối $($Matches[1])…" }
    'Đang cài (.+?)( \(|\.\.\.)'                           { return "Đang cài $($Matches[1])…" }
    'thư viện Python|môi trường Python|tải Python'       { return 'Đang cài thư viện, lần đầu mất 1-3 phút…' }
  }
  return ''
}
$script:LogSink = {
  param($m, $lvl)
  [void]$script:LogLines.Add(@($m, $lvl)); if ($script:LogLines.Count -gt 600) { $script:LogLines.RemoveRange(0, 100) }
  if ($script:Built.conn) { Add-LogText $m $lvl }
  if ($script:Phase -eq 'work') { $t = Get-PlainStep $m; if ($t) { Set-Status $t } }
}
$script:ConfirmSink = { param($q) [Windows.Forms.MessageBox]::Show($form, $q, $script:AppName, 'YesNo', 'Question') -eq 'Yes' }

function Invoke-Busy([scriptblock]$job) {
  $script:Busy = $true; Set-ConnButtons $false
  $form.UseWaitCursor = $false
  try { & $job } catch { Write-Log "LỖI: $($_.Exception.Message)" 'error'; Add-ErrorLog 'window' $_.Exception.Message $_.ScriptStackTrace }
  finally { $script:Busy = $false; Set-ConnButtons $true }
}

# =====================================================================
# menu •••: everything that is not needed to connect and start
# =====================================================================
$menu = New-Object Windows.Forms.ContextMenuStrip; $menu.Font = $Fnt.n
function Show-Menu { $menu.Show($bMenu, (New-Object Drawing.Point $bMenu.Width, $bMenu.Height), [Windows.Forms.ToolStripDropDownDirection]::BelowLeft) }
function New-MenuItem($parent, [string]$text, [scriptblock]$click, $color = $null) {
  $m = New-Object Windows.Forms.ToolStripMenuItem $text.Replace('&', '&&'); $m.ForeColor = $(if ($color) { $color } else { $Pal.text })
  if ($click) { $m.add_Click($click) }
  [void]$parent.Add($m); return $m
}
function New-MenuTick($parent, [string]$text, [bool]$on, [scriptblock]$click) { $m = New-MenuItem $parent $text $null; $m.CheckOnClick = $true; $m.Checked = $on; if ($click) { $m.add_Click($click) }; return $m }
function Set-Trust([bool]$on) {
  Set-Setting 'TrustAcad' $on; $miTrust.Checked = $on
  $done = Set-AcadTrust $on
  try { Write-CadLisp } catch {}   # the LISP keeps the list too (steveai-trust)
  if (-not $done) { [void][Windows.Forms.MessageBox]::Show($form, 'AutoCAD / Civil 3D đang mở. Đóng hết rồi mở lại Steve AI Connect để áp dụng.', $script:AppName, 'OK', 'Information') }
}
$script:Examples = 'Bản vẽ có những layer nào?', 'Tổng chiều dài layer TIM', 'Ghi kích thước đối tượng', 'Dựng cống 3D từ bản vẽ'
function Initialize-Menu {   # after the first paint
  $menu.Renderer = New-Object SteveCad.MenuSkin
  $it = $menu.Items; $line = { [void]$it.Add((New-Object Windows.Forms.ToolStripSeparator)) }
  [void](New-MenuItem $it 'Đổi phần mềm, trợ lý' { Show-Choose })
  [void](New-MenuItem $it 'Công cụ & Skill' { Show-Page 'tools' })
  $ex = New-MenuItem $it 'Câu lệnh mẫu (bấm để chép)' $null
  foreach ($t in $script:Examples) { [void](New-MenuItem $ex.DropDownItems $t { [Windows.Forms.Clipboard]::SetText($this.Text); Set-Status "Đã chép “$($this.Text)”. Dán vào khung chat bằng Ctrl+V." $Pal.green $moreLink.Text; $script:HoldText = [DateTime]::Now.AddSeconds(6) }) }
  [void](New-MenuItem $it 'Thư mục làm việc AI' { New-Item -ItemType Directory -Force $script:Workspace | Out-Null; Start-Process explorer.exe $script:Workspace })
  $script:miConn = New-MenuItem $it 'Kết nối nâng cao: từng mục, kiểm tra, ngắt, nhật ký' { Show-Page 'conn' }
  & $line
  $script:miOpt = New-MenuItem $it 'Tùy chọn' $null; $o = $script:miOpt.DropDownItems
  $script:mi26 = New-MenuTick $o 'ADSCivil 2026: tự nạp trợ lý ADSAI khi khởi động' $false
  $script:miScript = New-MenuTick $o 'Cho AI chạy script Python trong ZWCAD/AutoCAD (nâng cao)' ([bool](Get-Setting 'AllowScript' $false)) { Set-Setting 'AllowScript' ([bool]$miScript.Checked) }
  $script:miTrust = New-MenuTick $o 'AutoCAD / Civil 3D: thêm Steve AI vào Trusted Locations' ([bool](Get-Setting 'TrustAcad' $true)) { Set-Trust ([bool]$miTrust.Checked) }
  $script:miTerm = New-MenuTick $o 'Mở Steve AI bằng cửa sổ terminal (kiểu cũ)' ([bool](Get-Setting 'UseTerminal' $false)) { Set-Setting 'UseTerminal' ([bool]$miTerm.Checked) }
  $script:miAuto = New-MenuTick $o 'Tự động cập nhật khi có bản mới' ([bool](Get-Setting 'AutoUpdate' $false)) { Set-Setting 'AutoUpdate' ([bool]$miAuto.Checked) }
  $script:miNotice = New-MenuTick $o 'Báo bản mới khi mở CAD' ([bool](Get-Setting 'UpdateNotice' $true)) { Set-Setting 'UpdateNotice' ([bool]$miNotice.Checked) }
  $script:miAllow = New-MenuTick $o 'Trợ lý không hỏi khi đọc và vẽ (Claude Code)' ([bool](Get-Setting 'AllowTools' $true)) { Set-Setting 'AllowTools' ([bool]$miAllow.Checked); try { [void](Sync-ToolRules) } catch { Write-Log $_.Exception.Message 'warn' } }
  $script:miErr = New-MenuTick $o 'Tự gửi báo lỗi ẩn danh cho Steve' ((Get-Setting 'SendErrors' $false) -eq $true) { Set-Setting 'SendErrors' ([bool]$miErr.Checked) }
  [void](New-MenuItem $it $(if ($script:Dark) { 'Giao diện sáng' } else { 'Giao diện tối' }) { Set-Setting 'Theme' $(if ($script:Dark) { 'light' } else { 'dark' }); Restart-Self })
  [void](New-MenuItem $it 'Kiểm tra bản cập nhật' { if (-not $script:Busy) { Invoke-UpdateCheckNow } })
  & $line
  [void](New-MenuItem $it 'Chia sẻ skill của tôi' { Show-ShareSkill })
  [void](New-MenuItem $it 'Đề xuất tính năng' { Show-Feature })
  [void](New-MenuItem $it 'Báo lỗi cho Steve' { Show-Report })
  [void](New-MenuItem $it 'Hướng dẫn & hỗ trợ' { Show-Help })
  [void](New-MenuItem $it '☕ Mời Steve ly cà phê' { Show-Coffee })
  [void](New-MenuItem $it 'Giới thiệu & ghi nguồn' { Show-About })
  [void](New-MenuItem $it 'Điều khoản sử dụng' { [void](Show-Terms -Read) })
  & $line
  $script:miContact = New-MenuItem $it "Hỗ trợ: $($script:Contact)" { [Windows.Forms.Clipboard]::SetText([string]$script:Phone); Set-Status "Đã chép số điện thoại $($script:Phone)." $Pal.green $moreLink.Text; $script:HoldText = [DateTime]::Now.AddSeconds(6) } $Pal.muted
  $script:bUninstall = New-MenuItem $it 'Gỡ cài đặt Steve AI Connect' { Invoke-UninstallAsk } $Pal.red
  # ticking an option keeps the menu open
  $stay = { param($s, $e) if ($e.CloseReason -eq 'ItemClicked' -and $script:miOpt.DropDown.Visible) { $e.Cancel = $true } }
  $menu.add_Closing($stay); $script:miOpt.DropDown.add_Closing($stay)
  foreach ($m in $it) { if ($m -is [Windows.Forms.ToolStripMenuItem] -and $m.HasDropDownItems) { $m.DropDown.Renderer = $menu.Renderer; $m.DropDown.Font = $Fnt.n } }
}
# the options that depend on what is installed
function Update-Options {
  if (-not $script:mi26) { return }
  $v = $script:View; $mi26.Enabled = [bool]$v.ads26
  $mi26.Text = 'ADSCivil 2026: tự nạp trợ lý ADSAI khi khởi động' + $(if ($v.on26) { '  (đang bật)' } elseif (-not $v.dir2026) { '  (không có bản 2026)' } else { '' })
  if (-not $script:OptInit) { $script:OptInit = $true; $mi26.Checked = [bool]$v.on26 }   # off until ticked: it copies files into the ADSCivil 2026 folder for every user of the PC
  $miScript.Enabled = [bool]($v.cad.zwcad.ok -or $v.cad.autocad.ok)
}
function Invoke-UninstallAsk {
  if ($script:Busy -or $script:Working) { return }
  $q = "Gỡ toàn bộ $($script:AppName)?`n`n- Ngắt ZWCAD, AutoCAD, ADSCivil khỏi mọi trợ lý AI`n- Gỡ lệnh AI / STEVEAI, tắt tự nạp ADSCivil 2026`n- Xoá server, shortcut và mục trong Settings > Apps`n`nThư mục làm việc (có API key) được giữ lại."
  if (-not (Confirm-User $q)) { return }
  Show-Page 'conn'
  $script:Removed = $true   # nothing may be written into the folder that was just removed (cache, CAD repair)
  Invoke-Busy { Invoke-Worker { Invoke-Uninstall } -Finish }
  $script:View.conn = @{}; $script:Phase = ''; $bConnect.Enabled = $false; $bTest.Enabled = $false; $bDisconnect.Enabled = $false
}
# errors inside event handlers (PowerShell swallows them): keep them for the report
[Windows.Forms.Application]::add_ThreadException({ param($s, $e) Add-ErrorLog 'window' $e.Exception.Message ([string]$e.Exception.StackTrace) })

# =====================================================================
# conn: advanced connections (built when it is opened)
# =====================================================================
# A selectable tile. The check mark is painted (a hidden CheckBox keeps the state and raises CheckedChanged).
function New-Tile($parent, $key, $title, $x, $y, $w, $h) {
  $cd = New-Card $parent $x $y $w $h
  $i = $cd.inner; $i.Cursor = 'Hand'
  $chk = New-Object Windows.Forms.CheckBox   # state only, never shown
  $box = Put (New-Object Windows.Forms.Panel) 12 12 18 18; $box.BackColor = [Drawing.Color]::Transparent; $box.Cursor = 'Hand'
  $ttl = Put (New-Label $title $Fnt.b $Pal.text) 38 9 ($w - 48) 22; $ttl.Cursor = 'Hand'
  $sub = Put (New-Label '' $Fnt.s $Pal.muted) 38 31 ($w - 48) 18
  $st = Put (New-Link '' $Fnt.s $Pal.muted) 38 49 ($w - 48) 18
  $sub.AutoEllipsis = $true   # long list of versions: the full text is in the tooltip
  $i.Controls.AddRange(@($box, $ttl, $sub, $st))
  $t = @{ key = $key; outer = $cd.outer; inner = $i; chk = $chk; box = $box; ttl = $ttl; sub = $sub; st = $st; ok = $false; conn = $false; url = '' }
  foreach ($c in $i, $box, $ttl, $sub, $st, $chk) { $c.Tag = $t }
  $box.add_Paint({
    param($s, $e)
    $t = $s.Tag; $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'
    $r = New-Object Drawing.Rectangle 1, 1, ($s.Width - 3), ($s.Height - 3)
    $on = $t.chk.Checked -and $t.ok
    $col = if (-not $t.chk.Enabled) { $Pal.disabledLine } elseif ($on) { $Pal.accentBtn } else { $Pal.faint }
    if ($on) {
      $g.FillRectangle((New-Object Drawing.SolidBrush $col), $r)
      $pen = New-Object Drawing.Pen $Pal.onAccent, ([float](S 2))
      $u = $s.Width / 18.0
      $g.DrawLines($pen, [Drawing.PointF[]]@((New-Object Drawing.PointF (4.5 * $u), (9 * $u)), (New-Object Drawing.PointF (7.5 * $u), (12 * $u)), (New-Object Drawing.PointF (13.5 * $u), (5.5 * $u))))
    } else {
      $g.FillRectangle((New-Object Drawing.SolidBrush $(if ($t.chk.Enabled) { $Pal.input } else { $Pal.disabled })), $r)
      $g.DrawRectangle((New-Object Drawing.Pen $col, ([float](S 1.5))), $r)
    }
  })
  foreach ($c in $i, $box, $ttl, $sub) { $c.add_Click({ Switch-Tile $this.Tag }) }
  $st.add_LinkClicked({ if ($this.Tag.url) { Start-Process $this.Tag.url } else { Switch-Tile $this.Tag } })
  # hover
  foreach ($c in $i, $box, $ttl, $sub, $st) {
    $c.add_MouseEnter({ $t = $this.Tag; if ($t.ok -and -not $t.chk.Checked) { $t.inner.BackColor = $Pal.hover } })
    $c.add_MouseLeave({ Set-TileLook $this.Tag })
  }
  $chk.add_CheckedChanged({ Set-TileLook $this.Tag; Update-Dependent })
  return $t
}
function Switch-Tile($t) { if ($t.chk.Enabled) { $t.chk.Checked = -not $t.chk.Checked } }
function Set-TileLook($t) {
  if (-not $t.ok) { $bg = $Pal.disabled; $bd = $Pal.disabledLine; $fg = $Pal.faint }
  elseif ($t.chk.Checked) { $bg = $Pal.accentSoft; $bd = $Pal.accent; $fg = $Pal.text }
  else { $bg = $Pal.surface; $bd = $Pal.line; $fg = $Pal.text }
  $t.outer.BackColor = $bd; $t.inner.BackColor = $bg; $t.ttl.ForeColor = $fg
  # 2px border when selected
  $p = if ($t.chk.Checked -and $t.ok) { 2 } else { 1 }
  $t.inner.SetBounds($p, $p, $t.outer.Width - 2 * $p, $t.outer.Height - 2 * $p)
  $t.box.Invalidate()
}
function Set-TileStatus($t, $ok, $conn, $sub, $status, $color, $url = '', $tipText = '') {
  $t.ok = $ok; $t.conn = $conn; $t.url = $url
  $t.chk.Enabled = $ok -or ($t.key -eq 'antigravity')   # installed by "Kết nối\"
  $t.sub.Text = $sub; $t.sub.ForeColor = $(if ($sub -like '⚠*') { $Pal.warn } else { $Pal.muted })
  $t.st.Text = $status; $t.st.LinkColor = $color; $t.st.ActiveLinkColor = $color
  $t.st.LinkBehavior = $(if ($url) { 'AlwaysUnderline' } else { 'NeverUnderline' })
  $t.st.Cursor = $(if ($url) { 'Hand' } else { 'Default' })
  if ($tipText) { foreach ($c in $t.inner, $t.sub, $t.st, $t.ttl) { $tip.SetToolTip($c, $tipText) } }
  Set-TileLook $t
}
$script:cadTile = @{}; $script:aiTile = @{}
$Url = @{ claude = 'https://claude.ai/download'; claudecode = 'https://claude.com/claude-code'
          codex = 'ms-windows-store://search/?query=Codex'; antigravity = 'https://antigravity.google/' }
function Initialize-Conn {
  [void](Add-Caption $pgConn '1. Phần mềm' 16 12)
  $backHome = Put (New-Link '←  Về màn hình chính' $Fnt.s $Pal.accent) 566 12 180 18; $backHome.TextAlign = 'TopRight'
  $backHome.add_LinkClicked({ Show-Page 'home' }); $pgConn.Controls.Add($backHome)
  $x = 14; foreach ($c in $script:CadListAll) { $script:cadTile[$c] = New-Tile $pgConn $c $script:CadLabel[$c] $x 32 140 74; $x += 148 }
  [void](Add-Caption $pgConn '2. Trợ lý AI' 16 120)
  $x = 14
  $tileName = @{ claude = 'Claude Desktop'; claudecode = 'Claude Code'; codex = 'ChatGPT'; antigravity = 'Antigravity' }
  foreach ($c in $script:ClientList) { $script:aiTile[$c] = New-Tile $pgConn $c $tileName[$c] $x 140 176 74; $tip.SetToolTip($script:aiTile[$c].ttl, $script:ClientLabel[$c]); $x += 186 }
  [void](Add-Caption $pgConn '3. Kết nối' 16 228 200)
  $script:bConnect    = Put (New-Button 'Kết nối' 'primary') 14 256 150 38
  $script:bTest       = Put (New-Button 'Kiểm tra') 174 256 110 38
  $script:bDisconnect = Put (New-Button 'Ngắt kết nối') 294 256 124 38
  $script:hint = Put (New-Label '' $Fnt.s $Pal.warn) 432 266 314 20
  $tip.SetToolTip($bConnect, 'Nối các CAD đã chọn với các trợ lý AI đã chọn')
  $tip.SetToolTip($bTest, 'Thử chạy server và đọc bản vẽ đang mở')
  $tip.SetToolTip($bDisconnect, 'Gỡ kết nối giữa các CAD và trợ lý AI đã chọn (chỉ bật khi có cặp đang kết nối)')
  $pgConn.Controls.AddRange(@($bConnect, $bTest, $bDisconnect, $hint))
  [void](Add-Caption $pgConn 'Nhật ký' 16 308)
  $logBox = Put (New-Object Windows.Forms.Panel) 14 328 732 152; $logBox.BackColor = $Pal.line
  $script:log = New-Object Windows.Forms.RichTextBox
  $log.SetBounds(1, 1, $logBox.Width - 2, $logBox.Height - 2); $log.ReadOnly = $true; $log.BorderStyle = 'None'
  $log.BackColor = $Pal.surface; $log.ForeColor = $Pal.text; $log.Font = $Fnt.s; $log.LanguageOption = 'UIFonts'   # Segoe UI: full Vietnamese glyphs
  $logBox.Controls.Add($log); $pgConn.Controls.Add($logBox)
  $clr = Put (New-Link 'Xoá' $Fnt.s $Pal.accent) 700 308 44 18; $clr.TextAlign = 'TopRight'
  $clr.add_LinkClicked({ $log.Clear(); $script:LogLines.Clear() }); $pgConn.Controls.Add($clr)
  Set-DarkScroll $log
  foreach ($l in @($script:LogLines)) { Add-LogText $l[0] $l[1] }   # what happened before the page was opened

  $bConnect.add_Click({
    if ($script:Working) { return }
    $a = @{ cads = @(Get-Picked $cadTile $script:CadListAll); clis = @(Get-Picked $aiTile $script:ClientList); ads26 = [bool]($mi26.Checked -and $mi26.Enabled) }
    $r = Invoke-Busy { Set-Setting 'AllowScript' ([bool]$miScript.Checked); Invoke-Worker { [bool]@(Invoke-Connect $a.cads $a.clis $a.ads26 '')[-1] } $a -Finish }
    if ($script:Closed) { return }
    Update-View; if ($r -ne $true) { return }
    # next step: start the selected CAD programs that are not running, and Steve AI
    $go = @(Get-CadsToStart $a.cads | ForEach-Object { $l = Get-CadLauncher $_; if ($l) { @{ cad = $_; id = $l.id; label = $l.label } } })
    $doAi = @($a.clis | Where-Object { $_ -in $script:LaunchClients }).Count -gt 0
    $what = @(); if ($go) { $what += (($go | ForEach-Object { $_.label }) -join ', ') }; if ($doAi) { $what += 'cửa sổ Steve AI' }
    if (-not $what) { return }
    if (Confirm-User "Kết nối xong.`n`nMở $($what -join ' và ') để bắt đầu làm việc ngay?") {
      foreach ($g in $go) { try { Start-Cad $g.cad $g.id } catch { Write-Log $_.Exception.Message 'error' } }
      if ($doAi) { Open-SteveAI }
      Show-Page 'home'
    }
  })
  $bDisconnect.add_Click({
    if ($script:Working) { return }
    $a = @{ cads = @(Get-Picked $cadTile $script:CadListAll); clis = @(Get-Picked $aiTile $script:ClientList); ads26 = [bool]($mi26.Checked -and $mi26.Enabled) }
    Invoke-Busy { Invoke-Worker { Invoke-Disconnect $a.cads $a.clis $a.ads26 } $a -Finish }
    if (-not $script:Closed) { Update-View }
  })
  $bTest.add_Click({
    if ($script:Working) { return }
    $a = @{ cads = @(Get-Picked $cadTile $script:CadListAll) }
    Invoke-Busy { Invoke-Worker { Invoke-Test $a.cads } $a }
  })
  if ($script:View) { Update-Conn }
}
function Set-ConnButtons([bool]$on) {
  if (-not $script:Built.conn) { return }
  if ($on) { Update-Dependent } else { foreach ($b in $bConnect, $bTest, $bDisconnect) { $b.Enabled = $false } }
}
function Get-Picked($tiles, $order) { @($order | Where-Object { $tiles[$_].chk.Checked -and $tiles[$_].chk.Enabled }) }
# buttons are enabled only when the selection makes sense
function Update-Dependent {
  if (-not $script:Built.conn -or -not $script:bDisconnect -or -not $script:View -or $script:Busy) { return }
  $pc = @(Get-Picked $cadTile $script:CadListAll); $pa = @(Get-Picked $aiTile $script:ClientList)
  $nc = $pc.Count; $na = $pa.Count
  $bConnect.Enabled = $nc -gt 0 -and $na -gt 0; $bTest.Enabled = $nc -gt 0
  # Ngắt kết nối: only when a picked assistant is really connected to a picked CAD
  $bDisconnect.Enabled = @($pa | Where-Object { $cl = $_; @($script:View.conn.$cl | Where-Object { $_ -in $pc }).Count }).Count -gt 0
  $hint.Text = if ($nc -eq 0 -and $na -eq 0) { '← Chọn phần mềm (bước 1) và trợ lý AI (bước 2)' }
               elseif ($nc -eq 0) { '← Chọn thêm một phần mềm (bước 1)' } elseif ($na -eq 0) { '← Chọn thêm một trợ lý AI (bước 2)' }
               else { "✓  Đã chọn $nc phần mềm · $na trợ lý" }
  $hint.ForeColor = $(if ($nc -gt 0 -and $na -gt 0) { $Pal.green } else { $Pal.warn })
}
function Update-Conn {
  $v = $script:View
  foreach ($c in $script:CadListAll) {
    $users = @($script:ClientList | Where-Object { Test-Linked $c $_ } | ForEach-Object { $script:ClientLabel[$_] })
    $ok = [bool]$v.cad.$c.ok; $isConn = $ok -and $users.Count -gt 0; $info = [string]$v.cad.$c.info
    $st = if (-not $ok) { 'Chưa cài trên máy' } elseif ($isConn) { "●  Nối $($users.Count) trợ lý" } else { '○  Chưa kết nối' }
    $sub = if ($ok) { $info -replace "^$([regex]::Escape($script:CadLabel[$c]))\s*", '' } elseif ($c -eq 'adscivil' -and $v.dir2026) { "⚠ $info" } else { '' }
    Set-TileStatus $cadTile[$c] $ok $isConn $sub $st $(if ($isConn) { $Pal.green } else { $Pal.faint }) '' $(if ($isConn) { 'Đang nối với: ' + ($users -join ', ') } else { $info })
    if (-not $ok) { $cadTile[$c].chk.Checked = $false }
  }
  foreach ($c in $script:ClientList) {
    $mine = @($v.conn.$c | Where-Object { $_ }); $ok = [bool]$v.ai.$c.ok; $isConn = $mine.Count -gt 0
    if (-not $ok -and $c -ne 'antigravity') { Set-TileStatus $aiTile[$c] $false $false '' 'Chưa cài  ·  tải về' $Pal.accent $Url[$c] $v.ai.$c.hint }
    elseif (-not $ok) { Set-TileStatus $aiTile[$c] $true $false 'Tự cài khi kết nối' '○  Chưa cài' $Pal.faint '' $v.ai.$c.hint }
    else {
      $sub = if ($c -in $script:LaunchClients) { 'cửa sổ lệnh' } else { 'ứng dụng' }
      $st = if ($isConn) { "●  Đã nối $($mine.Count) CAD" } else { '○  Chưa kết nối' }
      $tipText = if ($isConn) { 'Đang nối: ' + (($mine | ForEach-Object { $script:CadLabel[$_] }) -join ', ') } else { 'Đã cài, chưa kết nối' }
      Set-TileStatus $aiTile[$c] $true $isConn $sub $st $(if ($isConn) { $Pal.green } else { $Pal.faint }) '' $tipText
    }
  }
  Update-Dependent
}

# =====================================================================
# tools: Công cụ & Skill (built when it is opened)
# =====================================================================
function Initialize-Tools {
  . (Join-Path $PSScriptRoot 'catalog.ps1')
  $script:Skills = @(Get-SkillList)
  $script:nTools = ($script:ToolCatalog.Values | ForEach-Object { $_.Count } | Measure-Object -Sum).Sum
  $script:SecFont = New-Font 'Segoe UI Semibold' 8.25
  $pt = Put (New-Label 'Cứ gõ yêu cầu bằng lời, AI tự chọn tool. Nhấp đúp một skill để chạy ngay.' $Fnt.s $Pal.muted) 16 12 560 18
  $searchBox = Put (New-Object Windows.Forms.Panel) 14 38 320 30; $searchBox.BackColor = $Pal.line
  $script:search = New-Object Windows.Forms.TextBox; $search.Font = $Fnt.n; $search.BorderStyle = 'None'
  $search.BackColor = $Pal.input; $search.ForeColor = $Pal.text
  $searchIn = New-Object Windows.Forms.Panel; $searchIn.SetBounds(1, 1, $searchBox.Width - 2, $searchBox.Height - 2); $searchIn.BackColor = $Pal.input
  $search.SetBounds((S 8), [int](($searchIn.Height - $search.PreferredHeight) / 2), $searchIn.Width - (S 16), $search.PreferredHeight)
  $searchIn.Controls.Add($search); $searchBox.Controls.Add($searchIn)
  $script:cnt = Put (New-Label '' $Fnt.s $Pal.muted) 346 44 400 18
  $script:lv = Put (New-Object Windows.Forms.ListView) 14 76 732 404
  $lv.View = 'Details'; $lv.FullRowSelect = $true; $lv.HeaderStyle = 'Nonclickable'; $lv.BorderStyle = 'FixedSingle'
  $lv.Font = $Fnt.s; $lv.ShowItemToolTips = $true; $lv.MultiSelect = $false
  $lv.BackColor = $Pal.surface; $lv.ForeColor = $Pal.text
  # taller rows: a 1 x rowheight image list
  $script:il = New-Object Windows.Forms.ImageList; $il.ImageSize = New-Object Drawing.Size (S 22), (S 24); $il.ColorDepth = 'Depth32Bit'; $lv.SmallImageList = $il
  [void]$lv.Columns.Add('Tool', (S 150)); [void]$lv.Columns.Add('Chức năng', (S 270)); [void]$lv.Columns.Add('Ví dụ bạn có thể gõ', (S 290))
  $lv.OwnerDraw = $true
  $lv.add_DrawItem({
    param($s, $e)
    if ("$($e.Item.Tag)" -ne 'hdr') { $e.DrawDefault = $true; return }
    # section row: one band across all columns
    $b = $e.Bounds
    $e.Graphics.FillRectangle((New-Object Drawing.SolidBrush $Pal.accentSoft), $b)
    $r = New-Object Drawing.Rectangle ($b.X + (S 6)), $b.Y, ($b.Width - (S 6)), $b.Height
    [Windows.Forms.TextRenderer]::DrawText($e.Graphics, $e.Item.Text, $script:SecFont, $r, $Pal.accent, [Windows.Forms.TextFormatFlags]'VerticalCenter, Left')
  })
  $lv.add_DrawSubItem({ param($s, $e) if ("$($e.Item.Tag)" -ne 'hdr') { $e.DrawDefault = $true } })
  $lv.add_ItemSelectionChanged({ param($s, $e) if ($e.IsSelected -and "$($e.Item.Tag)" -eq 'hdr') { $e.Item.Selected = $false } })
  $lv.add_DrawColumnHeader({
    param($s, $e)
    $e.Graphics.FillRectangle((New-Object Drawing.SolidBrush $Pal.surface), $e.Bounds)
    $e.Graphics.DrawLine((New-Object Drawing.Pen $Pal.line), $e.Bounds.Left, $e.Bounds.Bottom - 1, $e.Bounds.Right, $e.Bounds.Bottom - 1)
    $r = New-Object Drawing.Rectangle ($e.Bounds.X + (S 6)), $e.Bounds.Y, ($e.Bounds.Width - (S 6)), $e.Bounds.Height
    [Windows.Forms.TextRenderer]::DrawText($e.Graphics, $e.Header.Text.ToUpper(), $Fnt.cap, $r, $Pal.muted, [Windows.Forms.TextFormatFlags]'VerticalCenter, Left, EndEllipsis')
  })
  $pgTools.Controls.AddRange(@($pt, $searchBox, $cnt, $lv))
  $backT = Put (New-Link '←  Về màn hình chính' $Fnt.s $Pal.accent) 586 12 160 18; $backT.TextAlign = 'TopRight'
  $backT.add_LinkClicked({ Show-Page 'home' }); $pgTools.Controls.Add($backT)
  $search.add_TextChanged({ Fill-Tools $search.Text })
  $lv.add_DoubleClick({
    $it = $lv.SelectedItems | Select-Object -First 1
    if ($it -and "$($it.Tag)" -like 'skill:*' -and -not $script:Busy) { Show-Page 'home'; Open-SteveAI "$($it.Tag)".Substring(6) }
  })
  Set-DarkScroll $lv; Fill-Tools ''
  # the header ends before the scroll bar and Windows leaves a white corner there
  $corner = New-Object Windows.Forms.Panel; $corner.BackColor = $Pal.surface; $sbw = [Windows.Forms.SystemInformation]::VerticalScrollBarWidth; $corner.SetBounds(($lv.Right - $sbw - 6), $lv.Top, ($sbw + 6), (S 20)); $pgTools.Controls.Add($corner); $corner.BringToFront()
  try { [void][SteveCad.Win]::SendMessage($search.Handle, 0x1501, [IntPtr]1, 'Tìm tool, ví dụ: kích thước, 3D, PDF...') } catch {}
}
function Add-Section([string]$title) {
  $h = New-Object Windows.Forms.ListViewItem($title); $h.Tag = 'hdr'; $h.Font = $script:SecFont
  $h.ForeColor = $Pal.accent; $h.BackColor = $Pal.accentSoft; [void]$h.SubItems.Add(''); [void]$h.SubItems.Add('')
  [void]$lv.Items.Add($h); return $h
}
function Fill-Tools([string]$q) {
  $q = $q.Trim().ToLower(); $qa = (ConvertTo-Ascii $q)
  $hit = { param($parts) if (-not $q) { return $true }; $s = ($parts -join ' ').ToLower(); return ($s.Contains($q) -or (ConvertTo-Ascii $s).Contains($qa)) }
  foreach ($s in $script:Skills) {   # illustrated icon of each skill, centred in the row
    if ($il.Images.ContainsKey($s.name)) { continue }
    $cell = New-Object Drawing.Bitmap (S 22), (S 24); $gc = [Drawing.Graphics]::FromImage($cell); $ic = New-SkillIcon $s.name (S 18)
    $gc.DrawImageUnscaled($ic, (S 1), (S 3)); $gc.Dispose(); $ic.Dispose(); $il.Images.Add($s.name, $cell)
  }
  $lv.BeginUpdate(); $lv.Items.Clear(); $n = 0
  $sk = @($script:Skills | Where-Object { & $hit @($_.name, $_.title, $_.description) })
  if ($sk) {
    [void](Add-Section 'SKILL  ·  quy trình nhiều bước, nhấp đúp để chạy')
    foreach ($s in $sk) {
      $it = New-Object Windows.Forms.ListViewItem($s.title); $it.ImageKey = $s.name; [void]$it.SubItems.Add($s.description); [void]$it.SubItems.Add("/$($s.name)  ·  lệnh CAD: AI-$($s.name.ToUpper())")
      $it.Tag = "skill:$($s.name)"; $it.ForeColor = $Pal.accent; $it.ToolTipText = $s.description; [void]$lv.Items.Add($it); $n++
    }
  }
  foreach ($cat in $script:ToolCatalog.Keys) {
    $rows = @($script:ToolCatalog[$cat] | Where-Object { & $hit @($_[0], $_[1], $_[2], $cat) })
    if (-not $rows) { continue }
    [void](Add-Section "ZWCAD / AUTOCAD  ·  $($cat.ToUpper())")
    foreach ($r in $rows) {
      $it = New-Object Windows.Forms.ListViewItem($r[0]); [void]$it.SubItems.Add($r[1]); [void]$it.SubItems.Add($r[2])
      $it.ToolTipText = "$($r[1])`nVí dụ: $($r[2])"; [void]$lv.Items.Add($it); $n++
    }
  }
  if (& $hit @('adscivil tuyen trac doc tieu chuan tcvn', 'ADSCivil')) {
    [void](Add-Section 'ADSCIVIL')
    $it = New-Object Windows.Forms.ListViewItem('(nghiệp vụ)')
    [void]$it.SubItems.Add('Tuyến, trắc dọc, siêu cao, mạng cống, san nền, tiêu chuẩn TCVN')
    [void]$it.SubItems.Add('Kiểm tra bán kính cong theo TCVN 4054'); [void]$lv.Items.Add($it); $n++
    $it = New-Object Windows.Forms.ListViewItem('(số lượng)')
    [void]$it.SubItems.Add('Khoảng 49 tool với bản 2026, khoảng 290 tool với bản 2027')
    [void]$it.SubItems.Add('Hướng dẫn tôi thiết kế trắc dọc'); [void]$lv.Items.Add($it); $n++
  }
  $lv.EndUpdate()
  $cnt.Text = $(if ($q) { "$n kết quả" } else { "$nTools tool cho ZWCAD / AutoCAD  ·  $($script:Skills.Count) skill" })
}

# =====================================================================
# window life
# =====================================================================
# every 3 s: does the line under the button still say the truth?
$timer = New-Object Windows.Forms.Timer; $timer.Interval = 3000
$script:LiveTick = 0; $script:HoldText = [DateTime]::MinValue; $script:Removed = $false
$timer.add_Tick({
  if ($script:Busy -or $script:Removed) { return }
  if ($script:Phase -eq 'open' -and [DateTime]::Now -gt $script:HoldText) { try { Update-Home } catch {} }
  if (Test-Stale) { return }   # old code must not write the CAD files of the new build
  # every 15 s: a ZWCAD that runs without the Steve AI menu gets it
  $script:LiveTick++
  if ($env:STEVECAD_SELFTEST -or $env:STEVECAD_DRYRUN -or $script:Working -or $script:LiveTick % 5 -ne 2) { return }
  $r = Invoke-Worker {
    # ZWCAD closed: write its start-up entry again (it overwrote the list on exit)
    try { if (-not @(Get-CadProcess 'zwcad').Count -and -not (Test-CadAddon 'zwcad')) { Repair-CadAddon } } catch {}
    try { if ((Update-RunningZwcad) -eq 'ok') { Write-Log 'ZWCAD đang mở: đã nạp lệnh AI và tab ribbon Steve AI.' 'ok' } } catch {}
    @{ live = @($script:LiveLog) }
  }
  if ($r) { $script:LiveLog = New-Object Collections.ArrayList (, @($r.live)) }   # for the report (Get-Diagnostics runs in this thread)
})

# a CAD ribbon button asked for one part of this window (-Open, or a file written by a second start)
$script:Opening = $false
function Show-Front {
  if ($form.WindowState -eq 'Minimized') { $form.WindowState = 'Normal' }
  $top = @($form.OwnedForms | Where-Object { $_.Visible })[-1]; if (-not $top) { $top = $form }
  $top.TopMost = $true; $top.TopMost = $false; $top.Activate()
}
# a CAD without the chat panel: the sign-up page itself (address in chat\web\adscivil.js)
function Get-TrialUrl { try { if ([IO.File]::ReadAllText((Join-Path $script:Root 'chat\bin\web\adscivil.js')) -match "(?m)^\s*trialUrl:\s*'(https://[^']+)'") { return $Matches[1] } } catch {}; return '' }
function Open-Trial { $u = Get-TrialUrl; if ($u) { Start-Process $u } else { [void][Windows.Forms.MessageBox]::Show($form, 'Đăng ký dùng thử ADSCivil BIM: liên hệ Steve Tran, 0987 779 228.', $script:AppName, 'OK', 'Information') } }
function Open-Part([string]$part) {
  Show-Front
  if ($script:Opening -or $script:Busy -or $form.OwnedForms.Count) { return }   # a dialog or a job is on: only bring it to the front
  $script:Opening = $true
  try {
    switch ($part) {
      'home' { Show-Page 'home' } 'share' { Show-ShareSkill } 'feature' { Show-Feature } 'diag' { Show-Report } 'help' { Show-Help } 'update' { Invoke-UpdateCheckNow }
      'adscivil' { Open-Trial }
      'options' { if ($script:Page -ne 'home') { Show-Page 'home' }; Show-Menu }
    }
  } finally { $script:Opening = $false }
}
$openTimer = New-Object Windows.Forms.Timer; $openTimer.Interval = 300
$openTimer.add_Tick({
  $p = $script:OpenNext; $script:OpenNext = ''
  if ($script:OpenFile -and [IO.File]::Exists($script:OpenFile)) {
    try { $p = [IO.File]::ReadAllText($script:OpenFile).Trim(); if (-not $p) { return }; [IO.File]::Delete($script:OpenFile) } catch { return }   # still being written: next tick
  }
  if ($p) { try { Open-Part $p } catch { Add-ErrorLog 'open' $_.Exception.Message $_.ScriptStackTrace } }
})

$form.add_FormClosed({ $script:Closed = $true })
$form.add_Shown({
  $quiet = [bool]($env:STEVECAD_SELFTEST -or $env:STEVECAD_SNAPSHOT)
  [Windows.Forms.Application]::DoEvents()   # paint first, everything else after
  # installs from before the terms, silent installs, or changed terms: asked once, before anything is written on this PC
  if (-not $quiet -and -not (Test-Eula) -and -not (Show-Terms)) { $script:Declined = $true; $form.Close(); return }
  Initialize-Menu
  if (-not $quiet -or $env:STEVECAD_OPENTEST) { $openTimer.Start() }
  try { Update-View } catch { Write-Log "Lỗi đọc trạng thái: $($_.Exception.Message)" 'error' }
  if ($script:Closed) { return }
  if (-not $script:Ready) { $script:Queued = $false; $script:Failed = 'Chưa đọc được phần mềm trên máy.'; $script:Phase = ''; Set-Phase 'fail' $script:Failed $Pal.red 'Xem chi tiết' }
  $timer.Start()
  if ($script:Closed) { return }
  # upkeep, in the second thread: shortcuts after Setup.exe, the CAD commands, the trusted folders of AutoCAD
  try {
    Invoke-Worker {
      if ($a.first) {
        try { Install-Self; Write-Log 'Đã tạo shortcut Steve AI Connect và Steve AI trong menu Start.' 'detail' } catch {}
        if (-not $a.quiet) { . "$AppDir\update.ps1"; Update-Installed }
      }
      try { Repair-CadAddon } catch {}
      # added without a question (Repair-CadAddon above does it, AutoCAD must be closed); someone who said no before stays off
      if (-not $a.quiet -and (Test-CadAddon 'autocad') -and $null -eq (Get-Setting 'TrustAcad' $null)) {
        Set-Setting 'TrustAcad' $true
        Write-Log "AutoCAD / Civil 3D: đã thêm 3 thư mục của Steve AI vào Trusted Locations (tắt trong Tùy chọn): $(@(Get-AcadTrustDirs) -join '; ')" 'detail'
      }
    } @{ first = $script:FirstRun; quiet = $quiet } -Finish | Out-Null
  } catch { Write-Log $_.Exception.Message 'warn' }
  if ($script:Closed) { return }
  $script:Shown = $true
  if (-not $quiet) { try { [void](Send-ErrorReports) } catch {}; try { Start-UpdateCheck } catch {} }
  if ($env:STEVECAD_SELFTEST) {
    # Self-test: use every part of the window for real (with STEVECAD_DRYRUN no CAD / AI is started) and write PASS / FAIL lines to
    # the file named by STEVECAD_SELFTEST. STEVECAD_REGTEST = a script with more steps (tests\home.ps1, tests\window.ps1).
    $res = New-Object Collections.ArrayList
    $try = { param($name, [scriptblock]$act) try { & $act; [void]$res.Add("PASS  $name") } catch { [void]$res.Add("FAIL  $name : $($_.Exception.Message)") } }
    & $try 'tìm phần mềm xong, nút chính có trạng thái' { if (-not $script:Ready -or $script:Phase -notin 'ready', 'open', 'none') { throw "$($script:Ready) $($script:Phase)" } }
    if ($env:STEVECAD_REGTEST) { . $env:STEVECAD_REGTEST }
    & $try 'mở trang nâng cao và quay về' { Show-Page 'conn'; Show-Page 'home' }
    & $try 'trang Công cụ & tìm kiếm' { Show-Page 'tools'; $search.Text = 'kich thuoc'; $n = $lv.Items.Count; $search.Text = ''; if (-not $n -or $lv.Items.Count -le $n) { throw "$n / $($lv.Items.Count)" }; Show-Page 'home' }
    [IO.File]::WriteAllLines($env:STEVECAD_SELFTEST, [string[]]$res, (New-Object Text.UTF8Encoding $false))
    $form.Close(); return
  }
  if ($env:STEVECAD_SNAPSHOT) {   # README screenshots: render the form itself (never the screen)
    if ($env:STEVECAD_SNAPPAGE) { Show-Page $env:STEVECAD_SNAPPAGE }
    if ($env:STEVECAD_SNAPDIALOG) {
      # open the dialog exactly as a click does (ShowDialog), capture it from a timer, then close everything
      $script:SnapTimer = New-Object Windows.Forms.Timer; $script:SnapTimer.Interval = 1200
      $script:SnapTimer.add_Tick({
        $script:SnapTimer.Stop()
        $dl = @([Windows.Forms.Application]::OpenForms | Where-Object { $_ -ne $form })[0]
        if ($dl) {
          $b2 = New-Object Drawing.Bitmap $dl.Width, $dl.Height
          $dl.DrawToBitmap($b2, (New-Object Drawing.Rectangle 0, 0, $dl.Width, $dl.Height)); $b2.Save($env:STEVECAD_SNAPSHOT, [Drawing.Imaging.ImageFormat]::Png); $dl.Close()
        }
      })
      $script:SnapTimer.Start()
      switch ($env:STEVECAD_SNAPDIALOG) { 'about' { Show-About } 'terms' { [void](Show-Terms) } 'terms-read' { [void](Show-Terms -Read) } 'feature' { Show-Feature } 'report' { Show-Report } 'help' { Show-Help } 'share' { Show-ShareSkill } 'update' { Show-Update @{ tag = 'v9.9.9'; notes = 'Bản thử' } } default { Show-Coffee } }
      $form.Close(); return
    }
    Save-Shot $env:STEVECAD_SNAPSHOT; $form.Close()
  }
})
function Save-Shot([string]$file, $ctl = $form) {   # a picture of the window itself, never of the screen
  $ctl.Refresh(); [System.Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 120; [System.Windows.Forms.Application]::DoEvents()
  $bmp = New-Object Drawing.Bitmap $ctl.Width, $ctl.Height
  $ctl.DrawToBitmap($bmp, (New-Object Drawing.Rectangle 0, 0, $ctl.Width, $ctl.Height)); $bmp.Save($file, [Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
}

# the state of last time is on the screen with the first paint
Set-Phase 'find' 'Đang tìm phần mềm trên máy…'
$v0 = Get-CachedView
if ($v0) { try { Set-View $v0 } catch { $script:View = $null; Set-Phase 'find' 'Đang tìm phần mềm trên máy…' } }
[void]$form.ShowDialog()
$timer.Stop(); $openTimer.Stop(); $goTimer.Stop()
