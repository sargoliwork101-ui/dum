# Temporary: checks the new verification logic on Windows PowerShell 5.1.
param($Lib, $OldLib, $Work, $Curl, $ChromeExe, $EdgeExe, $Report)
$rep = $Report
function Rep($s) { Add-Content -Path $rep -Value ([string]$s) -Encoding UTF8 }
. $Lib -WorkDir $Work -CurlPath $Curl -SaveFile '' -Exclude 'IR,CN,KP' -TestSite 'YOUTUBE' -Browser $ChromeExe -ResultFile "$Work\u_res.txt" -CacheFile "$Work\u_cache.txt"
$script:fails = 0
function Check([string]$name, [bool]$ok, [string]$extra = '') {
    if ($ok) { Rep ('PASS ' + $name + ' ' + $extra) } else { Rep ('FAIL ' + $name + ' ' + $extra); $script:fails++ }
}
try {
    # ---- a local web server: a full page, a page that stops after 10 KB, a small one ----
    Add-Type -TypeDefinition @'
using System; using System.Net; using System.Net.Sockets; using System.Text; using System.Threading.Tasks;
public static class Pages {
  public static void Start(int port) {
    var l = new TcpListener(IPAddress.Loopback, port); l.Start();
    Task.Run(() => { while (true) { var c = l.AcceptTcpClient(); Task.Run(() => Serve(c)); } });
  }
  static void Serve(TcpClient c) {
    try {
      var s = c.GetStream(); var buf = new byte[4096]; int n = s.Read(buf, 0, buf.Length);
      var path = Encoding.ASCII.GetString(buf, 0, n).Split(' ')[1];
      int len = path == "/small" ? 500 : 200000; int send = path == "/stall" ? 10000 : len;
      var head = Encoding.ASCII.GetBytes("HTTP/1.1 200 OK\r\nContent-Type: text/html\r\nContent-Length: " + len + "\r\nConnection: close\r\n\r\n");
      s.Write(head, 0, head.Length);
      var body = Encoding.ASCII.GetBytes("<title>x YouTube</title>".PadRight(send, 'a'));
      s.Write(body, 0, body.Length); s.Flush();
      if (send < len) System.Threading.Thread.Sleep(30000);
      c.Close();
    } catch { }
  }
}
'@
    [Pages]::Start(48765)
    foreach ($case in @(@('/full', 'ok'), @('/small', 'ok'), @('/stall', 'stall'))) {
        $d = Diag-Fetch ('http://127.0.0.1:48765' + $case[0]) ''
        Check ('Diag-Fetch ' + $case[0]) ($d.Kind -eq $case[1]) ($d.Kind + ' [' + $d.Text + ']')
    }

    # ---- the test result line ----
    $c = New-Object PSObject -Property @{ Proto = 'socks5'; Addr = '1.2.3.4:5'; TcpMs = 10 }
    $r = ConvertTo-TestResult $c '204|0.5|1|200|0|0|||1|1'
    Check 'stalled result is not usable' ($null -eq $r -and $script:Stalled.ContainsKey('socks5://1.2.3.4:5'))
    $c2 = New-Object PSObject -Property @{ Proto = 'socks5'; Addr = '1.2.3.4:6'; TcpMs = 10 }
    $r = ConvertTo-TestResult $c2 '204|0.5|1|200|1|0|||0|0'
    Check 'good result is kept' ($null -ne $r -and (Is-Proven $r))

    # ---- a half-loaded page is not proof ----
    $full = '<html><head><title>YouTube</title></head><body>' + ('x' * 100000) + '</body></html>'
    $half = '<html><head><title>YouTube</title></head><body>' + ('x' * 10000) + '</body></html>'
    Check 'full YouTube page passes' ([bool](Judge-Dom $full $SiteYT)[0])
    $j = Judge-Dom $half $SiteYT
    Check 'half-loaded page is unsure, not passed' ((-not $j[0]) -and $null -eq (Get-Verdict @{ u = @{ Ok = $j[0]; Reason = $j[1] } } 'u')) $j[1]

    # ---- speed bands: nothing downloaded is never ahead of a measured one ----
    $u = New-Object PSObject -Property @{ Url = 'u1'; TooSlow = $false }
    Check 'not measured = band 2' ((Get-SpeedBand $u) -eq 2)
    foreach ($kb in @(0, -1)) { $script:SpeedKB['u1'] = $kb; Check ('speed ' + $kb + ' = band 3') ((Get-SpeedBand $u) -eq 3) }
    Check 'speed text for 0' ((Format-Speed 0) -eq 'speed test failed') (Format-Speed 0)

    # ---- Firefox profile of the window ----
    $fd = Join-Path $Work 'u_ff'; New-Item -ItemType Directory -Force -Path $fd | Out-Null
    Write-FirefoxPrefs $fd 'socks5://127.0.0.1:10911'
    $p = [IO.File]::ReadAllText("$fd\user.js")
    Check 'firefox socks: http/ssl cleared' ($p -match '"network\.proxy\.http", ""' -and $p -match '"network\.proxy\.ssl_port", 0' -and $p -match '"network\.proxy\.socks", "127\.0\.0\.1"' -and $p -match 'socks_port", 10911')
    Write-FirefoxPrefs $fd 'http://10.1.2.3:8080'
    $p = [IO.File]::ReadAllText("$fd\user.js")
    Check 'firefox http: socks cleared' ($p -match '"network\.proxy\.socks", ""' -and $p -match 'socks_port", 0' -and $p -match '"network\.proxy\.ssl", "10\.1\.2\.3"')

    # ---- the hidden browser itself ----
    # what the browser really writes for the self-test command
    $tp = Join-Path $Work 'TestProfile_cidiag'; New-Item -ItemType Directory -Force -Path $tp | Out-Null
    foreach ($round in 1..3) {
        $df = Join-Path $Work "diag$round.html"; $ef = Join-Path $Work "diag$round.err"
        $a = '--headless --disable-gpu --no-first-run --user-data-dir="' + $tp + '" --timeout=10000 --dump-dom "data:text/html,<title>arena-selftest</title>"'
        $sw = [Diagnostics.Stopwatch]::StartNew()
        $pr = Start-Process -FilePath $ChromeExe -ArgumentList $a -PassThru -NoNewWindow -RedirectStandardOutput $df -RedirectStandardError $ef
        $null = $pr.Handle
        $done = $pr.WaitForExit(30000)
        $plain = 'ok'; try { $null = [IO.File]::ReadAllText($df) } catch { $plain = 'FAILS (in use)' }
        $shared = ''; try { $shared = Read-Shared $df } catch { $shared = 'shared read failed: ' + $_ }
        Rep ("INFO self-test round $round : exited=$done code=$($pr.ExitCode) after $([int]$sw.Elapsed.TotalMilliseconds)ms; ReadAllText $plain; shared read: " + ($shared -replace '\s+', ' '))
        $er = ''; try { $er = Read-Shared $ef } catch {}
        if ($er) { Rep ('    stderr: ' + (($er -replace '\s+', ' ') + '').Substring(0, [Math]::Min(300, ($er -replace '\s+', ' ').Length))) }
        Stop-TestBrowser $tp
        Start-Sleep -Seconds 1
    }

    $script:HeadlessOk = $null; $Browser = $ChromeExe
    Check 'headless self-test with Chrome' (Test-HeadlessWorks)
    if ($EdgeExe) { $script:HeadlessOk = $null; $Browser = $EdgeExe; Rep ('INFO headless self-test with Edge: ' + (Test-HeadlessWorks)) }
    $script:HeadlessOk = $null; $Browser = "$env:SystemRoot\System32\where.exe"
    Check 'a browser that cannot do it is detected' (-not (Test-HeadlessWorks))
    $script:HeadlessOk = $null; $Browser = $ChromeExe
    $dead = New-Object PSObject -Property @{ Url = 'socks5://127.0.0.1:9'; Proto = 'socks5'; Addr = '127.0.0.1:9' }
    $v = Verify-InBrowser @($dead) 1 40
    Check 'a dead proxy fails in the real browser' ($false -eq (Get-Verdict $v $dead.Url)) ([string]$v[$dead.Url].Reason)

    # ---- choosing, with a scripted browser ----
    $script:Fake = @{}
    function Measure-Speed($Items) { foreach ($i in $Items) { if ($i -and -not $script:SpeedKB.ContainsKey($i.Url)) { $script:SpeedKB[$i.Url] = 500; $script:Replies[$i.Url] = 3 } } }
    function Test-KeepLooking($Pool) { return $false }
    function Save-Found($r) { }
    function Verify-InBrowser($Items, $Parallel, $TimeoutSec) {
        $h = @{}
        foreach ($i in $Items) { $script:Asked += $i.Url; if ($script:Fake.ContainsKey($i.Url)) { $h[$i.Url] = $script:Fake[$i.Url] } }
        return $h
    }
    function Mk([int]$n) { New-Object PSObject -Property @{ Url = ('socks5://10.0.0.' + $n + ':1'); Proto = 'socks5'; Addr = ('10.0.0.' + $n + ':1'); RootClean = $true; Score = $n; TooSlow = $false; RootChallenge = $false; Code = '204'; RootCode = '200'; TimeSec = 1.0; TcpMs = 100 } }
    function Reset([bool]$headless) { $script:BrowserFailed = @{}; $script:BrowserTestsDone = 0; $script:SpeedKB = @{}; $script:Replies = @{}; $script:HeadlessOk = $headless; $script:Fake = @{}; $script:Asked = @(); $script:BrowserCheckStopped = $false }
    $ok = @{ Ok = $true; Reason = 'page' }; $no = @{ Ok = $false; Reason = 'no output' }; $cf = @{ Ok = $false; Reason = 'Cloudflare challenge page' }
    $pool = @(1..20 | ForEach-Object { Mk $_ })

    Reset $true
    foreach ($n in 1..4) { $script:Fake[$pool[$n - 1].Url] = $no }; $script:Fake[$pool[4].Url] = $ok; $script:Fake[$pool[5].Url] = $ok
    $s = Select-Verified @($pool[0..5])
    Check 'first four fail: the fifth is chosen' ($s -and $s.Pick.Url -eq $pool[4].Url -and $s.Grade -eq 'BROWSER_VERIFIED') ([string]$s.Pick.Url)

    Reset $true
    foreach ($r in $pool[0..5]) { $script:Fake[$r.Url] = $no }
    $s = Select-Verified @($pool[0..5])
    Check 'all fail: nothing is chosen' ($null -eq $s -and $script:BrowserFailed.Count -eq 6)

    Reset $false
    $s = Select-Verified @($pool[0..5])
    Check 'browser test unusable: best page server, ROOT_VERIFIED' ($s -and $s.Pick.Url -eq $pool[0].Url -and $s.Grade -eq 'ROOT_VERIFIED' -and $script:Asked.Count -eq 0)

    Reset $true
    foreach ($r in $pool[0..5]) { $script:Fake[$r.Url] = $no }; $script:Fake[$pool[1].Url] = $cf
    $s = Select-Verified @($pool[0..5])
    Check 'Cloudflare challenge: kept as unsure' ($s -and $s.Pick.Url -eq $pool[1].Url -and $s.Grade -eq 'ROOT_VERIFIED') ([string]$s.Pick.Url)

    Reset $true
    foreach ($r in $pool) { $script:Fake[$r.Url] = $no }
    $s = Select-Verified $pool
    Check 'limit of browser tests respected' ($script:Asked.Count -eq 12 -and $s -and $s.Pick.Url -eq $pool[12].Url) ('asked ' + $script:Asked.Count + ' pick ' + [string]$s.Pick.Url)

    # ---- the old code, same situation (for comparison) ----
    if ($OldLib) {
        . $OldLib -WorkDir $Work -CurlPath $Curl -SaveFile '' -Exclude 'IR,CN,KP' -TestSite 'YOUTUBE' -Browser $ChromeExe -ResultFile "$Work\u_res.txt" -CacheFile "$Work\u_cache.txt"
        function Measure-Speed($Items) { foreach ($i in $Items) { if ($i -and -not $script:SpeedKB.ContainsKey($i.Url)) { $script:SpeedKB[$i.Url] = 500; $script:Replies[$i.Url] = 3 } } }
        function Test-KeepLooking($Pool) { return $false }
        function Test-BrowserCandidate($r) { return $false }
        $script:BrowserFailed = @{}; $script:BrowserTestsDone = 0; $script:SpeedKB = @{}; $script:Replies = @{}
        $s = Select-Verified @($pool[0..5])
        Rep ('INFO old code, every browser test fails -> picks ' + [string]$s.Pick.Url + ' as ' + [string]$s.Grade)
    }
} catch { Rep ('FAIL units stopped: ' + $_ + ' ' + $_.ScriptStackTrace); $script:fails++ }
Rep ('unit failures: ' + $script:fails)
