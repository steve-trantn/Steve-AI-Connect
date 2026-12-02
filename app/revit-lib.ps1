# Steve AI MCP Connect - Revit add-in install helpers. Functions only (no parameters), dot-sourced by core.ps1 and by revit.ps1.
$script:RevitRoot = Split-Path $PSScriptRoot
$script:RevitHome = Join-Path $env:LOCALAPPDATA 'SteveCADConnect\revit'
$script:AddinId = '6f0b7a52-3c1d-4e85-9a0e-5d4b1c7e2f31'

function Get-RevitTfm([int]$year) { if ($year -le 2024) { 'net48' } elseif ($year -le 2026) { 'net8' } else { 'net10' } }

# @(@{ Year; Dir; Tfm; Running })
function Get-RevitInstalls {
  $found = @{}
  foreach ($base in @($env:ProgramFiles, ${env:ProgramFiles(x86)}) | Where-Object { $_ }) {
    $ad = Join-Path $base 'Autodesk'
    if (-not (Test-Path $ad)) { continue }
    foreach ($d in Get-ChildItem $ad -Directory -Filter 'Revit 20*' -ErrorAction SilentlyContinue) {
      if ($d.Name -match '^Revit (20\d\d)$' -and (Test-Path (Join-Path $d.FullName 'Revit.exe'))) { $found[[int]$Matches[1]] = $d.FullName }
    }
  }
  if ($env:STEVECAD_REVITDIRS) { foreach ($kv in $env:STEVECAD_REVITDIRS -split ';') { $p = $kv -split '=', 2; if ($p.Count -eq 2) { $found[[int]$p[0]] = $p[1] } } }   # tests
  foreach ($y in ($found.Keys | Sort-Object)) {
    [pscustomobject]@{ Year = $y; Dir = $found[$y]; Tfm = (Get-RevitTfm $y); Running = [bool]@(Get-Process Revit -ErrorAction SilentlyContinue | Where-Object { try { $_.Path -like "$($found[$y])*" } catch { $false } }).Count }
  }
}

function Get-AddinFile([int]$year) { Join-Path $env:APPDATA "Autodesk\Revit\Addins\$year\SteveRevit.addin" }

function Install-RevitAddin([int]$year) {
  $tfm = Get-RevitTfm $year
  $src = Join-Path $script:RevitRoot "revit\bin\$tfm\SteveRevit.dll"
  if (-not (Test-Path $src)) { throw "Chưa có $src. Chạy build\build-revit.ps1 trước." }
  $dst = Join-Path $script:RevitHome $tfm
  New-Item -ItemType Directory -Force $dst | Out-Null
  try { Copy-Item $src (Join-Path $dst 'SteveRevit.dll') -Force }
  catch { throw "Không chép được DLL (Revit $year đang mở và giữ file). Đóng Revit rồi chạy lại. $($_.Exception.Message)" }
  $dll = Join-Path $dst 'SteveRevit.dll'
  $xml = @"
<?xml version="1.0" encoding="utf-8"?>
<RevitAddIns>
  <AddIn Type="Application">
    <Name>Steve AI MCP Connect</Name>
    <Assembly>$dll</Assembly>
    <AddInId>$script:AddinId</AddInId>
    <FullClassName>SteveRevit.App</FullClassName>
    <VendorId>STEV</VendorId>
    <VendorDescription>Steve Tran, 0987 779 228</VendorDescription>
  </AddIn>
</RevitAddIns>
"@
  $f = Get-AddinFile $year
  New-Item -ItemType Directory -Force (Split-Path $f) | Out-Null
  [IO.File]::WriteAllText($f, $xml, (New-Object Text.UTF8Encoding $false))
  return $f
}

function Uninstall-RevitAddin([int]$year) {
  $f = Get-AddinFile $year
  if (Test-Path $f) { Remove-Item $f -Force; return $true }
  return $false
}

# Install the add-in for every Revit found (or only $years). Returns @(@{ year; ok; text }) and never throws.
function Install-RevitAll([int[]]$Years = @()) {
  $out = @()
  foreach ($i in @(Get-RevitInstalls)) {
    if ($Years.Count -and $Years -notcontains $i.Year) { continue }
    try {
      [void](Install-RevitAddin $i.Year)
      $out += @{ year = $i.Year; ok = $true; text = "Revit $($i.Year): đã cài add-in$(if ($i.Running) { ' (khởi động lại Revit để nạp)' })" }
    } catch { $out += @{ year = $i.Year; ok = $false; text = "Revit $($i.Year): $($_.Exception.Message)" } }
  }
  return $out
}
function Remove-RevitAddinAll {
  foreach ($d in @(Get-ChildItem (Join-Path $env:APPDATA 'Autodesk\Revit\Addins') -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^\d{4}$' })) { [void](Uninstall-RevitAddin ([int]$d.Name)) }
}
