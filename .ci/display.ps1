# Temporary focused check for the current-server label, without the long relay tests.
$ErrorActionPreference = 'Stop'
$ws = $env:GITHUB_WORKSPACE
$work = Join-Path $env:RUNNER_TEMP 'display-work'
New-Item -ItemType Directory -Path $work -Force | Out-Null
$saved = Join-Path $work 'saved.txt'
Set-Content -Path $saved -Value '' -Encoding ASCII
$bat = Join-Path $ws 'My-Proxy-v8.8.bat'
$t = [IO.File]::ReadAllText($bat)
$m = '###PSCODE###'
$engine = $t.Substring($t.IndexOf($m) + $m.Length)
$lib = Join-Path $work 'display-lib.ps1'
[IO.File]::WriteAllText($lib, $engine.Substring(0, $engine.IndexOf('# ---------------- Main ----------------')))
. $lib -WorkDir $work -SaveFile $saved -CurlPath "$env:SystemRoot\System32\curl.exe"
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Initialize-UiText
Initialize-UiLook
$script:Frm = New-Object System.Windows.Forms.Form
$script:Tips = New-Object System.Windows.Forms.ToolTip
$script:LblConn = New-Object System.Windows.Forms.Label
$script:Cur = @{ Url = 'http://example.com:8080'; Name = 'http://example.com:8080'; Proxy = ''; TProxy = '' }
Set-UiServerLabel $script:UiText.Connected
if ($script:LblConn.Text -notlike '*example.com:8080*') { throw 'HTTP server missing from label' }
if ($script:Tips.GetToolTip($script:LblConn) -notlike '*example.com:8080*') { throw 'HTTP address missing from tooltip' }
Write-Host 'PASS HTTP current-server label'
$j = '{"v":"2","ps":"display","add":"example.com","port":"443","id":"11111111-2222-3333-4444-555555555555","aid":"0","scy":"auto","net":"tcp","type":"none","host":"","path":"","tls":""}'
$link = 'vmess://' + [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes($j))
$x = ConvertFrom-ShareLink $link $false
if (-not $x) { throw 'could not make V2Ray test entry' }
$script:XrayMap['display'] = $x
$script:Cur = @{ Url = 'xray://display'; Name = 'V2Ray display'; Proxy = ''; TProxy = '' }
Set-UiServerLabel $script:UiText.Connected
if ($script:LblConn.Text -notlike '*example.com:443*') { throw 'V2Ray address missing from label: ' + $script:LblConn.Text }
if ($script:Tips.GetToolTip($script:LblConn) -notlike '*example.com:443*') { throw 'V2Ray address missing from tooltip' }
Write-Host 'PASS V2Ray current-server label and address'
