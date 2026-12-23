# Temporary: dot-sourced inside Start-Gui just before Application.Run - switches
# servers under the open browser window and checks which server gets the traffic.
$script:Fails = 0
$script:Answers = New-Object System.Collections.Queue
$script:Asked = New-Object System.Collections.ArrayList
$script:RealAsk = ${function:Show-Ask}
$script:UseReal = $false
function script:Rep($s) { Add-Content $env:GUI_REPORT ([string]$s) -Encoding UTF8 }
function script:Ck([string]$name, [bool]$ok, [string]$extra) {
    if ($ok) { Rep ('PASS ' + $name + '  ' + $extra) } else { Rep ('FAIL ' + $name + '  ' + $extra); $script:Fails++ }
}
function script:Ask-Name([string]$text) {
    foreach ($k in @('KeepAsk', 'CloseOld', 'ReopenAsk', 'InfoFailAsk', 'InfoFailKeep', 'V2FailAsk', 'NoMoreAsk')) { if ($text -eq $script:UiText[$k]) { return $k } }
    return $text
}
function script:Show-Ask([string]$text, [string]$buttons) {
    [void]$script:Asked.Add((Ask-Name $text))
    if ($script:UseReal) { $script:UseReal = $false; $r = & $script:RealAsk $text $buttons; Rep ('  real box ' + (Ask-Name $text) + ' -> ' + $r); return $r }
    if ($script:Answers.Count -gt 0) { $a = $script:Answers.Dequeue(); Rep ('  ask ' + (Ask-Name $text) + ' -> ' + $a); return $a }
    Rep ('  UNEXPECTED ask ' + (Ask-Name $text)); $script:Fails++
    return 'Cancel'
}
function script:Show-Note([string]$text) { Rep ('  NOTE: ' + $text) }
function script:Pump([double]$sec, [scriptblock]$until) {
    $clock = [Diagnostics.Stopwatch]::StartNew()
    while ($clock.Elapsed.TotalSeconds -lt $sec) {
        [System.Windows.Forms.Application]::DoEvents()
        if ($until -and (& $until)) { return $true }
        Start-Sleep -Milliseconds 50
    }
    return $false
}
function script:Shot([string]$name) {
    $script:Frm.TopMost = $true; $script:Frm.Activate(); [void](Pump 2 $null)
    $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
    $bmp = New-Object System.Drawing.Bitmap($b.Width, $b.Height)
    $g = [System.Drawing.Graphics]::FromImage($bmp); $g.CopyFromScreen(0, 0, 0, 0, $b.Size); $g.Dispose()
    $bmp.Save((Join-Path $env:GUI_SHOTS ($name + '.png')), [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
    $script:Frm.TopMost = $false
}
function script:Mains {
    return @(Get-ArenaWindows | Where-Object { $_.CommandLine -notlike '*--type=*' -and $_.CommandLine -notlike '*-contentproc*' } |
            ForEach-Object { [int]$_.ProcessId } | Sort-Object)
}
function script:Pids { return ((Mains) -join ',') }
function script:Engines {
    return @(Get-WmiObject Win32_Process -Filter "Name='xray.exe'" | Where-Object { $_.CommandLine -like '*xray_session.json*' }).Count
}
function script:Helpers([string]$mode) {
    return @(Get-WmiObject Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -match ('-Mode\s+"?' + $mode + '"?\s') }).Count
}
function script:EngineShape {
    try { $j = [IO.File]::ReadAllText((Join-Path $WorkDir 'xray_session.json')) | ConvertFrom-Json } catch { return 'no config' }
    return ('in=' + $j.inbounds[0].protocol + ':' + $j.inbounds[0].port + ' out=' + $j.outbounds[0].protocol)
}
function script:Hits([string]$server, [string]$site) {
    $file = Join-Path $env:UP_DIR ('up-' + $server + '.access.log')
    return @(Get-Content $file -ErrorAction SilentlyContinue | Where-Object { $_ -like ('*accepted*' + $site + ':443*') }).Count
}
# open $site in the running window (a second start hands the address over to it)
function script:Route([string]$step, [string]$site, [string]$want) {
    if ((Mains).Count -eq 0) { Ck "$step route" $false 'no window'; return }
    Start-Process -FilePath $env:ARENA_P_CHROME -ArgumentList ('--user-data-dir="' + (Get-UiProfile (Get-UiBrowser)) + '" "https://' + $site + '/"')
    $got = Pump 40 { (Hits $want $site) -gt 0 }
    [void](Pump 3 $null)
    $others = 0
    foreach ($s in @('http', 'socks', 'ss')) { if ($s -ne $want) { $others += (Hits $s $site) } }
    Ck "$step $site goes through the $want server" ($got -and $others -eq 0) ('hits=' + (Hits $want $site) + ' elsewhere=' + $others)
}
function script:Queue-Answers([string[]]$answers) {
    $script:Answers.Clear()
    foreach ($a in $answers) { if ($a) { $script:Answers.Enqueue($a) } }
    $script:Asked.Clear()
}
function script:Settle([string]$step) {
    $clock = [Diagnostics.Stopwatch]::StartNew()
    Update-UiState
    $done = Pump 240 { -not $script:ConnJob }
    [void](Pump 4 $null)
    Rep ('  [{0}] {1}s done={2} connected={3} asked={4} server={5} browser={6} check={7} engine: {8} window pid={9}' -f $step, [int]$clock.Elapsed.TotalSeconds, $done, $script:Connected, ($script:Asked -join ','), $script:Cur.Url, $script:Cur.Proxy, $script:Cur.TProxy, (EngineShape), (Pids))
    Rep ('       status: ' + $script:LblStatus.Text + ' | ' + $script:LblConn.Text + ' | ' + $script:LblInfo.Text)
}
function script:Go([string]$step, [string]$url, [string[]]$answers) {
    Queue-Answers $answers
    Connect-Proxy $url @($url) $false
    Settle $step
}
function script:Asks { return ($script:Asked -join ',') }
function script:Press($button, [string]$step) {
    $button.PerformClick()
    Settle $step
}
function script:Power([string]$step) {
    $script:PowerAt = [datetime]::MinValue
    $script:BtnPower.PerformClick()
    [void](Pump 10 { -not $script:Connected })
    [void](Pump 4 $null)
    Rep ('  [{0}] after the round button: windows={1} engines={2} status: {3}' -f $step, (Mains).Count, (Engines), $script:LblStatus.Text)
}

$http = 'http://127.0.0.1:18081'; $socks = 'socks5://127.0.0.1:18082'; $v2 = 'xray://ci-ss'; $dead = 'http://127.0.0.1:18099'
$local = '127.0.0.1:10911'
try {
    $script:Frm.Show()
    [void](Pump 4 $null)
    Ck 'question boxes are replaced by the driver' ((Get-Command Show-Ask).Definition -like '*Answers*') ''
    Rep ('browser: ' + (Get-UiBrowser).Key + ', location changer: ' + $script:Cfg.LOCSPOOF)

    Rep '===== unit: which window can be kept'
    $tmp = Join-Path $env:TEMP 'ci-ffprof'; New-Item -ItemType Directory -Force -Path $tmp | Out-Null
    Write-FirefoxPrefs $tmp 'socks5://127.0.0.1:10911'
    function script:Fake([string]$name, [string]$line) { New-Object PSObject -Property @{ Name = $name; CommandLine = $line } }
    $c1 = Fake 'chrome.exe' '"C:\x\chrome.exe" --proxy-server="socks5://127.0.0.1:10911" --user-data-dir="C:\ArenaProxyChrome\p"'
    $c2 = Fake 'chrome.exe' 'C:\x\chrome.exe --type=renderer --user-data-dir=C:\ArenaProxyChrome\p'
    $c3 = Fake 'msedge.exe' 'msedge.exe --proxy-server=http://127.0.0.1:10911 --user-data-dir=C:\ArenaProxyChrome\p'
    $c4 = Fake 'chrome.exe' '"C:\x\chrome.exe" --proxy-server="http://5.6.7.8:3128" --user-data-dir="C:\ArenaProxyChrome\p"'
    $f1 = Fake 'firefox.exe' ('"C:\x\firefox.exe" -profile "' + $tmp + '" -no-remote -new-window "https://x/"')
    Ck 'chrome on the local engine' ((Get-WindowProxy @($c1, $c2)) -eq 'socks5://127.0.0.1:10911') (Get-WindowProxy @($c1, $c2))
    Ck 'edge, unquoted' ((Get-WindowProxy @($c3)) -eq 'http://127.0.0.1:10911') (Get-WindowProxy @($c3))
    Ck 'direct to a remote proxy' ((Get-WindowProxy @($c4)) -eq '') ''
    Ck 'two windows, two addresses' ((Get-WindowProxy @($c1, $c4)) -eq '') ''
    Ck 'firefox socks profile' ((Get-WindowProxy @($f1)) -eq 'socks5://127.0.0.1:10911') (Get-WindowProxy @($f1))
    Write-FirefoxPrefs $tmp 'http://127.0.0.1:10911'
    Ck 'firefox http profile' ((Get-WindowProxy @($f1)) -eq 'http://127.0.0.1:10911') (Get-WindowProxy @($f1))
    Write-FirefoxPrefs $tmp 'http://5.6.7.8:3128'
    Ck 'firefox direct' ((Get-WindowProxy @($f1)) -eq '') ''

    Rep '===== a window opened on a SOCKS server'
    Go '1' $socks @()
    Ck '1 connected through the engine' ($script:Connected -and $script:Cur.Proxy -eq "socks5://$local" -and (Asks) -eq '') (EngineShape)
    $w = Pids
    Ck '1 one window' ((Mains).Count -eq 1) $w
    Route '1' 'example.com' 'socks'

    Go '2 keep -> HTTP' $http @('Yes')
    Ck '2 asked to keep, same window' ((Asks) -eq 'KeepAsk' -and (Pids) -eq $w -and $script:Connected) ''
    Ck '2 translated, same local address' ($script:Cur.Proxy -eq "socks5://$local" -and (EngineShape) -eq 'in=socks:10911 out=http') (EngineShape)
    Ck '2 status says switched' ($script:LblStatus.Text -eq $script:UiText.Switched) ''
    Route '2' 'example.org' 'http'

    # as for someone who has just clicked in the app: the browser is not in front
    Add-Type -Name Win -Namespace CiDrv -MemberDefinition '[DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int cmd);'
    foreach ($p in @(Get-Process chrome -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne [IntPtr]::Zero })) { [void][CiDrv.Win]::ShowWindow($p.MainWindowHandle, 6) }
    [void](Pump 2 $null)
    $script:Frm.Activate()
    [void](Pump 2 $null)
    $script:UseReal = $true
    $null = Start-Process -FilePath "$PSHOME\powershell.exe" -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$env:GITHUB_WORKSPACE\.ci\dialog.ps1`" -Title `"$($script:UiText.AppTitle)`" -Png `"$env:GUI_SHOTS\ask-keep.png`" -Report `"$env:GUI_REPORT`"" -WindowStyle Hidden
    Go '3 keep -> V2Ray (real box)' $v2 @()
    Ck '3 same window on the V2Ray server' ((Asks) -eq 'KeepAsk' -and (Pids) -eq $w -and $script:Connected -and $script:Cur.Url -eq $v2) (EngineShape)
    Route '3' 'example.net' 'ss'
    Shot 'gui-kept'

    Go '4 cancel' $socks @('Cancel')
    Ck '4 cancel changes nothing' ($script:Connected -and $script:Cur.Url -eq $v2 -and (Pids) -eq $w) ''
    Route '4' 'www.iana.org' 'ss'

    Go '5 no -> reopen' $socks @('No')
    Ck '5 window closed and opened again' ((Pids) -ne $w -and (Mains).Count -eq 1 -and $script:Connected) (Pids)
    $w = Pids
    Route '5' 'www.python.org' 'socks'

    Go '6 keep -> dead server' $dead @('Yes', 'Cancel')
    Ck '6 window stays, nothing behind it' ((Asks) -eq 'KeepAsk,InfoFailKeep' -and -not $script:Connected -and (Pids) -eq $w -and (Engines) -eq 0) ''
    Ck '6 status says so' ($script:LblStatus.Text -eq $script:UiText.WindowOffline) ''

    Go '7 keep -> HTTP again' $http @('Yes')
    Ck '7 the same window works again' ((Asks) -eq 'KeepAsk' -and (Pids) -eq $w -and $script:Connected) ''
    Route '7' 'www.mozilla.org' 'http'

    $script:Queue = @($script:Cur.Url, $v2); $script:QueueIx = 0
    Queue-Answers @('Yes'); Press $script:BtnNext '8 next button'
    Ck '8 next button keeps the window' ((Asks) -eq 'KeepAsk' -and (Pids) -eq $w -and $script:Cur.Url -eq $v2 -and $script:Connected) ''
    Route '8' 'www.debian.org' 'ss'

    $script:Queue = @($v2, $dead, $socks); $script:QueueIx = 0
    Queue-Answers @('Yes', 'Yes'); Press $script:BtnNext '9 next -> dead -> try next'
    Ck '9 asked about the window only once' ((Asks) -eq 'KeepAsk,InfoFailKeep' -and (Pids) -eq $w -and $script:Cur.Url -eq $socks -and $script:Connected) (Asks)
    Route '9' 'www.apache.org' 'socks'
    Ck '9 one helper watching one engine' ((Helpers 'xraywatch') -eq 1 -and (Engines) -eq 1) ('watchers=' + (Helpers 'xraywatch') + ' engines=' + (Engines))

    Rep '----- the round button while the new server is still being checked'
    $slow = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Loopback, 18098); $slow.Start()   # accepts, never answers
    Queue-Answers @('Yes')
    Connect-Proxy 'http://127.0.0.1:18098' @('http://127.0.0.1:18098') $false
    $checking = Pump 30 { $script:Cur.Proxy -and $script:ConnJob }
    [void](Pump 2 $null)
    $still = [bool]$script:ConnJob
    $script:PowerAt = [datetime]::MinValue
    $script:BtnPower.PerformClick()
    [void](Pump 6 $null)
    Ck '9b cancel while checking keeps the window' ($checking -and $still -and (Asks) -eq 'KeepAsk' -and -not $script:ConnJob -and -not $script:Connected -and (Pids) -eq $w -and (Engines) -eq 0 -and $script:LblStatus.Text -eq $script:UiText.WindowOffline) ('checking=' + $still + ' engines=' + (Engines) + ' status: ' + $script:LblStatus.Text)
    $slow.Stop()

    Go '10 keep -> V2Ray that cannot start' 'xray://ci-missing' @('Yes', 'No')
    Ck '10 window stays, not connected' ((Asks) -eq 'KeepAsk,V2FailAsk' -and -not $script:Connected -and (Pids) -eq $w) ''

    Go '11 keep -> HTTP' $http @('Yes')
    Ck '11 connected again' ($script:Connected -and (Pids) -eq $w) ''
    Power '11'
    Ck '11 disconnect still closes the window' ((Mains).Count -eq 0 -and (Engines) -eq 0 -and -not $script:Connected) ''

    Rep '===== a window opened on an HTTP server'
    Go '12' $http @()
    Ck '12 window on http' ($script:Cur.Proxy -eq "http://$local") (EngineShape)
    $w = Pids
    Route '12' 'www.kernel.org' 'http'
    Go '13 keep -> SOCKS' $socks @('Yes')
    Ck '13 translated http -> socks' ((Pids) -eq $w -and (EngineShape) -eq 'in=socks:10911 out=socks' -and $script:Connected) (EngineShape)
    Route '13' 'www.w3.org' 'socks'
    Go '14 keep -> V2Ray' $v2 @('Yes')
    Ck '14 V2Ray under an http window' ((Pids) -eq $w -and $script:Cur.Proxy -eq "http://$local" -and $script:Connected) (EngineShape)
    Route '14' 'www.ietf.org' 'ss'

    Rep '===== engine file missing: the window cannot be kept'
    $exe = Join-Path $WorkDir 'xray\xray.exe'
    Rename-Item $exe 'xray.hidden'
    $direct = "http://$($env:UP_LAN):18081"
    Go '15 keep -> HTTP without the engine' $direct @('Yes', 'Yes')
    Ck '15 asked, then reopened directly' ((Asks) -eq 'KeepAsk,ReopenAsk' -and (Pids) -ne $w -and $script:Cur.Proxy -eq $direct -and $script:Connected) $script:Cur.Proxy
    $w = Pids
    Rename-Item (Join-Path $WorkDir 'xray\xray.hidden') 'xray.exe'
    Route '15' 'www.gnu.org' 'http'
    Go '16 direct window' $socks @('Yes')
    Ck '16 a direct window has to be reopened' ((Asks) -eq 'CloseOld' -and (Pids) -ne $w -and $script:Cur.Proxy -eq "socks5://$local" -and $script:Connected) ''
    Route '16' 'www.sqlite.org' 'socks'

    Rep '===== window closed by hand'
    foreach ($p in Mains) { Stop-Process -Id $p -Force -ErrorAction SilentlyContinue }
    $gone = Pump 60 { (Engines) -eq 0 -and -not $script:Connected }
    Ck '17 engine stops after the window is closed' $gone ('engines=' + (Engines) + ' connected=' + $script:Connected)

    Rep '===== location changer'
    $script:Cfg.LOCSPOOF = '1'; $script:Cfg.LOCSCOPE = 'BROWSER'
    $status = Join-Path $WorkDir 'loc_status.txt'
    Go '18' $http @()
    [void](Pump 40 { Test-Path $status })
    Ck '18 location set in the new window' ((Get-FirstLine $status) -like 'OK*' -and (Helpers 'loc') -eq 1) (Get-FirstLine $status)
    $w = Pids
    $old = @(Get-WmiObject Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -match '-Mode\s+"?loc"?\s' } | ForEach-Object { $_.ProcessId })
    Remove-Item $status -Force
    Go '19 keep, location' $socks @('Yes')
    [void](Pump 40 { Test-Path $status })
    $new = @(Get-WmiObject Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -match '-Mode\s+"?loc"?\s' } | ForEach-Object { $_.ProcessId })
    Ck '19 new location helper, old one gone' ((Get-FirstLine $status) -like 'OK*' -and $new.Count -eq 1 -and $new[0] -ne $old[0] -and (Pids) -eq $w) ((Get-FirstLine $status) + ' old=' + ($old -join ',') + ' new=' + ($new -join ','))
    Route '19' 'www.php.net' 'socks'

    $tz = [string](& tzutil.exe /g)
    Rep ('windows time zone before: ' + $tz)
    $script:Cfg.LOCSCOPE = 'WINDOWS'
    Go '20 keep, whole windows' $http @('Yes')
    $changed = Pump 60 { [string](& tzutil.exe /g) -ne $tz }
    [void](Pump 8 $null)
    Ck '20 windows time zone follows' ($changed -and (Test-Path (Join-Path $WorkDir 'win_original.txt')) -and (Helpers 'winwatch') -eq 1) ([string](& tzutil.exe /g))
    Go '21 keep, whole windows again' $socks @('Yes')
    [void](Pump 25 $null)
    Ck '21 still spoofed, one helper' ([string](& tzutil.exe /g) -ne $tz -and (Helpers 'winwatch') -eq 1 -and (Pids) -eq $w) ([string](& tzutil.exe /g))
    $script:Cfg.LOCSPOOF = '0'
    Go '22 keep, location off' $http @('Yes')
    Ck '22 location off restores windows' ([string](& tzutil.exe /g) -eq $tz -and -not (Test-Path (Join-Path $WorkDir 'win_original.txt')) -and (Helpers 'winwatch') -eq 0 -and (Helpers 'loc') -eq 0) ([string](& tzutil.exe /g))
    $script:Cfg.LOCSPOOF = '1'
    Go '23 keep, whole windows' $socks @('Yes')
    [void](Pump 60 { [string](& tzutil.exe /g) -ne $tz })
    Ck '23 spoofed again' ([string](& tzutil.exe /g) -ne $tz) ''
    Power '23'
    $back = Pump 60 { [string](& tzutil.exe /g) -eq $tz -and -not (Test-Path (Join-Path $WorkDir 'win_original.txt')) }
    Ck '23 restored after disconnect' $back ([string](& tzutil.exe /g))
    Ck '23 no location line left over' (-not $script:LblDetail.Text) $script:LblDetail.Text
    $script:Cfg.LOCSPOOF = '0'; $script:Cfg.LOCSCOPE = 'BROWSER'

    if ($env:ARENA_P_FIREFOX) {
        Rep '===== Firefox'
        $script:Browsers = @(Get-UiBrowsers)
        $script:Cfg.BROWSER = 'Firefox'
        Go '24 firefox' $http @()
        [void](Pump 20 { (Mains).Count -gt 0 })
        [void](Pump 10 $null)
        $w = Pids
        Ck '24 firefox window on http' ($script:Connected -and (Get-WindowProxy @(Get-ArenaWindows)) -eq "http://$local") ((Get-WindowProxy @(Get-ArenaWindows)) + ' pid ' + $w)
        $script:Cfg.LOCSPOOF = '1'
        Go '25 firefox keep -> SOCKS' $socks @('Yes')
        Ck '25 says the firefox location cannot change while open' ($script:LblDetail.Text -eq $script:UiText.LocReopen) $script:LblDetail.Text
        $script:Cfg.LOCSPOOF = '0'
        Ck '25 same firefox window' ((Asks) -eq 'KeepAsk' -and (Pids) -eq $w -and $script:Connected) (EngineShape)
        $code = (& $CurlExe -s -o NUL -w '%{http_code}' --max-time 20 -x "http://$local" 'https://www.openssl.org/') -join ''
        Ck '25 the window''s address now leads to the SOCKS server' ((Hits 'socks' 'www.openssl.org') -gt 0 -and (Hits 'http' 'www.openssl.org') -eq 0) ('http ' + $code)
        Shot 'gui-firefox'
        Power '25'
        $script:Cfg.BROWSER = ''
    }
} catch { Rep ('GUI DRIVER ERROR: ' + $_ + ' ' + $_.ScriptStackTrace); $script:Fails++ }
Rep ('===== failures: ' + $script:Fails)
Rep '--- window log'
foreach ($l in @($script:RtbLog.Text -split "`n" | Where-Object { $_ -match 'window\]|\[X\]|\[!\]|ERROR' } | Select-Object -First 40)) { Rep ('  ' + $l) }
$global:Error | Select-Object -First 15 | ForEach-Object { Rep ('err line ' + $_.InvocationInfo.ScriptLineNumber + ': ' + (([string]$_) -replace '\s+', ' ')) }
foreach ($p in Mains) { Stop-Process -Id $p -Force -ErrorAction SilentlyContinue }
Stop-XraySession
[Environment]::Exit(0)
