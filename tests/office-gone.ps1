# v1.15 dropped the Office server: only the 'office' entry we wrote goes, one the person added stays.  powershell -File tests\office-gone.ps1 <repo>
param([string]$Root = (Split-Path $PSScriptRoot))
try { [Console]::OutputEncoding = New-Object Text.UTF8Encoding $false } catch {}
$t = Join-Path ([IO.Path]::GetTempPath()) "steveai-off-$PID"; New-Item -ItemType Directory -Force "$t\.codex", "$t\.gemini\config", "$t\l", "$t\a" | Out-Null
$env:USERPROFILE = $t; $env:LOCALAPPDATA = "$t\l"; $env:APPDATA = "$t\a"; $env:STEVECAD_DRYRUN = '1'; $env:STEVECAD_TESTMOCK = 'x'; $fail = 0
. (Join-Path $Root 'app\core.ps1'); $script:logs = @(); $script:LogSink = { param($m) $script:logs += $m }
$script:gone = @(); $script:broken = $false
# the real ones call the assistants' own programs: here they edit the sandbox files
function Cut-Json($f) { if ($script:broken) { return }; $j = Read-Json $f; $j.mcpServers.PSObject.Properties.Remove('office'); Write-Json $f $j }
function Remove-FromCodex($n) { $script:gone += "codex/$n"; [IO.File]::WriteAllText("$t\.codex\config.toml", "[mcp_servers.zwcad]`n") }
function Remove-FromClaudeCode($n) { $script:gone += "claudecode/$n"; Cut-Json "$t\.claude.json" }
function Remove-FromAntigravity($n) { $script:gone += "antigravity/$n"; Cut-Json "$t\.gemini\config\mcp_config.json" }
$realDesk = ${function:Remove-FromClaudeDesktop}
function Remove-FromClaudeDesktop($n) { $script:gone += "claude/$n" }
function Check($n, $ok) { if ($ok) { "PASS  $n" } else { "FAIL  $n"; $script:fail++ } }
$run = "$t\l\SteveCADConnect\server\run.py"; $e = New-Object Text.UTF8Encoding $false
$ours = @{ command = "$t\l\SteveCADConnect\venv\Scripts\python.exe"; args = @($run, '--cad', 'office') }; $theirs = @{ command = 'npx'; args = @('my-office-mcp') }; $zw = @{ command = 'p'; args = @($run, '--cad', 'zwcad') }
function Put($codex, $agy, $cc) {
  [IO.File]::WriteAllText("$t\.codex\config.toml", "[mcp_servers.office]`n$codex`n`n[mcp_servers.zwcad]`ncommand = 'C:\SteveCADConnect\python.exe'`nargs = ['run.py']`n", $e)
  [IO.File]::WriteAllText("$t\.gemini\config\mcp_config.json", (ConvertTo-Json @{ mcpServers = @{ office = $agy; zwcad = $zw } } -Depth 6), $e)
  [IO.File]::WriteAllText("$t\.claude.json", (ConvertTo-Json @{ mcpServers = @{ office = $cc } } -Depth 6), $e); $script:gone = @()
}
Put "command = 'C:\x\SteveCADConnect\venv\python.exe'`nargs = ['C:\x\SteveCADConnect\server\run.py', '--cad', 'office']" $ours $ours; Remove-OfficeLink
$j = [IO.File]::ReadAllText("$t\.gemini\config\mcp_config.json") | ConvertFrom-Json
Check 'gỡ kết nối Office của mình ở cả ba trợ lý' (($script:gone -join ' ') -eq 'claudecode/office codex/office antigravity/office' -and -not $j.mcpServers.PSObject.Properties['office'])
Check 'giữ nguyên kết nối CAD' ([bool]$j.mcpServers.PSObject.Properties['zwcad'])
Put "command = 'npx'`nargs = ['x']" $ours $theirs; $script:broken = $true; $script:logs = @(); Remove-OfficeLink; $script:broken = $false
Check 'gỡ không được thì báo, không nói là đã gỡ' (($script:logs -join ' ') -match 'Chưa gỡ được' -and ($script:logs -join ' ') -notmatch 'Đã gỡ')
Put "command = 'npx'`nargs = ['my-office-mcp']" $theirs $theirs; $b = [IO.File]::ReadAllText("$t\.gemini\config\mcp_config.json"); Remove-OfficeLink
Check 'kết nối office do người dùng tự thêm: không đụng tới' (-not $script:gone -and [IO.File]::ReadAllText("$t\.gemini\config\mcp_config.json") -eq $b)
Remove-Item "$t\.codex\config.toml", "$t\.claude.json", "$t\.gemini\config\mcp_config.json"; Remove-OfficeLink; Check 'chưa có cấu hình nào: không lỗi' (-not $script:gone)
# Claude Desktop from the Store and from the web on one PC: two files, only the one with our server changes
Set-Item function:Remove-FromClaudeDesktop $realDesk; $d1 = "$t\1.json"; $d2 = "$t\2.json"; function Get-ClaudeDesktopConfigs { return @($d1, $d2) }
[IO.File]::WriteAllText($d1, (ConvertTo-Json @{ mcpServers = @{ office = $ours } } -Depth 6), $e); [IO.File]::WriteAllText($d2, (ConvertTo-Json @{ mcpServers = @{ office = $theirs } } -Depth 6), $e); $b = [IO.File]::ReadAllText($d2); Remove-OfficeLink
Check 'hai bản Claude Desktop: chỉ gỡ ở file có kết nối của mình' (-not (Read-Json $d1).mcpServers.PSObject.Properties['office'] -and [IO.File]::ReadAllText($d2) -eq $b)
# a Windows account with accents: the AutoLISP files name it by its short path
$vn = "$t\Nguyễn Văn An"; New-Item -ItemType Directory -Force "$vn\SteveCADConnect" | Out-Null; $script:AppHome = "$vn\SteveCADConnect"; $f = "$t\x.lsp"
Write-LispFile $f ('(findfile "' + ("$vn\SteveCADConnect\tool\a.ps1" -replace '\\', '/') + '") "' + "$vn\SteveCADConnect".Replace('\', '\\') + '"'); $x = [IO.File]::ReadAllText($f); $m = [regex]::Matches($x, '"([^"]+)"')
$short = $m[0].Groups[1].Value; Check 'tên Windows có dấu: đường dẫn trong LISP không dấu và mở được' ($x -notmatch '[^\x00-\x7F]|\?' -and (Test-Path -LiteralPath ($short -replace '/tool/a\.ps1$', '')) -and (Test-Path -LiteralPath $m[1].Groups[1].Value.Replace('\\', '\')))
Check 'đường dẫn không dấu: giữ nguyên' ((Get-LispPath 'C:\Users\an\x') -eq 'C:\Users\an\x')
Remove-Item $t -Recurse -Force -ErrorAction SilentlyContinue
if ($fail) { "FAILED: $fail"; exit 1 } else { '=== ALL PASSED ===' }
