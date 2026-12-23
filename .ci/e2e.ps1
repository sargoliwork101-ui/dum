# Temporary: the search-settings ticks, with the real engine, a real Xray-core and
# real Chrome. Five local Xray instances play the servers; their access logs show
# which of them a search really used.
$ErrorActionPreference = 'Continue'
$ProgressPreference = 'SilentlyContinue'
$ws = $env:GITHUB_WORKSPACE
$out = Join-Path $env:RUNNER_TEMP 'e2e'
New-Item -ItemType Directory -Force -Path $out | Out-Null
$log = Join-Path $out 'log.txt'
$script:Fails = 0
function Note($s) { Add-Content -Path $log -Value ([string]$s) -Encoding UTF8; Write-Host $s }
function Ck([string]$name, [bool]$ok, [string]$extra) {
    if ($ok) { Note ('PASS ' + $name + '  ' + $extra) } else { Note ('FAIL ' + $name + '  ' + $extra); $script:Fails++ }
}
function Send-Blob([string]$path) {
    $body = @{ content = [Convert]::ToBase64String([IO.File]::ReadAllBytes($path)); encoding = 'base64' } | ConvertTo-Json -Compress
    $r = Invoke-RestMethod -Method Post -Uri "https://api.github.com/repos/$env:GITHUB_REPOSITORY/git/blobs" -Headers @{ Authorization = "token $env:GH_TOKEN"; 'User-Agent' = 'e2e' } -Body $body -ContentType 'application/json'
    return $r.sha
}

try {
    Note ('PowerShell ' + $PSVersionTable.PSVersion + ' / ' + (Get-Date).ToUniversalTime().ToString('u'))
    $curl = "$env:SystemRoot\System32\curl.exe"
    $ps = "$PSHOME\powershell.exe"
    $chrome = [string](Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\chrome.exe').'(default)'
    $app = Join-Path $out 'app'
    New-Item -ItemType Directory -Force -Path $app | Out-Null
    Copy-Item "$ws\Arena-Chrome-Proxy.bat" $app
    $env:ARENA_SELF = "$app\Arena-Chrome-Proxy.bat"
    $work = Join-Path $env:LOCALAPPDATA 'ArenaProxyChrome'
    New-Item -ItemType Directory -Force -Path "$work\gui" | Out-Null
    $t = [IO.File]::ReadAllText($env:ARENA_SELF)
    $m = '#' * 3 + 'PSCODE' + '#' * 3
    $engine = $t.Substring($t.IndexOf($m) + $m.Length)
    $lib = "$work\finder_lib.ps1"
    [IO.File]::WriteAllText($lib, $engine.Substring(0, $engine.IndexOf('# ---------------- Main ----------------')))

    Set-Content "$out\install.ps1" ('. "' + $lib + '" -WorkDir "' + $work + '" -CurlPath "' + $curl + '"' + "`r`nif (Install-Xray) { 'installed' } else { 'FAILED' }")
    Note ('xray install: ' + ((& $ps -NoProfile -ExecutionPolicy Bypass -File "$out\install.ps1" 2>&1) -join ' '))

    # ---------------- the servers ----------------
    $up = "$out\up"; New-Item -ItemType Directory -Force -Path $up | Out-Null
    Copy-Item "$work\xray\xray.exe" "$up\xray.exe"
    $lan = [string]@(Get-WmiObject Win32_NetworkAdapterConfiguration -Filter 'IPEnabled=true' | ForEach-Object { $_.IPAddress } | Where-Object { $_ -match '^\d+\.\d+\.\d+\.\d+$' -and $_ -notlike '127.*' })[0]
    Note ('runner address: ' + $lan)
    $id1 = '11111111-2222-3333-4444-555555555555'
    $inbounds = @{
        http  = '{"listen":"0.0.0.0","port":18081,"protocol":"http","settings":{}}'
        socks = '{"listen":"0.0.0.0","port":18082,"protocol":"socks","settings":{"auth":"noauth","udp":false}}'
        ss    = '{"listen":"127.0.0.1","port":18083,"protocol":"shadowsocks","settings":{"method":"aes-128-gcm","password":"ci-secret-pw","network":"tcp"}}'
        vmess = '{"listen":"127.0.0.1","port":18084,"protocol":"vmess","settings":{"clients":[{"id":"' + $id1 + '"}]}}'
        own   = '{"listen":"127.0.0.1","port":18085,"protocol":"vmess","settings":{"clients":[{"id":"' + $id1 + '"}]}}'
    }
    $servers = @('http', 'socks', 'ss', 'vmess', 'own')
    foreach ($k in $servers) {
        $acc = ($up + "\up-$k.access.log").Replace('\', '\\')
        [IO.File]::WriteAllText("$up\up-$k.json", ('{"log":{"access":"' + $acc + '","loglevel":"warning"},"inbounds":[' + $inbounds[$k] + '],"outbounds":[{"protocol":"freedom"}]}'))
        $null = Start-Process -FilePath "$up\xray.exe" -ArgumentList "run -c `"$up\up-$k.json`"" -PassThru -WindowStyle Hidden -RedirectStandardOutput "$up\$k.out.txt" -RedirectStandardError "$up\$k.err.txt"
    }
    Start-Sleep -Seconds 3
    Note ('servers running: ' + @(Get-Process xray -ErrorAction SilentlyContinue).Count)
    foreach ($k in $servers) { $e = (Get-Content "$up\$k.out.txt" -ErrorAction SilentlyContinue | Where-Object { $_ -match 'fail|error' }) -join ' / '; if ($e) { Note ($k + ': ' + $e) } }
    Add-Content -Path "$env:SystemRoot\System32\drivers\etc\hosts" -Value "`r`n127.0.0.1 upstream.test" -Encoding ASCII

    function New-Vmess([int]$port, [string]$name) {
        $j = '{"v":"2","ps":"' + $name + '","add":"upstream.test","port":"' + $port + '","id":"' + $id1 + '","aid":"0","scy":"auto","net":"tcp","type":"none","host":"","path":"","tls":""}'
        return ('vmess://' + [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes($j)))
    }
    $ssLink = 'ss://' + [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes('aes-128-gcm:ci-secret-pw')) + '@upstream.test:18083#ci-ss'
    $lists = "$out\lists"; New-Item -ItemType Directory -Force -Path $lists | Out-Null
    Set-Content "$lists\v2-iran.txt" $ssLink -Encoding ASCII
    Set-Content "$lists\v2-big.txt" (New-Vmess 18084 'ci-vmess') -Encoding ASCII
    Set-Content "$lists\http.txt" ($lan + ':18081') -Encoding ASCII
    Set-Content "$lists\socks5.txt" ($lan + ':18082') -Encoding ASCII
    $mine = New-Vmess 18085 'ci-own'
    Set-Content "$app\Arena-My-Configs.txt" $mine -Encoding ASCII

    # ---------------- the engine with local lists ----------------
    function Url($f) { return ('file:///' + ($lists + '\' + $f).Replace('\', '/')) }
    $v2 = "`$V2Sources = @(`r`n    @{ Tier = 1; Url = '" + (Url 'v2-iran.txt') + "' },`r`n    @{ Tier = 2; Url = '" + (Url 'v2-big.txt') + "' }`r`n)"
    $cl = "`$sources = @(`r`n    @{ Proto = 'http'; Url = '" + (Url 'http.txt') + "' },`r`n    @{ Proto = 'socks5'; Url = '" + (Url 'socks5.txt') + "' }`r`n)`r`n"
    $mv = [regex]::Match($engine, '(?s)\$V2Sources = @\(\r?\n.*?\r?\n\)')
    $mc = [regex]::Match($engine, '(?s)\$sources = @\(\r?\n.*?\r?\n\)\r?\n')
    Ck 'lists can be replaced' ($mv.Success -and $mc.Success -and $mv.Value.Contains('mahsanet') -and $mc.Value.Contains('proxyscrape')) ''
    $testEngine = "$work\finder_test.ps1"
    [IO.File]::WriteAllText($testEngine, $engine.Replace($mv.Value, $v2).Replace($mc.Value, $cl))

    $saved = "$app\Arena-Saved-Proxies.txt"; $cache = "$work\last_good.txt"
    function Count-Hits {
        $h = @{}
        foreach ($k in $servers) { $h[$k] = @(Get-Content "$up\up-$k.access.log" -ErrorAction SilentlyContinue | Where-Object { $_ -like '*accepted*' }).Count }
        return $h
    }
    function Run([string]$name, [string]$mode, [string]$off, [string]$classic, [bool]$keep) {
        if (-not $keep) { Remove-Item $saved, $cache, "$work\xray_registry.txt" -Force -ErrorAction SilentlyContinue }
        $gl = "$out\run-$name.log"; $res = "$out\res-$name.txt"
        Remove-Item $gl, $res -Force -ErrorAction SilentlyContinue
        $a = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $testEngine, '-Mode', $mode, '-ResultFile', $res, '-CacheFile', $cache, '-SaveFile', $saved,
            '-WorkDir', $work, '-CurlPath', $curl, '-TestSite', 'YOUTUBE', '-ForGui', '-GuiLog', $gl)
        if ($off) { $a += @('-ScanOff', $off) }
        if ($classic) { $a += @('-ScanClassic', $classic) }
        $before = Count-Hits
        $sw = [Diagnostics.Stopwatch]::StartNew()
        $std = (& $ps $a 2>&1) -join ' / '
        $code = $LASTEXITCODE
        Start-Sleep -Seconds 2
        $after = Count-Hits
        $used = @($servers | Where-Object { $after[$_] -gt $before[$_] })
        $text = ''; if (Test-Path $gl) { $text = [IO.File]::ReadAllText($gl) }
        $pick = [string]@(Get-Content $res -ErrorAction SilentlyContinue)[0]
        Note ('--- ' + $name + ': mode=' + $mode + ' off=' + $off + ' classic=' + $classic + ' exit=' + $code + ' ' + [int]$sw.Elapsed.TotalSeconds + 's used=' + ($used -join ',') + ' pick=' + $pick)
        if ($std) { Note ('    stdout/err: ' + $std.Substring(0, [Math]::Min(600, $std.Length))) }
        return (New-Object PSObject -Property @{ Code = $code; Used = ($used -join ','); Text = $text; Pick = $pick })
    }
    function Want($r, [string]$name, [string]$used) { Ck $name ($r.Used -eq $used) ('used=' + $r.Used + ' wanted=' + $used) }
    function Dump($r) { foreach ($l in @($r.Text -split "`n" | Where-Object { $_ -notmatch '^@@' -and $_ -match '\S' })) { Note ('      ' + $l.TrimEnd()) } }

    Note '===== scan (top100), one tick after another'
    $r = Run 'all' 'top100' '' '' $false
    Want $r 'everything ticked: the V2Ray types, lists and own' 'ss,vmess,own'
    Ck 'everything ticked: HTTP/SOCKS skipped as before' ($r.Text -match 'HTTP/SOCKS proxy lists skipped' -and $r.Text -notmatch 'Search settings:' -and $r.Code -eq 0) ''
    Dump $r
    $r = Run 'classic-always' 'top100' '' 'ALWAYS' $false
    Want $r 'HTTP/SOCKS also when V2Ray works' 'http,socks,ss,vmess,own'
    Copy-Item $saved "$out\saved-all.txt" -Force
    Note ('saved list now: ' + ((Get-Content $saved -ErrorAction SilentlyContinue) -join ' ; '))
    $r = Run 'no-v2ray' 'top100' 'v2ray' '' $false
    Want $r 'V2Ray off' 'http,socks'
    Ck 'V2Ray off: said so, no V2Ray list downloaded' ($r.Text -match 'V2Ray is switched off' -and $r.Text -notmatch 'Downloading the V2Ray lists' -and $r.Text -match 'Search settings: only HTTP \+ SOCKS5') ''
    Dump $r
    $r = Run 'no-proxies' 'top100' 'http,socks5' 'ALWAYS' $false
    Want $r 'HTTP and SOCKS5 off' 'ss,vmess,own'
    Ck 'HTTP/SOCKS off: no classic list downloaded' ($r.Text -notmatch 'Downloading all proxy lists' -and $r.Text -match 'HTTP/SOCKS proxies are switched off') ''
    $r = Run 'only-socks' 'top100' 'v2ray,http' '' $false
    Want $r 'only SOCKS5' 'socks'
    $r = Run 'only-http' 'top100' 'v2ray,socks5' '' $false
    Want $r 'only HTTP' 'http'
    $r = Run 'no-ss' 'top100' 'ss' '' $false
    Want $r 'Shadowsocks off' 'vmess,own'
    $r = Run 'no-vmess' 'top100' 'vmess' '' $false
    Want $r 'VMess off (own config is VMess too)' 'ss'
    Ck 'VMess off: summary' ($r.Text -match 'Search settings: only V2Ray \(vless, trojan, ss, hy2; Iran lists, big lists, your own configs\) \+ HTTP \+ SOCKS5') ''
    $r = Run 'no-iran' 'top100' 'iran' '' $false
    Want $r 'Iran lists off' 'vmess,own'
    $r = Run 'no-big' 'top100' 'big' '' $false
    Want $r 'big lists off' 'ss,own'
    $r = Run 'no-own' 'top100' 'own' '' $false
    Want $r 'own configs off' 'ss,vmess'
    $r = Run 'only-own' 'top100' 'iran,big' '' $false
    Want $r 'only own configs' 'own'
    Ck 'only own: no list download' ($r.Text -notmatch 'Downloading the V2Ray lists') ''

    Note '===== auto pick (fast)'
    $r = Run 'fast-noV2' 'fast' 'v2ray' '' $false
    Ck 'auto pick, V2Ray off: connects HTTP/SOCKS only' ($r.Code -eq 0 -and $r.Pick -match '^(http|socks5)://' -and $r.Used -notmatch 'ss|vmess|own') ('used=' + $r.Used + ' pick=' + $r.Pick)
    Dump $r
    $r = Run 'fast-all' 'fast' '' '' $false
    Ck 'auto pick, everything: a V2Ray server' ($r.Code -eq 0 -and $r.Pick -match '^xray://') $r.Pick
    Note ('cache: ' + ((Get-Content $cache -ErrorAction SilentlyContinue) -join ' ; '))
    $r = Run 'fast-cached-no-ss' 'fast' 'ss' '' $true
    Ck 'auto pick with the cache, Shadowsocks off' ($r.Code -eq 0 -and $r.Used -notmatch '(^|,)ss(,|$)' -and $r.Pick -match '^xray://') ('used=' + $r.Used + ' pick=' + $r.Pick)
    $r = Run 'fast-no-proxies' 'fast' 'http,socks5,vmess' '' $false
    Ck 'auto pick, only Shadowsocks' ($r.Code -eq 0 -and $r.Used -eq 'ss') ('used=' + $r.Used + ' pick=' + $r.Pick)

    Note '===== test saved and quick connect, on a list with every kind'
    Remove-Item $cache -Force -ErrorAction SilentlyContinue
    Copy-Item "$out\saved-all.txt" $saved -Force; $n = @(Get-Content $saved).Count
    $r = Run 'saved-v2' 'saved' 'http,socks5' '' $true
    Ck 'test saved, HTTP/SOCKS off: only V2Ray' ($r.Used -notmatch 'http|socks' -and $r.Used -match '(^|,)(ss|vmess|own)(,|$)') $r.Used
    Ck 'test saved keeps the untested entries' (@(Get-Content $saved).Count -eq $n) ([string]@(Get-Content $saved).Count + ' of ' + $n)
    Copy-Item "$out\saved-all.txt" $saved -Force
    $r = Run 'saved-proxies' 'saved' 'v2ray' '' $true
    Want $r 'test saved, V2Ray off: only HTTP/SOCKS' 'http,socks'
    Copy-Item "$out\saved-all.txt" $saved -Force
    $r = Run 'saved-none' 'saved' 'v2ray,http' '' $true
    Ck 'test saved, only SOCKS5' ($r.Code -eq 0 -and $r.Used -eq 'socks') ('exit=' + $r.Code + ' used=' + $r.Used)
    Copy-Item "$out\saved-all.txt" $saved -Force
    $r = Run 'quick-noV2' 'quick' 'v2ray' '' $true
    Ck 'quick connect, V2Ray off: nothing tested, exit 3' ($r.Code -eq 3 -and -not $r.Used) ('exit=' + $r.Code + ' used=' + $r.Used)
    $r = Run 'quick-no-ss' 'quick' 'ss' '' $true
    Ck 'quick connect, Shadowsocks off' ($r.Code -eq 0 -and $r.Used -notmatch '(^|,)(ss|http|socks)(,|$)' -and $r.Used) ('exit=' + $r.Code + ' used=' + $r.Used)

    # ---------------- the real V2Ray lists through the filters ----------------
    Note '===== the real V2Ray lists'
    $probe = @'
param($lib, $work, $curl, $off)
. $lib -WorkDir $work -CurlPath $curl -ScanOff $off
$c = @(Get-V2Candidates 600)
$k = @{}; foreach ($x in $c) { $s = ([string]$x.Link).Split(':')[0].ToLower(); $k[$s] = 1 + [int]$k[$s] }
'RESULT ' + $c.Count + ' : ' + (@($k.Keys | Sort-Object | ForEach-Object { $_ + '=' + $k[$_] }) -join ' ')
'@
    Set-Content "$out\probe.ps1" $probe
    $env:ARENA_SELF = ''
    foreach ($off in @('', 'vmess,trojan,ss,hy2', 'vless,vmess,trojan,ss', 'vless', 'iran', 'big')) {
        $res = @(& $ps -NoProfile -ExecutionPolicy Bypass -File "$out\probe.ps1" $lib $work $curl "x,$off" 2>&1)
        $line = [string]@($res | Where-Object { [string]$_ -like 'RESULT*' })[0]
        Note ('  off=' + $off + ' -> ' + $line)
        if ($off -eq 'vmess,trojan,ss,hy2') { Ck 'real lists: only VLESS' ($line -match 'RESULT [1-9]\d+ : vless=\d+$') $line }
        if ($off -eq 'vless,vmess,trojan,ss') { Ck 'real lists: only Hysteria2' ($line -match 'RESULT \d+ : (hy2=\d+ ?|hysteria2=\d+ ?)*$') $line }
        if ($off -eq 'vless') { Ck 'real lists: no VLESS' ($line -match 'RESULT [1-9]\d+ ' -and $line -notmatch 'vless=') $line }
    }
    $env:ARENA_SELF = "$app\Arena-Chrome-Proxy.bat"

    # ---------------- the text menu uses and keeps the ticks ----------------
    Note '===== the text menu'
    function Menu([string]$keys, [string]$stopAt, [int]$sec) {
        $mo = "$out\menu.txt"; $kf = "$out\keys.txt"
        Remove-Item $mo -Force -ErrorAction SilentlyContinue
        [IO.File]::WriteAllText($kf, $keys)
        $p = Start-Process -FilePath cmd.exe -ArgumentList "/c `"`"$app\Arena-Chrome-Proxy.bat`" menu < `"$kf`" > `"$mo`" 2>&1`"" -PassThru -WindowStyle Hidden
        $sw = [Diagnostics.Stopwatch]::StartNew()
        while (-not $p.HasExited -and $sw.Elapsed.TotalSeconds -lt $sec) {
            Start-Sleep -Seconds 1
            if ($stopAt -and (Select-String -Path $mo -Pattern $stopAt -Quiet -ErrorAction SilentlyContinue)) { break }
        }
        if (-not $p.HasExited) { & taskkill /PID $p.Id /T /F | Out-Null }
        return [string](Get-Content $mo -Raw -ErrorAction SilentlyContinue)
    }
    Set-Content "$work\settings.txt" @('LOCSPOOF=0', 'LOCSCOPE=BROWSER', 'TESTSITE=YOUTUBE', 'EXCL=OFF', 'WANTCC=ANY', 'SCANOFF=vmess,http', 'SCANCLASSIC=ALWAYS') -Encoding ASCII
    $null = Menu 'TQ' '' 60
    $now = @(Get-Content "$work\settings.txt")
    Ck 'text menu keeps the ticks when it saves settings' (($now -contains 'SCANOFF=vmess,http') -and ($now -contains 'SCANCLASSIC=ALWAYS') -and ($now -contains 'TESTSITE=ARENA')) ($now -join ' ')
    Set-Content "$work\settings.txt" @('LOCSPOOF=0', 'LOCSCOPE=BROWSER', 'TESTSITE=YOUTUBE', 'EXCL=OFF', 'WANTCC=ANY', 'SCANOFF=http,socks5', 'SCANCLASSIC=') -Encoding ASCII
    Copy-Item "$out\saved-all.txt" $saved -Force
    $allSaved = @(Get-Content "$out\saved-all.txt" | Where-Object { $_ -match '^(http|socks5|xray)://' }).Count
    $v2Saved = @(Get-Content "$out\saved-all.txt" | Where-Object { $_ -match '^xray://' }).Count
    Note ('saved entries: ' + $allSaved + ', of them V2Ray: ' + $v2Saved)
    $mt = Menu '6' 'Testing \d+ saved' 120
    Ck 'text menu passes the ticks to the search' ($mt -match 'Search settings: only V2Ray' -and $mt -match ('Testing ' + $v2Saved + ' saved')) (@($mt -split "`r?`n" | Where-Object { $_ -match 'Search settings|Testing|switched' }) -join ' / ')
    Set-Content "$work\settings.txt" @('LOCSPOOF=0', 'LOCSCOPE=BROWSER', 'TESTSITE=YOUTUBE', 'EXCL=OFF', 'WANTCC=ANY', 'SCANOFF=', 'SCANCLASSIC=') -Encoding ASCII
    $mt = Menu '6' 'Testing \d+ saved' 120
    Ck 'text menu, nothing unticked: empty values are fine' ($mt -match ('Testing ' + $allSaved + ' saved') -and $mt -notmatch 'Search settings:') (@($mt -split "`r?`n" | Where-Object { $_ -match 'Search settings|Testing|switched|error|Exception' }) -join ' / ')
    Get-CimInstance Win32_Process | Where-Object { @('chrome.exe') -contains $_.Name -and $_.CommandLine -like '*ArenaProxyChrome*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }

    # ---------------- the window ----------------
    Note '===== the window'
    Remove-Item $saved, $cache, "$work\xray_registry.txt" -Force -ErrorAction SilentlyContinue
    Set-Content "$work\settings.txt" @('LOCSPOOF=0', 'LOCSCOPE=BROWSER', 'TESTSITE=YOUTUBE', 'EXCL=OFF', 'WANTCC=ANY', 'SCANOFF=trojan,big', 'SCANCLASSIC=ALWAYS') -Encoding ASCII
    $guiFile = "$work\finder_gui.ps1"
    $runLine = '    [System.Windows.Forms.Application]::Run($script:Frm)'
    $guiEngine = [IO.File]::ReadAllText($testEngine)
    Ck 'GUI hook point' $guiEngine.Contains($runLine) ''
    [IO.File]::WriteAllText($guiFile, $guiEngine.Replace($runLine, "    . `$env:GUI_DRIVER`r`n$runLine"))
    $env:GUI_DRIVER = "$ws\.ci\gui.ps1"; $env:GUI_REPORT = "$out\gui.txt"; $env:GUI_SHOTS = "$out"; $env:UP_DIR = $up; $env:CI_LAN = $lan
    $env:ARENA_P_CHROME = $chrome
    $p = Start-Process -FilePath $ps -ArgumentList "-NoProfile -ExecutionPolicy Bypass -STA -File `"$guiFile`" -Mode gui -WorkDir `"$work`" -CurlPath `"$curl`" -SaveFile `"$saved`" -GuiLog `"$work\gui\window.log`"" -PassThru -NoNewWindow -RedirectStandardOutput "$out\gui.out.txt" -RedirectStandardError "$out\gui.err.txt"
    $null = $p.Handle
    if (-not $p.WaitForExit(900000)) { Note 'TIMEOUT gui'; try { $p.Kill() } catch {} }
    foreach ($l in @(Get-Content "$out\gui.txt" -Encoding UTF8 -ErrorAction SilentlyContinue)) { Note $l; if ($l -like 'FAIL*') { $script:Fails++ } }
    Note ('--- gui stderr: ' + ((Get-Content "$out\gui.err.txt" -ErrorAction SilentlyContinue | Select-Object -First 20) -join ' / '))
    if (Test-Path "$work\gui_error.txt") { Note (Get-Content "$work\gui_error.txt" -Raw) }
} catch { Note ('DRIVER ERROR: ' + $_ + ' ' + $_.ScriptStackTrace); $script:Fails++ }
finally {
    Note ('===== total failures: ' + $script:Fails)
    Get-Process xray -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    Get-CimInstance Win32_Process | Where-Object { @('chrome.exe', 'firefox.exe') -contains $_.Name -and $_.CommandLine -like '*ArenaProxyChrome*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
    $lines = @()
    foreach ($f in @(Get-ChildItem "$out\*.png" -ErrorAction SilentlyContinue)) { try { $lines += ($f.Name + '=' + (Send-Blob $f.FullName)) } catch {} }
    $lines += ('log.txt=' + (Send-Blob $log))
    Write-Host ('::notice title=e2e::' + ($lines -join ' '))
    if ($script:Fails) { exit 1 }
}
