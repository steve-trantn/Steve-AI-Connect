<#
.SYNOPSIS
  Cài / gỡ add-in Steve AI MCP Connect cho Revit.
    -List        liệt kê Revit đã cài và trạng thái add-in
    -Install     chép SteveRevit.dll và viết SteveRevit.addin cho từng bản Revit (hoặc -Year 2025)
    -Uninstall   gỡ add-in
    -Connect     đăng ký server MCP "revit" vào Claude Code / Codex / Gemini / Claude Desktop (dùng core.ps1)
    -Disconnect  gỡ đăng ký đó
  Không cần quyền admin: add-in nằm ở %APPDATA%\Autodesk\Revit\Addins\<năm> của người dùng.
#>
param([switch]$List, [switch]$Install, [switch]$Uninstall, [switch]$Connect, [switch]$Disconnect, [string]$Year = '')
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'revit-lib.ps1')

function Get-RevitTargets {
  $all = @(Get-RevitInstalls)
  if ($Year) { $all = @($all | Where-Object { $_.Year -eq [int]$Year }) }
  return $all
}

if ($List) {
  $r = @(Get-RevitInstalls)
  if (-not $r.Count) { Write-Host 'Chưa thấy Revit nào (C:\Program Files\Autodesk\Revit 20xx).' }
  foreach ($i in $r) {
    $st = if (Test-Path (Get-AddinFile $i.Year)) { 'đã cài add-in' } else { 'chưa cài add-in' }
    $built = if (Test-Path (Join-Path $script:RevitRoot "revit\bin\$($i.Tfm)\SteveRevit.dll")) { 'có DLL' } else { 'THIẾU DLL (build-revit.ps1)' }
    Write-Host ("Revit {0}  [{1}]  {2}  {3}{4}" -f $i.Year, $i.Tfm, $st, $built, $(if ($i.Running) { '  (đang mở)' } else { '' }))
  }
}
if ($Install) {
  $t = @(Get-RevitTargets)
  if (-not $t.Count) { throw 'Không có bản Revit phù hợp để cài.' }
  foreach ($i in $t) {
    $f = Install-RevitAddin $i.Year
    Write-Host "Revit $($i.Year): đã cài ($f)$(if ($i.Running) { '. Khởi động lại Revit để nạp add-in.' })"
  }
  Write-Host 'Lần đầu mở Revit sẽ hỏi tin cậy add-in: chọn "Always Load".'
}
if ($Uninstall) {
  $years = @(if ($Year) { [int]$Year } else { Get-ChildItem (Join-Path $env:APPDATA 'Autodesk\Revit\Addins') -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^\d{4}$' } | ForEach-Object { [int]$_.Name } })
  foreach ($y in $years) { if (Uninstall-RevitAddin $y) { Write-Host "Revit ${y}: đã gỡ add-in." } }
}
if ($Connect -or $Disconnect) {
  . (Join-Path $PSScriptRoot 'core.ps1')
  $ks = Get-ClientStatus
  $clis = @($script:ClientList | Where-Object { $ks[$_].ok -and $_ -ne 'gemini' })
  if ($Connect) { [void](Invoke-Connect @('revit') $clis) } else { Invoke-Disconnect @('revit') $script:ClientList }
}
