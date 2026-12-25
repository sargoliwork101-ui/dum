$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$ws = $env:GITHUB_WORKSPACE
Start-Transcript -Path (Join-Path $ws 'anti-result.txt') -Force | Out-Null
$bat = Join-Path $ws 'My-Proxy-v8.8.bat'
$text = [IO.File]::ReadAllText($bat)
$m = '###PSCODE###'
$i = $text.IndexOf($m)
if ($i -lt 0) { throw 'PSCODE marker not found' }
$engine = $text.Substring($i + $m.Length)
$tokens = $null; $errors = $null
[void][System.Management.Automation.Language.Parser]::ParseInput($engine, [ref]$tokens, [ref]$errors)
if ($errors.Count -gt 0) {
    foreach ($e in $errors) { Write-Host ('::error::bat:' + $e.Extent.StartLineNumber + ': ' + $e.Message) }
    exit 1
}
$main = $engine.IndexOf('# ---------------- Main ----------------')
if ($main -lt 0) { throw 'Main marker not found' }
$testWork = Join-Path $env:RUNNER_TEMP 'anti-work'
New-Item -ItemType Directory -Force -Path $testWork | Out-Null
$lib = Join-Path $testWork 'anti-lib.ps1'
[IO.File]::WriteAllText($lib, $engine.Substring(0, $main))
. $lib -WorkDir $testWork -CurlPath "$env:SystemRoot\System32\curl.exe"
$script:Fails = 0
function Check([string]$name, [bool]$ok, [string]$detail = '') {
    if ($ok) { Write-Host ('PASS ' + $name + ' ' + $detail) }
    else { Write-Host ('FAIL ' + $name + ' ' + $detail); $script:Fails++ }
}
try {
    $uuid = '11111111-2222-3333-4444-555555555555'
    $pbk = 'A' * 43
    $fm = '{"tcp":[{"type":"fragment","settings":{"packets":"tlshello","length":"100-200","delay":"10-20"}}]}'
    $realityBase = 'vless://' + $uuid + '@example.com:443?security=reality&type=raw&sni=www.microsoft.com&pbk=' + $pbk + '&sid=abcd&fp=HelloChrome_120&flow=xtls-rprx-vision'
    $realityLink = $realityBase + '&fm=' + [uri]::EscapeDataString($fm)
    $r = ConvertFrom-ShareLink $realityLink $false
    Check 'REALITY link parsed' ($null -ne $r) ''
    Check 'REALITY native fingerprint' ($null -ne $r -and $r.Outbound.streamSettings.realitySettings.fingerprint -eq 'hellochrome_120') ''
    Check 'REALITY link FinalMask' ($null -ne $r -and $r.Outbound.streamSettings.finalmask.tcp.Count -eq 1) ''
    $rf = ConvertFrom-ShareLink $realityBase $true
    Check 'REALITY fragmentation variant' ($null -ne $rf -and $rf.Outbound.streamSettings.finalmask.tcp[0].settings.length -eq '100-200') ''

    $ech = 'AF7+DQBaAAAgACA51i3Ssu4wUMV4FNCc8iRX5J+YC4Bhigz9sacl2lCfSQAkAAEAAQABAAIAAQADAAIAAQACAAIAAgADAAMAAQADAAIAAwADAAtleGFtcGxlLmNvbQAA'
    $tlsLink = 'vless://' + $uuid + '@example.com:443?security=tls&type=raw&sni=example.com&ech=' + [uri]::EscapeDataString($ech)
    $t = ConvertFrom-ShareLink $tlsLink $false
    Check 'TLS static ECH' ($null -ne $t -and $t.Outbound.streamSettings.tlsSettings.echConfigList -eq $ech) ''
    $dynamic = 'cloudflare-ech.com+https://1.1.1.1/dns-query'
    $dynamicLink = 'vless://' + $uuid + '@example.com:443?security=tls&type=raw&sni=example.com&ech=' + [uri]::EscapeDataString($dynamic)
    $d = ConvertFrom-ShareLink $dynamicLink $false
    Check 'TLS DNS ECH' ($null -ne $d -and $d.Outbound.streamSettings.tlsSettings.echConfigList -eq $dynamic) ''
    $badLink = 'vless://' + $uuid + '@example.com:443?security=tls&type=raw&sni=example.com&ech=' + [uri]::EscapeDataString('udp://127.0.0.1')
    $bad = ConvertFrom-ShareLink $badLink $false
    Check 'private ECH resolver rejected' ($null -eq $bad) ''

    $hyLink = 'hysteria2://password@example.com:443?obfs=gecko&obfs-password=secret&sni=example.com&ech=' + [uri]::EscapeDataString($ech)
    $hy = ConvertFrom-ShareLink $hyLink $false
    Check 'Hysteria2 Gecko parsed' ($null -ne $hy -and $hy.Outbound.streamSettings.finalmask.udp[0].settings.packetSize -eq '512-1200') ''
    Check 'Hysteria2 ECH parsed' ($null -ne $hy -and $hy.Outbound.streamSettings.tlsSettings.echConfigList -eq $ech) ''
    $hyCustom = ConvertFrom-ShareLink 'hysteria2://password@example.com:443?obfs=gecko&obfs-password=secret&minPacketSize=400&maxPacketSize=1200' $false
    Check 'Gecko custom range' ($null -ne $hyCustom -and $hyCustom.Outbound.streamSettings.finalmask.udp[0].settings.packetSize -eq '400-1200') ''
    $hyDefault = ConvertFrom-ShareLink 'hy2://password@example.com?obfs=salamander&obfs-password=secret' $false
    Check 'Hysteria2 default port' ($null -ne $hyDefault -and $hyDefault.Port -eq 443) ''
    Check 'TLS native fingerprint' ((Get-V2Fingerprint 'HelloChrome_106_Shuffle' $false) -eq 'hellochrome_106_shuffle') ''
    Check 'old REALITY fingerprint falls back safely' ((Get-V2Fingerprint 'HelloChrome_106_Shuffle' $true) -eq 'chrome') ''

    if (-not (Install-Xray)) { Check 'official Xray install' $false 'download failed' }
    else {
        Check 'official Xray install' $true $XrayVersion
        $configs = @{ reality = $r; reality-frag = $rf; tls-ech = $t; tls-dns-ech = $d; hy2-gecko = $hy; hy2-gecko-custom = $hyCustom; hy2-default = $hyDefault }
        $n = 31000
        foreach ($name in $configs.Keys) {
            $item = $configs[$name]
            if ($null -eq $item) { continue }
            $n++
            $cfg = Join-Path $testWork ($name + '.json')
            [IO.File]::WriteAllText($cfg, (New-XrayConfigText @($item) @($n)))
            $output = & $script:XrayExe run -test -c $cfg 2>&1
            $code = $LASTEXITCODE
            Check ('Xray config ' + $name) ($code -eq 0) (($output -join ' ') + ' exit=' + $code)
        }
    }
} catch {
    Write-Host ('DRIVER ERROR: ' + $_ + ' ' + $_.ScriptStackTrace)
    $script:Fails++
}
Write-Host ('TOTAL FAILURES: ' + $script:Fails)
if ($script:Fails -gt 0) { exit 1 }
exit 0
