# Temporary: runs the real engine of the .bat end to end on a Windows runner
# (real Xray-core, real lists, real curl and Chrome) and returns the logs.
$ErrorActionPreference = 'Continue'
$ProgressPreference = 'SilentlyContinue'
$ws = $env:GITHUB_WORKSPACE
$out = Join-Path $env:RUNNER_TEMP 'e2e'
New-Item -ItemType Directory -Force -Path $out | Out-Null
$log = Join-Path $out 'log.txt'
$shots = @()
function Note($s) { Add-Content -Path $log -Value ([string]$s) -Encoding UTF8; Write-Host $s }
function Send-Blob([string]$path) {
    $body = @{ content = [Convert]::ToBase64String([IO.File]::ReadAllBytes($path)); encoding = 'base64' } | ConvertTo-Json -Compress
    $r = Invoke-RestMethod -Method Post -Uri "https://api.github.com/repos/$env:GITHUB_REPOSITORY/git/blobs" -Headers @{ Authorization = "token $env:GH_TOKEN"; 'User-Agent' = 'e2e' } -Body $body -ContentType 'application/json'
    return $r.sha
}

try {
    Note ('PowerShell ' + $PSVersionTable.PSVersion + ' / ' + [Environment]::OSVersion.VersionString + ' / ' + (Get-Date).ToUniversalTime().ToString('u'))
    $curl = "$env:SystemRoot\System32\curl.exe"
    Note ((& $curl --version) -join ' | ')
    $chrome = [string](Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\chrome.exe').'(default)'
    Note ('chrome: ' + $chrome + ' ' + (Get-Item $chrome).VersionInfo.ProductVersion)

    $app = Join-Path $out 'app'
    New-Item -ItemType Directory -Force -Path $app | Out-Null
    Copy-Item "$ws\Arena-Chrome-Proxy.bat" $app
    $env:ARENA_SELF = "$app\Arena-Chrome-Proxy.bat"
    $work = Join-Path $env:LOCALAPPDATA 'ArenaProxyChrome'
    New-Item -ItemType Directory -Force -Path $work | Out-Null
    $t = [IO.File]::ReadAllText($env:ARENA_SELF)
    $m = '#' * 3 + 'PSCODE' + '#' * 3
    $engine = $t.Substring($t.IndexOf($m) + $m.Length)
    # a debug copy that also keeps the errors of the test threads
    $dbg = "$work\finder_dbg.ps1"
    $old = 'try { $out = @($pair.PS.EndInvoke($pair.Async)) } catch {}'
    $new = $old + "`r`n    try { foreach (`$er in `$pair.PS.Streams.Error) { `$global:ThreadErrors += @([string]`$er) } } catch {}"
    if (-not $engine.Contains($old)) { Note 'WARNING: debug patch point not found' }
    [IO.File]::WriteAllText($dbg, $engine.Replace($old, $new))
    $lib = "$work\finder_lib.ps1"
    $cut = $engine.IndexOf('# ---------------- Main ----------------')
    [IO.File]::WriteAllText($lib, $engine.Substring(0, $cut))

    function Run-Mode([string]$name, [hashtable]$params, [int]$timeoutSec) {
        $gl = "$out\$name.gui.log"
        $params['WorkDir'] = $work; $params['CurlPath'] = $curl; $params['SaveFile'] = "$app\Arena-Saved-Proxies.txt"
        if ($params.ContainsKey('SaveFile2')) { $params['SaveFile'] = $params['SaveFile2']; $params.Remove('SaveFile2') }
        $params['ForGui'] = $true; $params['GuiLog'] = $gl
        $lit = @($params.Keys | ForEach-Object {
                $v = $params[$_]
                if ($v -is [bool]) { "'$_' = `$" + $v.ToString().ToLower() } else { "'$_' = '" + ([string]$v).Replace("'", "''") + "'" }
            }) -join '; '
        $err = "$out\$name.err.txt"
        $wrap = "$out\$name.wrap.ps1"
        $code = @"
`$global:MaximumErrorCount = 4096
`$global:ThreadErrors = @()
`$p = @{ $lit }
`$Error.Clear()
& '$dbg' @p
`$rc = `$LASTEXITCODE
`$all = @(`$Error | ForEach-Object { '{0} @ line {1}: {2}' -f `$_.Exception.GetType().Name, `$_.InvocationInfo.ScriptLineNumber, (([string]`$_.Exception.Message) -replace '\s+', ' ') })
`$all += @(`$global:ThreadErrors | ForEach-Object { 'thread: ' + (`$_ -replace '\s+', ' ') })
`$all | Group-Object | Sort-Object Count -Descending | Select-Object -First 30 | ForEach-Object { '{0}x {1}' -f `$_.Count, `$_.Name } | Set-Content -Path '$err' -Encoding UTF8
exit `$rc
"@
        [IO.File]::WriteAllText($wrap, $code)
        $sw = [Diagnostics.Stopwatch]::StartNew()
        $p = Start-Process -FilePath "$PSHOME\powershell.exe" -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$wrap`"" -PassThru -NoNewWindow
        $null = $p.Handle
        if (-not $p.WaitForExit($timeoutSec * 1000)) { Note "TIMEOUT $name"; try { $p.Kill() } catch {} }
        Note ("===== $name : exit=" + $p.ExitCode + ' time=' + [int]$sw.Elapsed.TotalSeconds + 's')
        if (Test-Path $gl) { foreach ($l in @(Get-Content $gl -Encoding UTF8)) { Note ('  ' + $l) } }
        if (Test-Path "$gl.list") { Note '  --- .list'; foreach ($l in @(Get-Content "$gl.list" -Encoding UTF8 | Select-Object -First 40)) { Note ('  ' + (($l -split "`t")[0..6] -join ' | ')) } }
        Note '  --- hidden errors'
        if (Test-Path $err) { foreach ($l in @(Get-Content $err -Encoding UTF8)) { Note ('  ' + $l) } }
    }

    function Test-Page([string]$url, [string]$proxy, [int]$sec = 40) {
        $id = 'ci' + [guid]::NewGuid().ToString('N').Substring(0, 8)
        $tp = "$out\tp_$id"; $dom = "$out\dom_$id.html"; $er = "$out\dom_$id.err"
        $a = '--headless=new --disable-gpu --no-first-run --no-default-browser-check --disable-quic --mute-audio --window-size=1280,900 --user-data-dir="' + $tp + '" --virtual-time-budget=20000 --timeout=' + ($sec * 1000) + ' --dump-dom "' + $url + '"'
        if ($proxy) { $a = '--proxy-server="' + $proxy + '" ' + $a }
        $sw = [Diagnostics.Stopwatch]::StartNew()
        $p = Start-Process -FilePath $chrome -ArgumentList $a -PassThru -NoNewWindow -RedirectStandardOutput $dom -RedirectStandardError $er
        $done = $p.WaitForExit(($sec + 20) * 1000)
        if (-not $done) { try { $p.Kill() } catch {} }
        Get-CimInstance Win32_Process -Filter "Name='chrome.exe'" | Where-Object { $_.CommandLine -like "*$id*" } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
        Start-Sleep -Milliseconds 500
        $d = ''; try { $d = [IO.File]::ReadAllText($dom) } catch {}
        $title = [regex]::Match($d, '(?i)<title>([^<]*)').Groups[1].Value
        $code = [regex]::Match($d, 'ERR_[A-Z0-9_]+').Value
        Remove-Item $tp, $dom, $er -Recurse -Force -ErrorAction SilentlyContinue
        return ('len={0} t={1:0.0}s exited={2} title="{3}" {4}' -f $d.Length, $sw.Elapsed.TotalSeconds, $done, $title, $code)
    }

    function Shot([string]$name) {
        Add-Type -AssemblyName System.Windows.Forms, System.Drawing
        $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
        $bmp = New-Object System.Drawing.Bitmap($b.Width, $b.Height)
        $g = [System.Drawing.Graphics]::FromImage($bmp); $g.CopyFromScreen(0, 0, 0, 0, $b.Size); $g.Dispose()
        $f = "$out\$name.png"; $bmp.Save($f, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
        $script:shots += $f
    }

    Note ('direct (no proxy) youtube in chrome: ' + (Test-Page 'https://www.youtube.com/' '' 30))

    $best = ''
    Run-Mode 'search' @{ Mode = 'full'; ResultFile = "$work\best_proxy.txt"; CacheFile = "$work\last_good.txt"; Target = 'https://www.youtube.com/'; Browser = $chrome; WantCountry = ''; TestSite = 'YOUTUBE'; Exclude = 'IR,CN,KP' } 1200
    if (Test-Path "$work\best_proxy.txt") { $best = [string]@(Get-Content "$work\best_proxy.txt")[0] }
    Note ('best: ' + $best)
    Note ('candidates: ' + (@(Get-Content "$work\candidates.txt" -ErrorAction SilentlyContinue) -join ' '))
    Note ('xray.exe: ' + (Test-Path "$work\xray\xray.exe"))

    if ($best) {
        Run-Mode 'connect' @{ Mode = 'connect'; Proxy = $best; ResultFile = "$work\connect.txt" } 120
        $px = [string]@(Get-Content "$work\connect.txt" -ErrorAction SilentlyContinue)[0]
        $tpx = [string]@(Get-Content "$work\connect_test.txt" -ErrorAction SilentlyContinue)[0]
        Note ("connect: browser=$px check=$tpx")
        Note ('xray processes: ' + (@(Get-CimInstance Win32_Process -Filter "Name='xray.exe'" | ForEach-Object { $_.CommandLine }) -join ' ;; '))
        if ($px) {
            Run-Mode 'info' @{ Mode = 'info'; Proxy = $tpx; Exclude = 'IR,CN,KP'; Source = $best; TestSite = 'YOUTUBE' } 200
            Note ('proxy_info: ' + (@(Get-Content "$work\proxy_info.txt" -ErrorAction SilentlyContinue) -join ' '))
            foreach ($u in @('https://www.youtube.com/', 'https://www.google.com/', 'https://en.wikipedia.org/wiki/Iran', 'https://arena.ai/', 'https://www.instagram.com/')) {
                Note ('session chrome ' + $u + ' -> ' + (Test-Page $u $px 45))
            }
            # exactly the command line of the window, with a visible browser
            $dir = "$work\ChromeProfileV2"
            New-Item -ItemType Directory -Force -Path $dir | Out-Null
            $a = '--proxy-server="' + $px + '" --user-data-dir="' + $dir + '" --no-first-run --disable-quic --force-webrtc-ip-handling-policy=disable_non_proxied_udp --new-window "https://www.youtube.com/"'
            $null = [System.Diagnostics.Process]::Start($chrome, $a)
            Start-Sleep -Seconds 20; Shot 'browser20'
            Start-Sleep -Seconds 25; Shot 'browser45'
            Get-CimInstance Win32_Process -Filter "Name='chrome.exe'" | Where-Object { $_.CommandLine -like '*ArenaProxyChrome*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
        }
        Run-Mode 'stopv2' @{ Mode = 'stopv2' } 60
    }

    # a server whose connections freeze after ~14 KB (graylisted address)
    Note '===== frozen-server simulation'
    $link = ''
    foreach ($l in @(Get-Content "$out\search.gui.log.list" -Encoding UTF8)) { $f = $l -split "`t"; if ($f.Count -ge 8 -and $f[7] -match '^vless://[^@]+@(\d+\.\d+\.\d+\.\d+):(\d+)\?') { $link = $f[7]; $ip = $matches[1]; $pt = [int]$matches[2]; break } }
    if ($link) {
        Add-Content -Path "$env:SystemRoot\System32\drivers\etc\hosts" -Value "`r`n127.0.0.1 frozen.test" -Encoding ASCII
        $rp = Start-Process -FilePath "$PSHOME\powershell.exe" -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$ws\.ci\throttle.ps1`" -Port 40443 -Target $ip -TargetPort $pt -Limit 14000" -PassThru -NoNewWindow
        Start-Sleep -Seconds 5
        $app2 = Join-Path $out 'app2'
        New-Item -ItemType Directory -Force -Path $app2 | Out-Null
        Copy-Item "$ws\Arena-Chrome-Proxy.bat" $app2
        $frozen = $link -replace '@[^:/?]+:\d+', '@frozen.test:40443'
        Set-Content -Path "$app2\Arena-My-Configs.txt" -Value $frozen -Encoding ASCII
        $env:ARENA_SELF = "$app2\Arena-Chrome-Proxy.bat"
        Run-Mode 'fz-quick' @{ Mode = 'quick'; ResultFile = "$work\fz_best.txt"; CacheFile = "$work\fz_cache.txt"; Browser = $chrome; TestSite = 'YOUTUBE'; Exclude = 'IR,CN,KP'; SaveFile2 = "$app2\Arena-Saved-Proxies.txt" } 300
        $fzBest = [string]@(Get-Content "$work\fz_best.txt" -ErrorAction SilentlyContinue)[0]
        Note ('frozen server chosen: ' + $fzBest)
        if ($fzBest) {
            Run-Mode 'fz-connect' @{ Mode = 'connect'; Proxy = $fzBest; ResultFile = "$work\connect.txt"; SaveFile2 = "$app2\Arena-Saved-Proxies.txt" } 120
            $px = [string]@(Get-Content "$work\connect.txt" -ErrorAction SilentlyContinue)[0]
            $tpx = [string]@(Get-Content "$work\connect_test.txt" -ErrorAction SilentlyContinue)[0]
            Run-Mode 'fz-info' @{ Mode = 'info'; Proxy = $tpx; Exclude = 'IR,CN,KP'; Source = $fzBest; TestSite = 'YOUTUBE' } 200
            Note ('frozen session chrome youtube -> ' + (Test-Page 'https://www.youtube.com/' $px 45))
            Run-Mode 'fz-stop' @{ Mode = 'stopv2' } 60
        }
        $env:ARENA_SELF = "$app\Arena-Chrome-Proxy.bat"
        try { $rp.Kill() } catch {}
    } else { Note 'no plain vless server for the simulation' }

    # every server the search called working, measured more carefully
    Note '===== analysis of the working servers'
    $an = "$out\analysis.txt"
    $p = Start-Process -FilePath "$PSHOME\powershell.exe" -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$ws\.ci\analyze.ps1`" -Lib `"$lib`" -Work `"$work`" -Curl `"$curl`" -Save `"$app\Arena-Saved-Proxies.txt`" -ChromeExe `"$chrome`" -List `"$out\search.gui.log.list`" -Report `"$an`"" -PassThru -NoNewWindow
    $null = $p.Handle
    if (-not $p.WaitForExit(900000)) { Note 'TIMEOUT analysis'; try { $p.Kill() } catch {} }
    foreach ($l in @(Get-Content $an -Encoding UTF8 -ErrorAction SilentlyContinue)) { Note $l }
} catch { Note ('DRIVER ERROR: ' + $_ + ' ' + $_.ScriptStackTrace) }
finally {
    Get-Process xray -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    $lines = @()
    foreach ($f in $shots) { try { $lines += ((Split-Path $f -Leaf) + '=' + (Send-Blob $f)) } catch {} }
    $lines += ('log.txt=' + (Send-Blob $log))
    Write-Host ('::notice title=e2e::' + ($lines -join ' '))
}
