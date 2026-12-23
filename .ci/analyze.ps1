# Temporary: measures every server the search called "working".
param($Lib, $Work, $Curl, $Save, $ChromeExe, $List, $Report)
$rep = $Report
function Rep($s) { Add-Content -Path $rep -Value ([string]$s) -Encoding UTF8 }
. $Lib -WorkDir $Work -CurlPath $Curl -SaveFile $Save -Exclude 'IR,CN,KP' -TestSite 'YOUTUBE' -Browser $ChromeExe -ResultFile "$Work\an_res.txt" -CacheFile "$Work\an_cache.txt"
try {
    $rows = @()
    foreach ($l in @(Get-Content $List -Encoding UTF8)) {
        $f = $l -split "`t"
        if ($f.Count -lt 8 -or $f[0] -notlike 'xray://*' -or -not $f[7]) { continue }
        $id = $f[0].Substring(7)
        $it = ConvertFrom-ShareLink $f[7] ($id.EndsWith('-f'))
        if ($it) { $it.Id = $id; $script:XrayMap[$id] = $it; $rows += New-Object PSObject -Property @{ Id = $id; Label = $it.Label; Cat = $f[1]; Ping = $f[2]; Status = $f[6] } }
    }
    Rep ('working servers in the list: ' + $rows.Count)
    $rows = @($rows | Select-Object -First 30)
    if ($rows.Count -eq 0) { return }
    Confirm-XrayPool @($rows | ForEach-Object { $_.Id })
    Rep ('local ports opened: ' + $script:XrayPorts.Count)

    $measure = {
        param($curl, $px)
        $ua = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Safari/537.36'
        $g = 0; for ($i = 0; $i -lt 3; $i++) { if ([string](& $curl -s -o NUL -w '%{http_code}' --connect-timeout 8 --max-time 10 -x $px https://www.gstatic.com/generate_204 2>$null) -eq '204') { $g++ } }
        $fmt = '%{http_code},%{size_download},%{time_starttransfer},%{time_total}'
        $range = [string](& $curl -s -o NUL -w $fmt --range 0-65535 --connect-timeout 8 --max-time 20 -x $px -A $ua https://www.youtube.com/ 2>$null); $r1 = $LASTEXITCODE
        $full = [string](& $curl -s -o NUL -w $fmt --connect-timeout 8 --max-time 25 -x $px -A $ua https://www.youtube.com/ 2>$null); $r2 = $LASTEXITCODE
        $big = [string](& $curl -s -o NUL -w $fmt --connect-timeout 8 --max-time 15 -x $px -A $ua 'https://speed.cloudflare.com/__down?bytes=1000000' 2>$null); $r3 = $LASTEXITCODE
        $args8 = @(); for ($i = 0; $i -lt 8; $i++) { $args8 += '-o', 'NUL', ('https://speed.cloudflare.com/__down?bytes=60000&i=' + $i) }
        $par = @(& $curl -s --parallel --parallel-immediate --parallel-max 8 -w '%{http_code}:%{size_download};' --connect-timeout 10 --max-time 20 -x $px -A $ua @args8 2>$null); $r4 = $LASTEXITCODE
        $okPar = @((($par -join '') -split ';') | Where-Object { $_ -eq '200:60000' }).Count
        return ("g204=$g/3 range64k=[$range rc=$r1] ytfull=[$full rc=$r2] 1MB=[$big rc=$r3] parallel=$okPar/8 rc=$r4")
    }
    for ($round = 1; $round -le 2; $round++) {
        Rep ('--- round ' + $round + ' at ' + (Get-Date).ToUniversalTime().ToString('HH:mm:ss'))
        $pool = [RunspaceFactory]::CreateRunspacePool(1, 6); $pool.Open()
        $runs = @()
        foreach ($r in $rows) {
            if (-not $script:XrayPorts.ContainsKey($r.Id)) { continue }
            $px = 'socks5h://127.0.0.1:' + $script:XrayPorts[$r.Id]
            $ps = [PowerShell]::Create(); $ps.RunspacePool = $pool
            [void]$ps.AddScript($measure.ToString()).AddArgument($CurlExe).AddArgument($px)
            $runs += New-Object PSObject -Property @{ PS = $ps; A = $ps.BeginInvoke(); Row = $r }
        }
        foreach ($run in $runs) {
            $o = ''; try { $o = [string](@($run.PS.EndInvoke($run.A))[0]) } catch { $o = "error $_" }
            $run.PS.Dispose()
            Rep ('{0,-9} {1,5}ms {2,-22} {3} | {4}' -f $run.Row.Cat, $run.Row.Ping, $run.Row.Status, $run.Row.Label, $o)
        }
        $pool.Close()
        if ($round -eq 1) { Start-Sleep -Seconds 90 }
    }

    Rep '--- headless chrome youtube through the first 8'
    foreach ($r in @($rows | Select-Object -First 8)) {
        if (-not $script:XrayPorts.ContainsKey($r.Id)) { continue }
        $id = 'ci' + [guid]::NewGuid().ToString('N').Substring(0, 8)
        $tp = "$Work\an_$id"; $dom = "$Work\an_$id.html"; $er = "$Work\an_$id.err"
        $a = '--headless=new --disable-gpu --no-first-run --disable-quic --window-size=1280,900 --user-data-dir="' + $tp + '" --proxy-server="socks5://127.0.0.1:' + $script:XrayPorts[$r.Id] + '" --virtual-time-budget=20000 --timeout=45000 --dump-dom "https://www.youtube.com/"'
        $sw = [Diagnostics.Stopwatch]::StartNew()
        $p = Start-Process -FilePath $ChromeExe -ArgumentList $a -PassThru -NoNewWindow -RedirectStandardOutput $dom -RedirectStandardError $er
        $done = $p.WaitForExit(65000)
        if (-not $done) { try { $p.Kill() } catch {} }
        Get-CimInstance Win32_Process -Filter "Name='chrome.exe'" | Where-Object { $_.CommandLine -like "*$id*" } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
        Start-Sleep -Milliseconds 500
        $d = ''; try { $d = [IO.File]::ReadAllText($dom) } catch {}
        $jd = Judge-Dom $d $Sites[0]
        Rep ('{0} -> len={1} t={2:0}s title="{3}" {4} judge={5} ({6})' -f $r.Label, $d.Length, $sw.Elapsed.TotalSeconds, [regex]::Match($d, '(?i)<title>([^<]*)').Groups[1].Value, [regex]::Match($d, 'ERR_[A-Z0-9_]+').Value, $jd[0], $jd[1])
        Remove-Item $tp, $dom, $er -Recurse -Force -ErrorAction SilentlyContinue
    }
    Stop-XrayPool
} catch { Rep ('analysis error: ' + $_ + ' ' + $_.ScriptStackTrace) }
