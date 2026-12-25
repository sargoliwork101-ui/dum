# Temporary: old (v8.4) and new (v8.6) engine on local servers of known speed,
# then the window (browser reopen, tunnel restore) and the Defender check.
. "$env:GITHUB_WORKSPACE\.ci\common.ps1"
try {
    $up = "$out\up"; New-Item -ItemType Directory -Force -Path $up | Out-Null
    Copy-Item "$work\xray\xray.exe" "$up\xray.exe"
    $uuid = '11111111-2222-3333-4444-555555555555'
    [IO.File]::WriteAllText("$up\up.json", ('{"log":{"loglevel":"warning"},"inbounds":[{"listen":"127.0.0.1","port":19001,"protocol":"vmess","settings":{"clients":[{"id":"' + $uuid + '"}]}}],"outbounds":[{"protocol":"freedom"}]}'))
    $null = Start-Process -FilePath "$up\xray.exe" -ArgumentList "run -c `"$up\up.json`"" -PassThru -WindowStyle Hidden -RedirectStandardOutput "$up\up.out.txt" -RedirectStandardError "$up\up.err.txt"
    $null = Start-Process -FilePath $ps -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$ws\.ci\relay.ps1`"" -PassThru -WindowStyle Hidden -RedirectStandardOutput "$up\relay.out.txt" -RedirectStandardError "$up\relay.err.txt"
    $names = @(1..60 | ForEach-Object { 's{0:d2}.test' -f $_ }) + @('f1.test', 'l1.test')
    Add-Content -Path "$env:SystemRoot\System32\drivers\etc\hosts" -Value ("`r`n" + (@($names | ForEach-Object { '127.0.0.1 ' + $_ }) -join "`r`n")) -Encoding ASCII
    Start-Sleep -Seconds 8
    Note ('relay: ' + ((Get-Content "$up\relay.out.txt", "$up\relay.err.txt" -ErrorAction SilentlyContinue) -join ' / '))

    function New-Link([string]$name, [int]$port) {
        $j = '{"v":"2","ps":"' + $name + '","add":"' + $name + '.test","port":"' + $port + '","id":"' + $uuid + '","aid":"0","scy":"auto","net":"tcp","type":"none","host":"","path":"","tls":""}'
        return ('vmess://' + [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes($j)))
    }
    function Slow([int]$from, [int]$to, [int]$port) { return @($from..$to | ForEach-Object { New-Link ('s{0:d2}' -f $_) $port }) }
    $lists = "$out\lists"; New-Item -ItemType Directory -Force -Path $lists | Out-Null
    function Set-Lists([array]$iran, [array]$big) {
        [IO.File]::WriteAllText("$lists\iran.txt", ((@($iran) -join "`n") + "`n"))
        [IO.File]::WriteAllText("$lists\big.txt", ((@($big) -join "`n") + "`n"))
    }
    function Url($f) { return ('file:///' + ($lists + '\' + $f).Replace('\', '/')) }
    $v2 = "`$V2Sources = @(`r`n    @{ Tier = 1; Url = '" + (Url 'iran.txt') + "' },`r`n    @{ Tier = 2; Url = '" + (Url 'big.txt') + "' }`r`n)"
    function Save-Engine([string]$engine, [string]$file) {
        $mv = [regex]::Match($engine, '(?s)\$V2Sources = @\(\r?\n.*?\r?\n\)')
        Ck ('lists can be replaced in ' + (Split-Path $file -Leaf)) ($mv.Success -and $mv.Value.Contains('mahsanet')) ''
        [IO.File]::WriteAllText($file, $engine.Replace($mv.Value, $v2))
    }
    Save-Engine $newEngine "$work\new_local.ps1"
    Save-Engine $oldEngine "$work\old_local.ps1"
    $off = 'http,socks5'
    $names = @{ 19170 = '70 KB/s'; 19190 = '90 KB/s'; 19140 = '400 KB/s (quick answer)'; 19120 = '2 MB/s (slow answer)' }
    function Show($r) { return ('picked ' + $names[$r.Port] + ' after ' + $r.Secs + ' s') }

    Note '===== 1: the first batch is all slow, a fast server comes in the second'
    Set-Lists (Slow 1 30 19190) (@(New-Link 'f1' 19120) + (Slow 31 33 19190))
    Reset-State ''
    $o = Run-Engine 'batch-old' "$work\old_local.ps1" 'full' $off
    Reset-State ''
    $n = Run-Engine 'batch-new' "$work\new_local.ps1" 'full' $off
    Note ('RESULT 1  old: ' + (Show $o) + '   new: ' + (Show $n))
    Ck 'new finds the fast server of the second batch' ($n.Code -eq 0 -and $n.Port -eq 19120) (Show $n)

    Note '===== 2: two good servers, the quicker-answering one is the slower one'
    Set-Lists (@((New-Link 'l1' 19140), (New-Link 'f1' 19120)) + (Slow 1 3 19190)) @()
    Reset-State ''
    $o = Run-Engine 'two-old' "$work\old_local.ps1" 'full' $off
    Reset-State ''
    $n = Run-Engine 'two-new' "$work\new_local.ps1" 'full' $off
    Reset-State ''
    $t = Run-Engine 'two-top100' "$work\new_local.ps1" 'top100' $off
    Note ('RESULT 2  old: ' + (Show $o) + '   new: ' + (Show $n) + '   new scan: ' + (Show $t))
    Ck 'new picks the faster of the two' ($n.Code -eq 0 -and $n.Port -eq 19120) (Show $n)
    Ck 'the scan suggests the faster of the two' ($t.Code -eq 0 -and $t.Port -eq 19120) (Show $t)

    Note '===== 3: only slow servers anywhere'
    Set-Lists (Slow 1 30 19170) (Slow 31 35 19190)
    Reset-State ''
    $n = Run-Engine 'slow-new' "$work\new_local.ps1" 'full' $off
    Note ('RESULT 3  new: ' + (Show $n))
    Ck 'only slow ones: still connects, to the faster of them' ($n.Code -eq 0 -and $n.Port -eq 19190) (Show $n)

    Note '===== 4: quick connect, every saved server is slow'
    Set-Lists (Slow 1 5 19190) @()
    Reset-State ''
    $s = Run-Engine 'prepare' "$work\new_local.ps1" 'top100' $off
    Copy-Item $saved "$out\saved-slow.txt" -Force
    Note ('saved for quick connect: ' + @(Get-Content "$out\saved-slow.txt" | Where-Object { $_ -match '^xray://' }).Count)
    Set-Lists (Slow 1 5 19190) @(New-Link 'f1' 19120)
    Reset-State "$out\saved-slow.txt"
    $o = Run-Engine 'quick-old' "$work\old_local.ps1" 'quick' $off
    Reset-State "$out\saved-slow.txt"
    $n = Run-Engine 'quick-new' "$work\new_local.ps1" 'quick' $off
    Note ('RESULT 4  old: ' + (Show $o) + '   new: ' + (Show $n))
    Ck 'quick connect looks past slow saved servers' ($n.Code -eq 0 -and $n.Port -eq 19120) (Show $n)
    Reset-State "$out\saved-slow.txt"
    Set-Lists (Slow 1 5 19190) @()
    $n = Run-Engine 'quick-nothing-faster' "$work\new_local.ps1" 'quick' $off
    Ck 'quick connect with nothing faster: uses a saved one' ($n.Code -eq 0 -and $n.Port -eq 19190) (Show $n)

    Note '===== the window'
    $guiFile = "$work\finder_gui.ps1"
    $runLine = '    [System.Windows.Forms.Application]::Run($script:Frm)'
    $guiEngine = [IO.File]::ReadAllText("$work\new_local.ps1")
    Ck 'GUI hook point' $guiEngine.Contains($runLine) ''
    [IO.File]::WriteAllText($guiFile, $guiEngine.Replace($runLine, "    . `$env:GUI_DRIVER`r`n$runLine"))
    Set-Lists (Slow 1 31 19190) @(New-Link 'f1' 19120)
    Reset-State "$out\saved-slow.txt"
    Set-Content "$work\settings.txt" @('LOCSPOOF=0', 'LOCSCOPE=BROWSER', 'TESTSITE=YOUTUBE', 'EXCL=OFF', 'WANTCC=ANY', 'SCANOFF=http,socks5', 'SCANCLASSIC=') -Encoding ASCII
    $env:GUI_DRIVER = "$ws\.ci\gui.ps1"; $env:GUI_REPORT = "$out\gui.txt"; $env:GUI_SHOTS = "$out"
    $env:SLOW_SAVED = "$out\saved-slow.txt"; $env:LISTS = $lists
    $env:ARENA_P_CHROME = $chrome
    # the image excludes the whole drives C:\ and D:\ - without that the window
    # must offer its exclusion (the ask is recorded by gui.ps1 as 'asked: ...')
    Note ('defender exclusions here: ' + (@(Get-MpPreference -ErrorAction SilentlyContinue).ExclusionPath -join ' | '))
    try { Remove-MpPreference -ExclusionPath 'C:\', 'D:\' -ErrorAction SilentlyContinue } catch {}
    $left = @((Get-MpPreference -ErrorAction SilentlyContinue).ExclusionPath | Where-Object { $_ -in @('C:\', 'D:\') })
    Ck 'image drive exclusions removed' ($left.Count -eq 0) (($left -join ' | '))
    $p = Start-Process -FilePath $ps -ArgumentList "-NoProfile -ExecutionPolicy Bypass -STA -File `"$guiFile`" -Mode gui -WorkDir `"$work`" -CurlPath `"$curl`" -SaveFile `"$saved`" -GuiLog `"$work\gui\window.log`"" -PassThru -NoNewWindow -RedirectStandardOutput "$out\gui.out.txt" -RedirectStandardError "$out\gui.err.txt"
    $null = $p.Handle
    if (-not $p.WaitForExit(900000)) { Note 'TIMEOUT gui'; try { $p.Kill() } catch {} }
    foreach ($l in @(Get-Content "$out\gui.txt" -Encoding UTF8 -ErrorAction SilentlyContinue)) { Note $l; if ($l -like 'FAIL*') { $script:Fails++ } }
    Ck 'the window offers to add the Defender exclusion' (@(Get-Content "$out\gui.txt" -Encoding UTF8 -ErrorAction SilentlyContinue | Where-Object { $_ -like '*asked:*xray.exe*' }).Count -gt 0) ''
    $tpid = 0
    if (Test-Path "$work\xray_session.pid") { try { $tpid = [int](@(Get-Content "$work\xray_session.pid")[0]) } catch {} }
    Ck 'the window stops the tunnel when it closes' (-not ($tpid -gt 0 -and (Get-Process -Id $tpid -ErrorAction SilentlyContinue))) ('pid=' + $tpid)
    Note ('--- gui stderr: ' + ((Get-Content "$out\gui.err.txt" -ErrorAction SilentlyContinue | Select-Object -First 20) -join ' / '))
    if (Test-Path "$work\gui_error.txt") { Note (Get-Content "$work\gui_error.txt" -Raw) }

    Note '===== defender (v8.6)'
    $engDef = "$out\engine_defender.ps1"
    [IO.File]::WriteAllText($engDef, $newEngine)
    $d1 = (& $ps -NoProfile -ExecutionPolicy Bypass -File $engDef -Mode defender -WorkDir $work 2>&1) -join ' / '
    Note ('    ' + ([string]$d1).Trim())
    Ck 'defender report says whether Windows is watching' ($d1 -match 'defender: on=(yes|no)') ''
    Ck 'defender report says whether the exclusion is in' ($d1 -match 'defender: excluded=(yes|no)') ''
    Ck 'defender report lists the paths' ($d1 -match 'defender: paths=[1-9]\d*') ''
    $d2 = (& $ps -NoProfile -ExecutionPolicy Bypass -File $engDef -Mode defender -DefAdd -WorkDir $work 2>&1) -join ' / '
    Note ('    ' + ([string]$d2).Trim())
    Ck 'defender add attempt gives a result' ($d2 -match 'defender: add=(ok|no)') ''
} catch { Note ('DRIVER ERROR: ' + $_ + ' ' + $_.ScriptStackTrace); $script:Fails++ }
finally {
    Note ('===== total failures: ' + $script:Fails)
    Get-Process xray -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    Get-CimInstance Win32_Process | Where-Object { ($_.Name -eq 'chrome.exe' -and $_.CommandLine -like '*ArenaProxyChrome*') -or $_.CommandLine -like '*relay.ps1*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
    Send-Results
    if ($script:Fails) { exit 1 }
}
