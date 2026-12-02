<#
.SYNOPSIS
  Biên dịch add-in Revit (revit\bin\<net48|net8|net10>\SteveRevit.dll). Không cần cài Revit:
  Revit API lấy từ NuGet (Nice3point.Revit.Api.*, chỉ là bản tham chiếu để biên dịch), trình biên dịch Roslyn từ NuGet.
    net48  -> Revit 2024 và cũ hơn (2022-2024)
    net8   -> Revit 2025, 2026
    net10  -> Revit 2027
  Mỗi gói NuGet được kiểm mã SHA-256 ghi dưới đây.
#>
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot; $src = Join-Path $root 'revit'
$num = (Get-Content (Join-Path $root 'VERSION') | Select-Object -First 1).Trim().TrimStart('v')
Add-Type -AssemblyName System.IO.Compression.FileSystem
function Get-NuGet([string]$id, [string]$ver, [string]$sha) {
  $dir = Join-Path $env:LOCALAPPDATA "SteveAIBuild\$id-$ver"; $z = "$dir.zip"
  if (-not (Test-Path $z)) { [Net.ServicePointManager]::SecurityProtocol = 'Tls12'; (New-Object Net.WebClient).DownloadFile("https://api.nuget.org/v3-flatcontainer/$id/$ver/$id.$ver.nupkg", $z) }
  if ((Get-FileHash $z -Algorithm SHA256).Hash.ToLower() -ne $sha) { Remove-Item $z; throw "$id $ver sai mã SHA-256." }
  if (-not (Test-Path "$dir\.ok")) { if (Test-Path $dir) { Remove-Item $dir -Recurse -Force }; [IO.Compression.ZipFile]::ExtractToDirectory($z, $dir); New-Item "$dir\.ok" -ItemType File | Out-Null }
  return $dir
}
$ros = Get-NuGet 'microsoft.net.compilers.toolset' '5.12.0' '1a498048ddc7bd5fdc2883e7c77f733a3727693e88518851cf8a8ef93cb5fa8d'
$csc = "$ros\tasks\net472\csc.exe"
$targets = @(
  @{ tfm = 'net48'; api = '2024.3.60'; apiSha = '21fecf95b240608a2acc1e90ebdbc1a869a1987035f2be26a62c828b5e11d09c'; uiSha = '6800523bfb2a4365933c1edba5aea6b72fe85df495270c4c377f2d5f64f2b63c'; refdir = 'ref/net48' },
  @{ tfm = 'net8'; api = '2025.4.0'; apiSha = 'f32bd61065e38a08368180572d854f2a4ee53e259f995863b347596790e7a017'; uiSha = 'b84650a5c7ce621c8f1c6c3360f8e3faf5734b63a1ce8572a8d4dcff102ed3c4'; refdir = 'ref/net8.0';
     core = @('microsoft.netcore.app.ref', '8.0.34', 'accb7df24a176a7f0489ecaaa000bd8c70d535401d6d1af226212792875ec74a'); desk = @('microsoft.windowsdesktop.app.ref', '8.0.34', '5989566e437b7f1b1d9bb3c3ff4118a6b7306de6e58edff6d342afa9bfe032c0'); rd = 'net8.0' },
  @{ tfm = 'net10'; api = '2027.4.0'; apiSha = 'dcb7815656dba80adf69c83d73119f9ba00a45bbe5b4bae2b2e260d99eed9255'; uiSha = 'c280ac2bf65addffc85503799bfaa7f5621611bcc93626bf08811d0b9f88119b'; refdir = 'ref/net10.0-windows7.0';
     core = @('microsoft.netcore.app.ref', '10.0.15', '71d5c46b014531d3226cb716e82b1a6e5434ac4a151a941d37ea34e1eb5e1c8e'); desk = @('microsoft.windowsdesktop.app.ref', '10.0.15', '648517d72a772bc461be25ef637bba3c689de426ef71f73cff4b4c1cd63a77a6'); rd = 'net10.0' }
)
$files = @('Json.cs', 'App.cs', 'Tools.cs', 'Tools.Write.cs') | ForEach-Object { Join-Path $src $_ }
$only = $env:STEVEREVIT_ONLY
foreach ($t in $targets) {
  if ($only -and $t.tfm -ne $only) { continue }
  $api = Get-NuGet 'nice3point.revit.api.revitapi' $t.api $t.apiSha
  $ui = Get-NuGet 'nice3point.revit.api.revitapiui' $t.api $t.uiSha
  $out = Join-Path $src "bin\$($t.tfm)"; New-Item -ItemType Directory -Force $out | Out-Null
  $args2 = @('/nologo', '/target:library', '/optimize+', '/platform:x64', '/langversion:latest', '/nowarn:CS1591,CA1416', "/define:REVIT_$($t.tfm.ToUpper())", "/out:`"$out\SteveRevit.dll`"",
    "/reference:`"$api\$($t.refdir)\RevitAPI.dll`"", "/reference:`"$ui\$($t.refdir)\RevitAPIUI.dll`"")
  if ($t.tfm -eq 'net48') {
    $fw = 'C:\Windows\Microsoft.NET\Framework64\v4.0.30319'
    foreach ($f in 'mscorlib', 'System', 'System.Core', 'System.Drawing', 'System.Xaml', 'WindowsBase', 'PresentationCore') {
      $p = if ($f -in 'WindowsBase', 'PresentationCore') { "$fw\WPF\$f.dll" } else { "$fw\$f.dll" }
      $args2 += "/reference:`"$p`""
    }
  } else {
    $sha1 = $t.core[2]; $sha2 = $t.desk[2]
    $core = Get-NuGet $t.core[0] $t.core[1] $sha1
    $desk = Get-NuGet $t.desk[0] $t.desk[1] $sha2
    $names = @{}
    $args2 += '/nostdlib+'
    foreach ($f in @(Get-ChildItem "$desk\ref\$($t.rd)\*.dll") + @(Get-ChildItem "$core\ref\$($t.rd)\*.dll")) {
      if (-not $names[$f.Name]) { $names[$f.Name] = 1; $args2 += "/reference:`"$($f.FullName)`"" }
    }
  }
  $rsp = Join-Path $env:TEMP "SteveRevit-$PID-$($t.tfm).rsp"
  [IO.File]::WriteAllLines($rsp, [string[]]($args2 + ($files | ForEach-Object { "`"$_`"" })))
  & $csc "@$rsp"; $rc = $LASTEXITCODE; Remove-Item $rsp -ErrorAction SilentlyContinue
  if ($rc) { throw "csc: SteveRevit $($t.tfm)" }
  "{0,-6} {1}" -f $t.tfm, (Get-Item "$out\SteveRevit.dll").FullName
}
