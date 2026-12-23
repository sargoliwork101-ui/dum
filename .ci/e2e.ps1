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
    $appOld = Join-Path $out 'app-old'; New-Item -ItemType Directory -Force -Path $appOld | Out-Null
    & cmd /c "git -C `"$ws`" show b21f69f:Arena-Chrome-Proxy.bat > `"$appOld\Arena-Chrome-Proxy.bat`""
    $to = [IO.File]::ReadAllText("$appOld\Arena-Chrome-Proxy.bat")
    $engineOld = $to.Substring($to.IndexOf($m) + $m.Length)
    $dbgOld = "$work\finder_old.ps1"; [IO.File]::WriteAllText($dbgOld, $engineOld)
    $libOld = "$work\finder_old_lib.ps1"
    [IO.File]::WriteAllText($libOld, $engineOld.Substring(0, $engineOld.IndexOf('# ---------------- Main ----------------')))
    $script:EngineFile = $dbg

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
& '$($script:EngineFile)' @p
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
        if ($px) {
            $ffr = "$out\firefox.txt"
            $p = Start-Process -FilePath "$PSHOME\powershell.exe" -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$ws\.ci\firefox.ps1`" -OldEngine `"$dbgOld`" -NewEngine `"$dbg`" -Work `"$work`" -ProxyUrl `"$px`" -Out `"$out`" -Report `"$ffr`"" -PassThru -NoNewWindow
            $null = $p.Handle
            if (-not $p.WaitForExit(400000)) { Note 'TIMEOUT firefox'; try { $p.Kill() } catch {} }
            Note '===== firefox profile'
            foreach ($l in @(Get-Content $ffr -Encoding UTF8 -ErrorAction SilentlyContinue)) { Note $l }
            foreach ($f in Get-ChildItem "$out\ff-*.png" -ErrorAction SilentlyContinue) { $script:shots += $f.FullName }
        }
        Run-Mode 'stopv2' @{ Mode = 'stopv2' } 60
    }

    # a server whose connections stop after ~40 KB (a throttled, "graylisted" address)
    Note '===== throttled-server simulation: old code against new code'
    $link = ''
    foreach ($l in @(Get-Content "$out\search.gui.log.list" -Encoding UTF8)) { $f = $l -split "`t"; if ($f.Count -ge 8 -and $f[7] -match '^vless://[^@]+@(\d+\.\d+\.\d+\.\d+):(\d+)\?') { $link = $f[7]; $ip = $matches[1]; $pt = [int]$matches[2]; break } }
    if ($link) {
        Add-Content -Path "$env:SystemRoot\System32\drivers\etc\hosts" -Value "`r`n127.0.0.1 frozen.test" -Encoding ASCII
        $rp = Start-Process -FilePath "$PSHOME\powershell.exe" -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$ws\.ci\throttle.ps1`" -Port 40443 -Target $ip -TargetPort $pt -Limit 40000" -PassThru -NoNewWindow
        $sw = [Diagnostics.Stopwatch]::StartNew()
        while ($sw.Elapsed.TotalSeconds -lt 60) { try { $tc = New-Object Net.Sockets.TcpClient; $tc.Connect('127.0.0.1', 40443); $tc.Close(); break } catch { Start-Sleep -Seconds 1 } }
        Note ('relay listening after ' + [int]$sw.Elapsed.TotalSeconds + 's')
        $frozen = $link -replace '@[^:/?]+:\d+', '@frozen.test:40443'
        foreach ($v in @(@('old', $dbgOld, $appOld), @('new', $dbg, (Join-Path $out 'app-new')))) {
            $tag = $v[0]; $script:EngineFile = $v[1]; $dir = $v[2]
            New-Item -ItemType Directory -Force -Path $dir | Out-Null
            if (-not (Test-Path "$dir\Arena-Chrome-Proxy.bat")) { Copy-Item "$ws\Arena-Chrome-Proxy.bat" $dir }
            Set-Content -Path "$dir\Arena-My-Configs.txt" -Value $frozen -Encoding ASCII
            Remove-Item "$dir\Arena-Saved-Proxies.txt" -Force -ErrorAction SilentlyContinue
            $env:ARENA_SELF = "$dir\Arena-Chrome-Proxy.bat"
            Run-Mode "fz-$tag-quick" @{ Mode = 'quick'; ResultFile = "$work\fz_$tag.txt"; CacheFile = "$work\fz_cache_$tag.txt"; Browser = $chrome; TestSite = 'YOUTUBE'; Exclude = 'IR,CN,KP'; SaveFile2 = "$dir\Arena-Saved-Proxies.txt" } 300
            $fzBest = [string]@(Get-Content "$work\fz_$tag.txt" -ErrorAction SilentlyContinue)[0]
            Note ("$tag code, throttled server chosen: " + $fzBest)
            if ($fzBest) { $oldChosen = $fzBest }
        }
        # what each version's connection check says about that server
        foreach ($v in @(@('old', $dbgOld, $appOld), @('new', $dbg, (Join-Path $out 'app-new')))) {
            $tag = $v[0]; $script:EngineFile = $v[1]; $dir = $v[2]
            if (-not $oldChosen) { break }
            $env:ARENA_SELF = "$dir\Arena-Chrome-Proxy.bat"
            Run-Mode "fz-$tag-connect" @{ Mode = 'connect'; Proxy = $oldChosen; ResultFile = "$work\connect.txt"; SaveFile2 = "$dir\Arena-Saved-Proxies.txt" } 120
            $px = [string]@(Get-Content "$work\connect.txt" -ErrorAction SilentlyContinue)[0]
            $tpx = [string]@(Get-Content "$work\connect_test.txt" -ErrorAction SilentlyContinue)[0]
            Run-Mode "fz-$tag-info" @{ Mode = 'info'; Proxy = $tpx; Exclude = 'IR,CN,KP'; Source = $oldChosen; TestSite = 'YOUTUBE' } 200
            if ($tag -eq 'old' -and $px) {
                Note ('throttled session chrome youtube -> ' + (Test-Page 'https://www.youtube.com/' $px 45))
                $vr = "$out\verdict.txt"
                $p = Start-Process -FilePath "$PSHOME\powershell.exe" -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$ws\.ci\verdict.ps1`" -Lib `"$lib`" -Work `"$work`" -Curl `"$curl`" -ChromeExe `"$chrome`" -Proxy `"$px`" -Report `"$vr`"" -PassThru -NoNewWindow
                $null = $p.Handle
                if (-not $p.WaitForExit(120000)) { try { $p.Kill() } catch {} }
                foreach ($l in @(Get-Content $vr -Encoding UTF8 -ErrorAction SilentlyContinue)) { Note $l }
            }
            Run-Mode "fz-$tag-stop" @{ Mode = 'stopv2' } 60
        }
        $script:EngineFile = $dbg
        $env:ARENA_SELF = "$app\Arena-Chrome-Proxy.bat"
        try { $rp.Kill() } catch {}
    } else { Note 'no plain vless server for the simulation' }

    Note '===== unit checks'
    $ur = "$out\units.txt"
    $edge = [string](Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\msedge.exe' -ErrorAction SilentlyContinue).'(default)'
    $p = Start-Process -FilePath "$PSHOME\powershell.exe" -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$ws\.ci\units.ps1`" -Lib `"$lib`" -OldLib `"$libOld`" -Work `"$work`" -Curl `"$curl`" -ChromeExe `"$chrome`" -EdgeExe `"$edge`" -Report `"$ur`"" -PassThru -NoNewWindow
    $null = $p.Handle
    if (-not $p.WaitForExit(600000)) { Note 'TIMEOUT units'; try { $p.Kill() } catch {} }
    foreach ($l in @(Get-Content $ur -Encoding UTF8 -ErrorAction SilentlyContinue)) { Note $l }

    Note '===== the real launcher opens the window'
    $env:ARENA_SELF = "$app\Arena-Chrome-Proxy.bat"
    Remove-Item "$work\gui_ready.flag", "$work\gui_error.txt" -Force -ErrorAction SilentlyContinue
    $lp = Start-Process -FilePath cmd.exe -ArgumentList "/c `"`"$app\Arena-Chrome-Proxy.bat`" > `"$out\launcher.txt`" 2>&1`"" -PassThru -WindowStyle Minimized
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($sw.Elapsed.TotalSeconds -lt 90 -and -not (Test-Path "$work\gui_ready.flag")) { Start-Sleep -Seconds 1 }
    Note ('window ready: ' + (Test-Path "$work\gui_ready.flag") + ' after ' + [int]$sw.Elapsed.TotalSeconds + 's')
    if (Test-Path "$work\gui_error.txt") { Note (Get-Content "$work\gui_error.txt" -Raw) }
    Start-Sleep -Seconds 6
    Shot 'launcher-window'
    Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -like '*-Mode gui*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
    try { $lp.Kill() } catch {}
    foreach ($l in @(Get-Content "$out\launcher.txt" -ErrorAction SilentlyContinue | Select-Object -Last 8)) { Note ('  launcher: ' + $l) }
    $menu = (& cmd /c "echo Q| `"$app\Arena-Chrome-Proxy.bat`" menu 2>&1") -join ' / '
    Note ('menu mode, Q pressed: exit=' + $LASTEXITCODE + ' shows menu=' + ($menu -match 'QUICK CONNECT') + ' v8.2=' + ($menu -match 'v8\.2'))

    Note '===== the window: quick connect on the real network'
    $guiFile = "$work\finder_gui.ps1"
    $runLine = '    [System.Windows.Forms.Application]::Run($script:Frm)'
    if (-not $engine.Contains($runLine)) { Note 'WARNING: GUI hook point not found' }
    [IO.File]::WriteAllText($guiFile, $engine.Replace($runLine, "    . `$env:GUI_DRIVER`r`n$runLine"))
    $env:GUI_DRIVER = "$ws\.ci\gui.ps1"; $env:GUI_REPORT = "$out\gui.txt"; $env:GUI_SHOTS = "$out"
    $env:ARENA_P_CHROME = $chrome; $env:ARENA_SELF = "$app\Arena-Chrome-Proxy.bat"
    New-Item -ItemType Directory -Force -Path "$work\gui" | Out-Null
    $p = Start-Process -FilePath "$PSHOME\powershell.exe" -ArgumentList "-NoProfile -ExecutionPolicy Bypass -STA -File `"$guiFile`" -Mode gui -WorkDir `"$work`" -CurlPath `"$curl`" -SaveFile `"$app\Arena-Saved-Proxies.txt`" -ForGui -GuiLog `"$work\gui\window.log`"" -PassThru -NoNewWindow
    $null = $p.Handle
    if (-not $p.WaitForExit(1100000)) { Note 'TIMEOUT gui'; try { $p.Kill() } catch {} }
    foreach ($l in @(Get-Content "$out\gui.txt" -Encoding UTF8 -ErrorAction SilentlyContinue)) { Note $l }
    foreach ($f in Get-ChildItem "$out\gui-*.png" -ErrorAction SilentlyContinue) { $script:shots += $f.FullName }
    Get-CimInstance Win32_Process -Filter "Name='chrome.exe'" | Where-Object { $_.CommandLine -like '*ArenaProxyChrome*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
    Get-Process xray -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue

} catch { Note ('DRIVER ERROR: ' + $_ + ' ' + $_.ScriptStackTrace) }
finally {
    Get-Process xray -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    $lines = @()
    foreach ($f in $shots) { try { $lines += ((Split-Path $f -Leaf) + '=' + (Send-Blob $f)) } catch {} }
    $lines += ('log.txt=' + (Send-Blob $log))
    Write-Host ('::notice title=e2e::' + ($lines -join ' '))
}
