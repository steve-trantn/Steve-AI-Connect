# Steve AI Connect - small illustrated icons (drawn with GDI+, no image files). Dot-sourced by cadmenu.ps1.
# Every icon is drawn on a 32 x 32 grid and scaled, with mid tones that read on light and dark ribbons.
function New-DrawnIcon([string]$name, [int]$size) {
  Add-Type -AssemblyName System.Drawing
  $bmp = New-Object Drawing.Bitmap $size, $size
  $g = [Drawing.Graphics]::FromImage($bmp); $g.SmoothingMode = 'AntiAlias'; $g.PixelOffsetMode = 'HighQuality'; $g.TextRenderingHint = 'AntiAliasGridFit'
  $g.Clear([Drawing.Color]::Transparent); $g.ScaleTransform(($size / 32.0), ($size / 32.0))
  $col = { param($hex) [Drawing.ColorTranslator]::FromHtml($hex) }
  $br = { param($hex) New-Object Drawing.SolidBrush (& $col $hex) }
  $pn = { param($hex, $w) $q = New-Object Drawing.Pen (& $col $hex), ([float]$w); $q.LineJoin = 'Round'; $q.StartCap = 'Round'; $q.EndCap = 'Round'; $q }
  # 'x,y x,y ...' -> points
  $pt = { param($s) , [Drawing.PointF[]]@($s -split ' ' | ForEach-Object { $a = $_ -split ','; New-Object Drawing.PointF ([float]$a[0]), ([float]$a[1]) }) }
  $poly = { param($hex, $s) $g.FillPolygon((& $br $hex), (& $pt $s)) }
  $edge = { param($hex, $w, $s) $g.DrawPolygon((& $pn $hex $w), (& $pt $s)) }
  $line = { param($hex, $w, $s) $g.DrawLines((& $pn $hex $w), (& $pt $s)) }
  $sheet = { param($hex) & $poly $hex '5,2 20,2 27,9 27,30 5,30'; & $poly '#B9C6D6' '20,2 27,9 20,9' }
  $kcsOk = { $g.FillEllipse((& $br '#FFFFFF'), 18, 18, 14, 14); $g.FillEllipse((& $br '#16A34A'), 19, 19, 12, 12); & $line '#FFFFFF' 2 '21.8,25 24.3,27.5 28.3,22.3' }   # Kiểm tra KCS badge
  switch ($name) {
    'cong-3d' {   # box culvert in perspective: front ring with the opening, top and side going back
      & $poly '#8FA3B8' '2,12 12,4 30,4 20,12'
      & $poly '#5F748A' '20,12 30,4 30,21 20,30'
      & $poly '#C3CFDB' '2,12 20,12 20,30 2,30'
      & $poly '#22303F' '6,16 16,16 16,26 6,26'
      & $poly '#3E5266' '6,26 9,23 16,23 16,26'
      & $line '#4B5F74' 1.2 '8,9 26,9'; & $line '#46596D' 1.2 '25,8 25,25.5'
      & $edge '#37495B' 1 '2,12 12,4 30,4 30,21 20,30 2,30'; & $line '#37495B' 1 '2,12 20,12 30,4'; & $line '#37495B' 1 '20,12 20,30'
    }
    'boc-khoi-luong' {   # table with a sum and a ruler
      & $poly '#F4F7FA' '2,2 25,2 25,22 2,22'; & $poly '#2E9E5B' '2,2 25,2 25,8 2,8'
      foreach ($y0 in 12.5, 17) { & $line '#9AAABC' 1 "2,$y0 25,$y0" }; foreach ($x0 in 10, 17.5) { & $line '#9AAABC' 1 "$x0,8 $x0,22" }
      & $edge '#4C6075' 1.2 '2,2 25,2 25,22 2,22'
      & $poly '#F5B301' '6,23 31,23 31,31 6,31'; & $edge '#9A6F00' 1 '6,23 31,23 31,31 6,31'
      foreach ($x0 in 10, 14, 18, 22, 26) { & $line '#6B4E00' 1.2 "$x0,23 $x0,$(if ($x0 -in 14, 22) { 28 } else { 26.5 })" }
    }
    'kiem-tra-ban-ve' {   # drawing sheet, magnifier with a check
      & $sheet '#F4F7FA'; & $edge '#4C6075' 1.2 '5,2 20,2 27,9 27,30 5,30'
      & $line '#3B82F6' 1.6 '9,14 9,9 15,9'; & $line '#9AAABC' 1.4 '9,25 13,25'; & $line '#9AAABC' 1.4 '9,21 11,21'
      $g.FillEllipse((& $br '#FFFFFF'), 12, 11, 14, 14); $g.DrawEllipse((& $pn '#D97706' 2.4), 12, 11, 14, 14); & $line '#D97706' 3.2 '24,23 30,29'
      & $line '#16A34A' 2.4 '15.5,18 18,20.5 22.5,15.5'
    }
    'viet-lisp' {   # code window with ( λ )
      & $poly '#22303F' '2,4 30,4 30,28 2,28'; & $poly '#3B82F6' '2,4 30,4 30,9 2,9'
      foreach ($x0 in 5, 8.5, 12) { $g.FillEllipse((& $br '#FFFFFF'), ($x0 - 1), 5.6, 2, 2) }
      $g.DrawArc((& $pn '#FFC400' 2.4), 6, 12, 9, 13, 110, 140); $g.DrawArc((& $pn '#FFC400' 2.4), 17, 12, 9, 13, -70, 140)
      & $line '#FFFFFF' 2 '14,13 16,15 18.5,24'; & $line '#FFFFFF' 2 '16.3,17.5 13.5,24'
    }
    'tao-skill' {   # star with a plus
      & $poly '#F5B301' '14,2 18,10.5 27,11.5 20.3,17.6 22.2,26.5 14,22 5.8,26.5 7.7,17.6 1,11.5 10,10.5'
      & $edge '#9A6F00' 1 '14,2 18,10.5 27,11.5 20.3,17.6 22.2,26.5 14,22 5.8,26.5 7.7,17.6 1,11.5 10,10.5'
      $g.FillEllipse((& $br '#16A34A'), 17, 17, 14, 14); & $line '#FFFFFF' 2.4 '24,20.5 24,27.5'; & $line '#FFFFFF' 2.4 '20.5,24 27.5,24'
    }
    'chuan-layer' {   # three stacked sheets
      & $poly '#3B82F6' '16,16 30,22 16,29 2,22'; & $edge '#1E4E9C' 1 '16,16 30,22 16,29 2,22'
      & $poly '#F5B301' '16,9.5 30,15.5 16,22.5 2,15.5'; & $edge '#9A6F00' 1 '16,9.5 30,15.5 16,22.5 2,15.5'
      & $poly '#22A45D' '16,3 30,9 16,16 2,9'; & $edge '#0F6B38' 1 '16,3 30,9 16,16 2,9'
    }
    'pdf-sang-cad' {   # red sheet, arrow, blue lines
      & $poly '#DC3B3B' '2,2 13,2 18,7 18,22 2,22'; & $poly '#F4A6A6' '13,2 18,7 13,7'
      & $line '#FFFFFF' 1.6 '5,11 14,11'; & $line '#FFFFFF' 1.6 '5,15 14,15'
      & $line '#16A34A' 2.6 '10,27 19,27'; & $poly '#16A34A' '18,23 23,27 18,31'
      & $line '#3B82F6' 2 '22,20 22,9 30,9 30,20 22,20'; & $line '#3B82F6' 1.4 '22,20 30,9'
    }
    'tdtn2ntd' {   # cross-section (ground line with a road on it), arrow, text file
      & $poly '#C98A3A' '1,15 5,10 9,12 12,8 17,8 20,12 23,9 23,18 1,18'; & $line '#6B4A1F' 1.6 '1,15 5,10 9,12 12,8 17,8 20,12 23,9'
      & $line '#16A34A' 2.6 '4,25 11,25'; & $poly '#16A34A' '10,21 15,25 10,29'
      & $poly '#3B82F6' '17,14 26,14 30,18 30,31 17,31'; & $poly '#8FC1F7' '26,14 30,18 26,18'
      & $line '#FFFFFF' 1.4 '19.5,22 27.5,22'; & $line '#FFFFFF' 1.4 '19.5,25 27.5,25'; & $line '#FFFFFF' 1.4 '19.5,28 25,28'
    }
    'kcs-tuyen' {   # route in plan: curve between two straights, IP points, check badge
      $q = & $pn '#3B82F6' 3.2; $g.DrawBezier($q, 2, 27, 12, 27, 12, 6, 26, 5)
      $g.FillEllipse((& $br '#F5B301'), 0, 24.5, 5, 5); $g.FillEllipse((& $br '#F5B301'), 23.5, 2.5, 5, 5)
      & $kcsOk
    }
    'kcs-sieu-cao' {   # road cross-section tilted on a curve, slope arrow, check badge
      & $poly '#8A97A6' '2,13 26,5 26,9 2,17'; & $line '#F5B301' 1.4 '14,9.2 14.5,9'
      & $poly '#C98A3A' '2,17 26,9 26,13 2,21'
      & $line '#DC3B3B' 2 '4,5 13,2'; & $poly '#DC3B3B' '3,7.5 1,5.5 5,3'
      & $kcsOk
    }
    'kcs-trac-ngang' {   # cross-section with crown and side slopes, width dimension above, check badge
      & $poly '#C98A3A' '1,22 7,15 25,15 31,22'
      & $poly '#5F6B78' '7,15 16,12.5 25,15 25,17 16,14.5 7,17'
      & $line '#FFFFFF' 1.2 '16,12.8 16,14.2'
      & $line '#3B82F6' 1.6 '7,6 25,6'; & $line '#3B82F6' 1.6 '7,3 7,9'; & $line '#3B82F6' 1.6 '25,3 25,9'
      & $poly '#3B82F6' '7,6 10.5,4 10.5,8'; & $poly '#3B82F6' '25,6 21.5,4 21.5,8'
      & $kcsOk
    }
    'kcs-vach-son' {   # road in perspective with edge and centre markings, check badge
      & $poly '#4C5560' '11,2 21,2 31,30 1,30'
      & $line '#F5B301' 1.4 '12,3 3,29'; & $line '#F5B301' 1.4 '20,3 29,29'
      foreach ($y in @(@(3, 7), @(10, 15), @(18, 25))) { & $line '#FFFFFF' 1.8 "16,$($y[0]) 16,$($y[1])" }
      & $kcsOk
    }
    'kcs-bien-bao' {   # warning sign on a post, check badge
      & $line '#7C8FA5' 2.4 '14,24 14,31'
      & $poly '#DC3B3B' '14,1 27,24 1,24'; & $poly '#FFD43B' '14,6.5 22.6,21.5 5.4,21.5'
      & $line '#1F2933' 2.2 '14,10.5 14,16.5'; $g.FillEllipse((& $br '#1F2933'), 12.8, 18, 2.4, 2.4)
      & $kcsOk
    }
    'xuat-ifc' {   # cube with an arrow out
      & $poly '#8FC1F7' '2,11 12,6 22,11 12,16'; & $poly '#3B82F6' '2,11 12,16 12,28 2,23'; & $poly '#1E4E9C' '22,11 12,16 12,28 22,23'
      & $line '#16A34A' 2.8 '18,24 27,24'; & $poly '#16A34A' '25,19 31,24 25,29'
    }
    'khung-ten' {   # sheet with a title block
      & $poly '#F4F7FA' '2,4 30,4 30,28 2,28'; & $poly '#F5B301' '17,20 30,20 30,28 17,28'
      & $edge '#4C6075' 1.4 '2,4 30,4 30,28 2,28'; & $edge '#4C6075' 1 '5,7 27,7 27,17 5,17'
      & $line '#4C6075' 1 '17,28 17,20 30,20'; & $line '#4C6075' 1 '17,24 30,24'; & $line '#4C6075' 1 '23,20 23,28'
    }
    'open' {   # the main button: the program's own mark
      $mk = [Drawing.Image]::FromStream((New-Object IO.MemoryStream (, [IO.File]::ReadAllBytes((Join-Path $PSScriptRoot 'logos\steve.png')))))
      $g.InterpolationMode = 'HighQualityBicubic'; $g.DrawImage($mk, 0, 0, 32, 32); $mk.Dispose()
    }
    'skill' {   # a skill the user made: cog wheel of steps
      foreach ($y0 in 5, 14, 23) { $g.FillEllipse((& $br '#F5B301'), 2, $y0, 6, 6); & $line '#8FA3B8' 3 "13,$($y0 + 3) 29,$($y0 + 3)" }
    }
    'list' { foreach ($y0 in 4, 13, 22) { & $poly '#F5B301' "2,$y0 8,$y0 8,$($y0 + 6) 2,$($y0 + 6)"; & $line '#7C8FA5' 2.6 "13,$($y0 + 3) 29,$($y0 + 3)" } }
    'table' {   # statistics table: gold header row, grid, block squares in the first column
      & $poly '#F5B301' '3,4 29,4 29,10 3,10'
      & $edge '#7C8FA5' 2 '3,4 29,4 29,28 3,28'
      & $line '#7C8FA5' 2 '3,16 29,16'; & $line '#7C8FA5' 2 '3,22 29,22'; & $line '#7C8FA5' 2 '11,10 11,28'; & $line '#7C8FA5' 2 '23,10 23,28'
      & $poly '#0068EC' '5,12 9,12 9,15 5,15'; & $poly '#0068EC' '5,18 9,18 9,21 5,21'
    }
    'connect' {   # two nodes joined
      & $line '#7C8FA5' 3 '8,23 24,9'; $g.FillEllipse((& $br '#0068EC'), 1, 15, 15, 15); $g.FillEllipse((& $br '#F5B301'), 17, 2, 13, 13)
      & $line '#FFFFFF' 2 '5.5,22.5 8,25 12,20'
    }
    'update' {   # arrow up out of a tray
      & $poly '#16A34A' '16,2 27,13 20,13 20,22 12,22 12,13 5,13'; & $line '#5F748A' 3 '4,23 4,29 28,29 28,23'
    }
    'options' {   # three sliders
      foreach ($a0 in @(6, 20), @(16, 10), @(26, 22)) { & $line '#7C8FA5' 2.6 "3,$($a0[0]) 29,$($a0[0])"; $g.FillEllipse((& $br '#0068EC'), ($a0[1] - 4), ($a0[0] - 4), 8, 8) }
    }
    'share' {   # one node to two
      & $line '#7C8FA5' 2.6 '7,16 25,6'; & $line '#7C8FA5' 2.6 '7,16 25,26'
      $g.FillEllipse((& $br '#F5B301'), 1, 10, 12, 12); $g.FillEllipse((& $br '#0068EC'), 20, 1, 10, 10); $g.FillEllipse((& $br '#0068EC'), 20, 21, 10, 10)
    }
    'feature' {   # light bulb
      $g.FillEllipse((& $br '#F5B301'), 6, 1, 20, 20); & $poly '#F5B301' '11,18 21,18 20,24 12,24'
      & $poly '#5F748A' '12,24 20,24 20,28 12,28'; & $line '#5F748A' 2 '14,30 18,30'; & $line '#FFFFFF' 1.8 '16,20 16,13'
    }
    'diag' {   # clipboard with a pulse
      & $poly '#F4F7FA' '4,4 28,4 28,30 4,30'; & $edge '#4C6075' 1.4 '4,4 28,4 28,30 4,30'; & $poly '#5F748A' '11,1 21,1 21,7 11,7'
      & $line '#DC3B3B' 2.2 '7,19 12,19 15,12 18,25 21,19 25,19'
    }
    'adscivil' {   # road running to the horizon between green slopes
      & $poly '#16A34A' '1,30 1,17 13,8 13,30'; & $poly '#22C55E' '31,30 31,17 19,8 19,30'
      & $poly '#4B5F74' '5,30 14,6 18,6 27,30'
      & $line '#FFFFFF' 2.2 '16,27 16,22'; & $line '#FFFFFF' 1.7 '16,18.5 16,15'; & $line '#FFFFFF' 1.2 '16,12.5 16,10'
    }
    'font' {   # letter A with a Vietnamese mark, check badge
      & $poly '#F4F7FA' '2,2 28,2 28,28 2,28'; & $edge '#4C6075' 1.2 '2,2 28,2 28,28 2,28'
      & $line '#1D4ED8' 3 '7,24 14.5,10 22,24'; & $line '#1D4ED8' 2.6 '10,19.5 19,19.5'
      & $line '#DC3B3B' 2 '11.5,8 14.5,5 17.5,8'
      & $kcsOk
    }
    'help' {
      $g.FillEllipse((& $br '#5F748A'), 2, 2, 28, 28)
      $f = New-Object Drawing.Font 'Segoe UI', ([float]20), ([Drawing.FontStyle]::Bold), ([Drawing.GraphicsUnit]::Pixel)
      $sf = New-Object Drawing.StringFormat; $sf.Alignment = 'Center'; $sf.LineAlignment = 'Center'
      $g.DrawString('?', $f, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF 0, 0, 32, 33), $sf)
    }
  }
  $g.Dispose()
  return $bmp
}
$script:DrawnSkills = 'cong-3d', 'boc-khoi-luong', 'kiem-tra-ban-ve', 'viet-lisp', 'tao-skill', 'chuan-layer', 'pdf-sang-cad', 'khung-ten', 'xuat-ifc', 'tdtn2ntd',
  'kcs-tuyen', 'kcs-sieu-cao', 'kcs-trac-ngang', 'kcs-vach-son', 'kcs-bien-bao'
function New-SkillIcon([string]$skill, [int]$size) { return (New-DrawnIcon $(if ($skill -in $script:DrawnSkills) { $skill } else { 'skill' }) $size) }
