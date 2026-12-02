# Revit integration with a FAKE Revit folder and sandboxed APPDATA/LOCALAPPDATA/USERPROFILE (nothing of this PC changes).
# Run: powershell -ExecutionPolicy Bypass -File tests\revit-install.ps1   (needs revit\bin from build\build-revit.ps1)
$ErrorActionPreference = 'Stop'
$tmp = Join-Path $env:TEMP 'revit-integ'; Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force "$tmp\fake\Revit 2025", "$tmp\fake\Revit 2027", "$tmp\roaming", "$tmp\local", "$tmp\home" | Out-Null
'x' | Set-Content "$tmp\fake\Revit 2025\Revit.exe"; 'x' | Set-Content "$tmp\fake\Revit 2027\Revit.exe"
$env:APPDATA = "$tmp\roaming"; $env:LOCALAPPDATA = "$tmp\local"; $env:USERPROFILE = "$tmp\home"
$env:STEVECAD_REVITDIRS = "2025=$tmp\fake\Revit 2025;2027=$tmp\fake\Revit 2027"
$script:LogSink = { param($m, $l) Write-Output "  [$l] $m" }
. (Join-Path (Split-Path $PSScriptRoot) 'app\core.ps1')
$script:LogSink = { param($m, $l) Write-Output "  [$l] $m" }
"CadListAll: $($script:CadListAll -join ',')   CadList: $($script:CadList -join ',')"
$st = Get-CadStatus; "revit status: ok=$($st.revit.ok) info=$($st.revit.info)"
Get-CadLaunchers 'revit' | ForEach-Object { "launcher: $($_.label) -> $($_.file)" }
"spec: " + ((Get-ServerSpec 'revit').args -join ' ')
"--- step"
Install-RevitAddinStep
"--- files"
Get-ChildItem $tmp\roaming, $tmp\local -Recurse -File | ForEach-Object { $_.FullName.Substring($tmp.Length) }
"--- workspace (AGENTS with revit?)"
Update-Workspace
(Select-String -Path "$tmp\home\Steve-CAD-AI\AGENTS.md" -Pattern 'Revit' -SimpleMatch | Measure-Object).Count
"--- remove"
Remove-RevitAddinAll
(Get-ChildItem $tmp\roaming -Recurse -File | Measure-Object).Count
