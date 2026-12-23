# Stands in for the search / connect engine, speaking the window's file protocol.
param([string]$Mode = '', [string]$ResultFile = '', [string]$CacheFile = '', [string]$Target = '', [string]$Browser = '',
    [string]$WorkDir = '', [string]$CurlPath = '', [string]$WantCountry = '', [string]$Proxy = '', [string]$ProfileDir = '',
    [string]$Scope = '', [string]$SaveFile = '', [string]$TestSite = '', [string]$Exclude = '', [string]$Source = '',
    [int]$XrayPid = 0, [switch]$Browsing, [switch]$ForGui, [string]$GuiLog = '')
$enc = New-Object Text.UTF8Encoding($false)
$dir = $env:PREVIEW_DIR
function Out-Line([string]$s) { [IO.File]::AppendAllText($GuiLog, $s + "`n", $enc) }
function Ev { Out-Line ('@@' + ($args -join "`t")) }
if (@('quick', 'fast', 'full', 'top100', 'deep', 'saved') -contains $Mode) {
    $rows = @(Get-Content (Join-Path $dir 'servers.tsv'))
    Out-Line 'Cyan|[*] Target: https://www.youtube.com/   (V2Ray first, tested on YouTube)'
    Ev 'v2lists'
    Out-Line 'Gray|    downloading 9 V2Ray lists...'
    Start-Sleep -Milliseconds 400
    Ev 'v2ping' 1480
    Out-Line 'Gray|    reachable: 640 servers (fastest first)'
    Start-Sleep -Milliseconds 400
    Ev 'v2test' 0 120 0
    Out-Line 'White|[*] Testing 640 reachable V2Ray servers on youtube.com, 60 at a time...'
    foreach ($r in @($rows | Select-Object -First 6)) {
        $f = $r.Split("`t")
        Ev 'ok' $f[0] $f[2] $f[3] $f[4] $f[5] $f[7]
        Start-Sleep -Milliseconds 120
    }
    Ev 'v2test' 60 120 6
    Out-Line 'Green|    [PASS] V2Ray vless-ws+tls de1.fastnet.example.com:443'
    Out-Line 'Gray|    batch 61-120 of 640...'
    for ($i = 0; $i -lt 300 -and -not (Test-Path (Join-Path $dir 'go')) -and -not (Test-Path ($GuiLog + '.stop')); $i++) { Start-Sleep -Milliseconds 200 }
    if (Test-Path ($GuiLog + '.stop')) { $rows = @($rows | Select-Object -First 6) }
    [IO.File]::WriteAllText($GuiLog + '.list', ($rows -join "`n"), $enc)
    Set-Content -Path $ResultFile -Value $rows[0].Split("`t")[0] -Encoding ASCII
    Out-Line 'Green|[*] Selected: V2Ray vless-ws+tls de1.fastnet.example.com:443'
    Out-Line 'Green|[*] Working servers are saved in: Arena-Saved-Proxies.txt'
    exit 0
}
if ($Mode -eq 'connect') {
    Set-Content (Join-Path $WorkDir 'xray_session.pid') (Get-Content (Join-Path $dir 'stats.pid'))
    Set-Content (Join-Path $WorkDir 'xray_session.stats') (Get-Content (Join-Path $dir 'stats.port'))
    Set-Content (Join-Path $WorkDir 'connect_test.txt') 'socks5://127.0.0.1:10912'
    Set-Content $ResultFile 'socks5://127.0.0.1:10911'
    Out-Line 'Green|[*] V2Ray started (local proxy 127.0.0.1:10911)'
    exit 0
}
if ($Mode -eq 'info') {
    Out-Line 'White|==================== CONNECTION ===================='
    Out-Line 'Cyan|Location   : Frankfurt, Germany  [DE]'
    Out-Line 'Green|Download   : 6.4 Mbit/s  (800 KB/s)'
    Set-Content (Join-Path $WorkDir 'proxy_info.txt') 'Frankfurt, Germany  ping 84 ms  speed 6.4 Mbit/s'
    exit 0
}
exit 0
