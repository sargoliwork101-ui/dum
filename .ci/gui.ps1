# Temporary: dot-sourced inside Start-Gui just before Application.Run - presses
# the round button (quick connect) on the real network and watches the browser.
function script:Show-Ask([string]$text, [string]$buttons) { Add-Content $env:GUI_REPORT ('ASK: ' + $text) -Encoding UTF8; return 'Yes' }
function script:Show-Note([string]$text) { Add-Content $env:GUI_REPORT ('NOTE: ' + $text) -Encoding UTF8 }
function script:Note($s) { Add-Content $env:GUI_REPORT ([string]$s) -Encoding UTF8 }
function script:Pump([double]$sec, [scriptblock]$until) {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($sw.Elapsed.TotalSeconds -lt $sec) {
        [System.Windows.Forms.Application]::DoEvents()
        if ($until -and (& $until)) { return $true }
        Start-Sleep -Milliseconds 50
    }
    return $false
}
function script:Shot([string]$name) {
    $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
    $bmp = New-Object System.Drawing.Bitmap($b.Width, $b.Height)
    $g = [System.Drawing.Graphics]::FromImage($bmp); $g.CopyFromScreen(0, 0, 0, 0, $b.Size); $g.Dispose()
    $bmp.Save((Join-Path $env:GUI_SHOTS ($name + '.png')), [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
}
function script:ArenaChrome { @(Get-CimInstance Win32_Process -Filter "Name='chrome.exe'" | Where-Object { $_.CommandLine -like '*ArenaProxyChrome*' -and $_.CommandLine -notlike '*TestProfile_*' -and $_.CommandLine -notlike '*--type=*' }) }

try {
    $script:Frm.Show()
    [void](Pump 4 $null)
    Note ('browser setting: ' + $script:Cfg.BROWSER + ' -> ' + (Get-UiBrowser).Path)
    $t = [Diagnostics.Stopwatch]::StartNew()
    $script:BtnPower.PerformClick()
    $got = Pump 900 { $script:Connected }
    Note ('connected: ' + $got + ' after ' + [int]$t.Elapsed.TotalSeconds + 's')
    Note ('status: ' + $script:LblStatus.Text + ' | ' + $script:LblConn.Text + ' | ' + $script:LblInfo.Text)
    if ($got) {
        Note ('connection: ' + ($script:Cur.Proxy) + ' ' + $script:Cur.Name)
        [void](Pump 35 $null)
        foreach ($p in ArenaChrome) { Note ('browser: ' + $p.CommandLine) }
        Note ('xray: ' + (@(Get-CimInstance Win32_Process -Filter "Name='xray.exe'").Count))
        $log = Join-Path $WorkDir 'xray_session.log'
        Note ('xray_session.log: exists=' + (Test-Path $log))
        foreach ($l in @(Get-Content $log -ErrorAction SilentlyContinue | Select-Object -Last 5)) { Note ('  ' + $l) }
        Shot 'gui-connected'
        $script:Frm.WindowState = 'Minimized'
        [void](Pump 3 $null)
        Shot 'gui-browser'
        $script:Frm.WindowState = 'Normal'; $script:Frm.Activate()
        [void](Pump 2 $null)
        Shot 'gui-window'
        $script:PowerAt = [datetime]::MinValue
        $script:BtnPower.PerformClick()
        [void](Pump 20 { -not $script:Connected })
        [void](Pump 6 $null)
        Note ('after disconnect: browser processes=' + @(ArenaChrome).Count + ' xray=' + @(Get-CimInstance Win32_Process -Filter "Name='xray.exe'").Count)
    } else { Shot 'gui-failed' }
    Note '--- window log'
    foreach ($l in @($script:RtbLog.Text -split "`n" | Select-Object -Last 90)) { Note ('  ' + $l) }
} catch { Note ('GUI DRIVER ERROR: ' + $_ + ' ' + $_.ScriptStackTrace) }
$global:Error | Select-Object -First 10 | ForEach-Object { Note ('err line ' + $_.InvocationInfo.ScriptLineNumber + ': ' + (([string]$_) -replace '\s+', ' ')) }
[Environment]::Exit(0)
