# Steve AI Connect - the one call to Steve's server (register\Code.gs). Dot-source after core.ps1.
# There is no registration: the tool is free and works right after install. This is used only for what the person sends
# (a feature idea, a shared skill) and for the error reports they opted in to. The address typed there is for a reply.
# An 'Account' setting from an older version is kept and only fills in that address.
function Test-EmailText([string]$s) { return $s.Trim() -match '^[A-Za-z0-9][A-Za-z0-9._%+\-]*@[A-Za-z0-9\-]+(\.[A-Za-z0-9\-]+)*\.[A-Za-z]{2,}$' }

$script:RegErrors = @{
  email = 'Email chưa đúng.'; wait = 'Vừa gửi mã rồi. Đợi 1 phút rồi bấm gửi lại.'
  limit = 'Email này đã nhận quá nhiều mã. Thử lại sau 1 giờ.'; quota = 'Hôm nay hệ thống đã gửi hết số email cho phép. Thử lại ngày mai.'
  busy = 'Máy chủ đang bận. Thử lại sau ít giây.'; server = 'Máy chủ gặp lỗi. Thử lại sau.'
  many = 'Bạn đã gửi nhiều đề xuất rồi. Thử lại sau vài giờ.'; empty = 'Thông tin chưa đủ hoặc chưa hợp lệ.'
  sha = 'Gói tới máy chủ không nguyên vẹn. Bấm gửi lại.'; file = 'Máy chủ không nhận gói này (quá lớn hoặc có file không cho phép).'
  full = 'Hộp nhận skill đang đầy.'
  network = 'Không kết nối được máy chủ. Kiểm tra mạng Internet.'
}

function Invoke-Register([hashtable]$body, [int]$seconds = 40) {
  $fail = { param($e) [pscustomobject]@{ ok = $false; error = $e; name = '' } }
  $wc = $null
  try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $wc = New-Object Net.WebClient
    $wc.Headers.Add('Content-Type', 'application/json; charset=utf-8')
    if ($wc.Proxy) { $wc.Proxy.Credentials = [Net.CredentialCache]::DefaultCredentials }
    $bytes = [Text.Encoding]::UTF8.GetBytes(($body | ConvertTo-Json -Compress))
    $task = $wc.UploadDataTaskAsync([Uri]$script:RegisterUrl, 'POST', $bytes)
    $end = [DateTime]::Now.AddSeconds($seconds)
    while (-not $task.IsCompleted) {
      if ([DateTime]::Now -gt $end) { $wc.CancelAsync(); return (& $fail 'network') }
      Invoke-UiPump; Start-Sleep -Milliseconds 40
    }
    if ($task.IsFaulted -or $task.IsCanceled) { return (& $fail 'network') }
    $o = [Text.Encoding]::UTF8.GetString($task.Result) | ConvertFrom-Json
  } catch { return (& $fail 'server') } finally { if ($wc) { $wc.Dispose() } }
  if ($o.ok -eq $true) { return $o }
  if ($o.error -and $script:RegErrors.ContainsKey([string]$o.error)) { return $o }
  return (& $fail 'server')
}
