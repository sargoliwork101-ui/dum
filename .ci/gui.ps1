# Temporary: dot-sourced inside Start-Gui just before Application.Run - quick
# connect with slow saved servers, Stop while a faster one is searched.
function script:Rep($s) { Add-Content $env:GUI_REPORT ([string]$s) -Encoding UTF8 }
function script:Ck([string]$name, [bool]$ok, [string]$extra) {
    if ($ok) { Rep ('PASS ' + $name + '  ' + $extra) } else { Rep ('FAIL ' + $name + '  ' + $extra) }
}
function script:Show-Ask([string]$text, [string]$buttons) { Rep ('  asked: ' + $text); return 'No' }
function script:Show-Note([string]$text) { Rep ('  note: ' + $text) }
$script:Said = New-Object System.Collections.ArrayList
function script:Pump([double]$sec, [scriptblock]$until) {
    $clock = [Diagnostics.Stopwatch]::StartNew()
    while ($clock.Elapsed.TotalSeconds -lt $sec) {
        [System.Windows.Forms.Application]::DoEvents()
        $st = $script:LblStatus.Text
        if ($st -and ($script:Said.Count -eq 0 -or $script:Said[$script:Said.Count - 1] -ne $st)) { [void]$script:Said.Add($st) }
        if ($until -and (& $until)) { return $true }
        Start-Sleep -Milliseconds 50
    }
    return $false
}
function script:Shot([string]$name) {
    $script:Frm.TopMost = $true; $script:Frm.Activate(); [void](Pump 0.7 $null)
    $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
    $bmp = New-Object System.Drawing.Bitmap($b.Width, $b.Height)
    $g = [System.Drawing.Graphics]::FromImage($bmp); $g.CopyFromScreen(0, 0, 0, 0, $b.Size); $g.Dispose()
    $bmp.Save((Join-Path $env:GUI_SHOTS ($name + '.png')), [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
    $script:Frm.TopMost = $false
}
function script:Press { $script:PowerAt = [datetime]::MinValue; $script:BtnPower.PerformClick() }
function script:Wait-Search {
    $w = [Diagnostics.Stopwatch]::StartNew()
    [void](Pump 420 { -not $script:SearchJob }); $a = [int]$w.Elapsed.TotalSeconds
    [void](Pump 3 $null); [void](Pump 200 { $script:Connected }); $b = [int]$w.Elapsed.TotalSeconds
    [void](Pump 200 { -not $script:ConnJob }); [void](Pump 4 $null)
    Rep ('  search ended after ' + $a + 's, connected after ' + $b + 's, connection check done after ' + [int]$w.Elapsed.TotalSeconds + 's')
}
function script:Show-Said { Rep ('  statuses: ' + ($script:Said -join ' || ')); $script:Said.Clear() }
function script:Fresh { Copy-Item $env:SLOW_SAVED $SaveFile -Force; Remove-Item $script:CacheFile -Force -ErrorAction SilentlyContinue }
function script:Off { if ($script:Connected) { Press; [void](Pump 15 { -not $script:Connected }); [void](Pump 3 $null) } }

try {
    $script:Frm.Show()
    [void](Pump 4 $null)
    $u = $script:UiText
    $script:Head = $u.StFasterTest.Split('{')[0]

    Rep '===== 1: quick connect, saved servers slow, a fast one in the lists'
    Fresh
    $sw = [Diagnostics.Stopwatch]::StartNew()
    Press
    Ck 'quick connect started' ($script:SearchMode -eq 'quick') $script:SearchMode
    $null = Pump 240 { -not $script:SearchJob -or ($script:LblStatus.Text.StartsWith($script:Head)) }
    Ck 'says it looks for a faster one' ($script:Faster -and $script:LblStatus.Text.StartsWith($script:Head)) $script:LblStatus.Text
    Ck 'Stop says it connects to the best' ($script:Tips.GetToolTip($script:BtnPower) -eq $u.StopBestTip) $script:Tips.GetToolTip($script:BtnPower)
    Shot 'faster'
    Wait-Search
    Ck 'connects to the fast server' ($script:Connected -and $script:Cur.Name -match ':19120') ('name=' + $script:Cur.Name + ' after ' + [int]$sw.Elapsed.TotalSeconds + 's')
    Show-Said
    Shot 'connected'
    Off

    Rep '===== 2: quick connect again, now the fast one is saved'
    $memo = Join-Path $WorkDir 'speeds.txt'
    Rep ('  remembered speeds: ' + @(Get-Content $memo -ErrorAction SilentlyContinue).Count + ', saved V2Ray servers: ' + @(Get-Content $SaveFile | Where-Object { $_ -match '^xray://' }).Count)
    Remove-Item $script:CacheFile -Force -ErrorAction SilentlyContinue
    $sw = [Diagnostics.Stopwatch]::StartNew()
    Press
    Wait-Search
    Ck 'connects to the saved fast server without searching' ($script:Connected -and $script:Cur.Name -match ':19120' -and -not $script:Faster) ('name=' + $script:Cur.Name + ' faster=' + $script:Faster + ' after ' + [int]$sw.Elapsed.TotalSeconds + 's')
    Show-Said
    Off

    Rep '===== 3: Stop while looking for a faster one'
    [IO.File]::WriteAllText("$env:LISTS\big.txt", "`n")
    Fresh
    Press
    $null = Pump 240 { -not $script:SearchJob -or ($script:LblStatus.Text.StartsWith($script:Head)) }
    Ck 'faster phase again' ($script:SearchJob -and $script:Faster) $script:LblStatus.Text
    $sw = [Diagnostics.Stopwatch]::StartNew()
    Press
    Ck 'stop asked' $script:SearchStopped $script:LblStatus.Text
    Wait-Search
    Ck 'stop connects to the best found' ($script:Connected -and $script:Cur.Name -match ':19190') ('name=' + $script:Cur.Name + ' ' + [int]$sw.Elapsed.TotalSeconds + 's after Stop')
    Show-Said
    Show-Page 'results'; [void](Pump 1 $null)
    Shot 'stopped'
    Off
} catch { Rep ('FAIL GUI DRIVER ERROR: ' + $_ + ' ' + $_.ScriptStackTrace) }
Rep '--- window log'
foreach ($l in @($script:RtbLog.Text -split "`n" | Where-Object { $_ -match 'window\]|\[X\]|ERROR|slow|faster|Selected|Stopped' } | Select-Object -First 40)) { Rep ('  ' + $l) }
$global:Error | Select-Object -First 12 | ForEach-Object { Rep ('err line ' + $_.InvocationInfo.ScriptLineNumber + ': ' + (([string]$_) -replace '\s+', ' ')) }
Get-CimInstance Win32_Process | Where-Object { $_.Name -eq 'chrome.exe' -and $_.CommandLine -like '*ArenaProxyChrome*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Stop-XraySession
[Environment]::Exit(0)
