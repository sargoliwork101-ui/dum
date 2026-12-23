# Dot-sourced inside Start-Gui just before Application.Run: walks through the window and takes screenshots.
$script:ScriptPath = Join-Path $env:PREVIEW_DIR 'fake_engine.ps1'
function script:Get-ArenaWindows { return @() }
function script:Show-Ask([string]$text, [string]$buttons) { Add-Content $env:PREVIEW_LOG ('ASK: ' + $text); return 'Yes' }
function script:Show-Note([string]$text) { Add-Content $env:PREVIEW_LOG ('NOTE: ' + $text) }
function script:Pump([double]$sec, [scriptblock]$until) {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($sw.Elapsed.TotalSeconds -lt $sec) {
        [System.Windows.Forms.Application]::DoEvents()
        if ($until -and (& $until)) { return $true }
        Start-Sleep -Milliseconds 50
    }
    if ($until) { Add-Content $env:PREVIEW_LOG ('pump timeout: ' + $until) }
    return $false
}
function script:Shot([string]$name) {
    [void](Pump 0.7 $null)
    $r = $script:Frm.Bounds
    $bmp = New-Object System.Drawing.Bitmap($r.Width, $r.Height)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.CopyFromScreen($r.X, $r.Y, 0, 0, $r.Size)
    $g.Dispose()
    $bmp.Save((Join-Path $env:PREVIEW_SHOTS ($name + '.png')), [System.Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
    Add-Content $env:PREVIEW_LOG ('shot ' + $name + ' ' + $r.Width + 'x' + $r.Height)
}
function script:State([string]$what) {
    Add-Content $env:PREVIEW_LOG ($what + ': power=' + $script:PowerState + ' connected=' + $script:Connected + ' search=' + [bool]$script:SearchJob +
        ' anim=' + $script:AnimTimer.Enabled + ' works=' + $script:BtnWorks.Visible + ' disconnectBtn=' + $script:BtnDisconnect.Visible)
}
function script:Press($button) { [void](Pump 1.2 $null); $button.PerformClick() }
function script:Invoke-Preview {
    $go = Join-Path $env:PREVIEW_DIR 'go'
    if ($env:PREVIEW_SHORT -eq 'restore') {
        [void](Pump 4 $null)
        Shot 'r-reopened'
        State ('reopened while connected [' + $script:LblConn.Text + ']')
        return
    }
    if ($env:PREVIEW_SHORT) {
        Set-Content $go 1
        $script:BtnScan.PerformClick()
        [void](Pump 20 { -not $script:SearchJob })
        $script:BtnConnect.PerformClick()
        [void](Pump 30 { $script:Connected -and -not $script:ConnJob })
        [void](Pump 6 $null)
        Shot 'p-scaled-connected'
        Show-Page 'settings'; Shot 'q-scaled-settings'
        Add-Content $env:PREVIEW_LOG ('scaled window errors: ' + (@($script:RtbLog.Text -split "`n" | Where-Object { $_ -match '\[window\]' }) -join ' / '))
        return
    }
    Shot 'a-start'
    State 'start'
    $script:BtnScan.PerformClick()
    [void](Pump 20 { $script:Grid.Rows.Count -ge 6 -and $script:LblStatus.Text -match '60' })
    Shot 'b-searching'
    State 'searching'
    Set-Content $go 1
    [void](Pump 20 { -not $script:SearchJob })
    Shot 'c-results'
    State 'results'
    Add-Content $env:PREVIEW_LOG ('focus at start/after results: ' + $script:Frm.ActiveControl.GetType().Name)
    [System.Windows.Forms.Clipboard]::SetText('-')
    $script:Grid.CurrentCell = $script:Grid.Rows[1].Cells[4]
    $keyDown = [System.Windows.Forms.Control].GetMethod('OnKeyDown', [System.Reflection.BindingFlags]'Instance, NonPublic')
    $press = New-Object System.Windows.Forms.KeyEventArgs([System.Windows.Forms.Keys]'Control, C')
    $argv = New-Object object[] 1
    $argv[0] = $press.PSObject.BaseObject
    $errorsBefore = $global:Error.Count
    [void]$keyDown.Invoke($script:Grid, $argv)
    Add-Content $env:PREVIEW_LOG ('copy handler: handled=' + $press.Handled + ' control=' + $press.Control + ' key=' + $press.KeyCode + ' row=' + $script:Grid.CurrentRow.Index + ' new errors=' + ($global:Error.Count - $errorsBefore))
    for ($k = 0; $k -lt [Math]::Min(3, $global:Error.Count - $errorsBefore); $k++) { Add-Content $env:PREVIEW_LOG ('  error: ' + $global:Error[$k]) }
    $probe = @(foreach ($cell in $script:Grid.CurrentRow.Cells) { $v = [string]$cell.Value; if ($v) { $v } })
    Add-Content $env:PREVIEW_LOG ('probe: values=' + $probe.Count + ' apartment=' + [System.Threading.Thread]::CurrentThread.ApartmentState)
    try { [System.Windows.Forms.Clipboard]::SetText(($probe -join "`t") -replace '[\u202A\u202C]', ''); Add-Content $env:PREVIEW_LOG 'probe: SetText ok' } catch { Add-Content $env:PREVIEW_LOG ('probe: SetText failed: ' + $_) }
    Add-Content $env:PREVIEW_LOG ('probe: read back ' + [System.Windows.Forms.Clipboard]::GetText().Length + ' chars')
    [System.Windows.Forms.Clipboard]::SetText('-')
    $press = New-Object System.Windows.Forms.KeyEventArgs([System.Windows.Forms.Keys]'Control, C')
    $argv[0] = $press.PSObject.BaseObject
    [void]$keyDown.Invoke($script:Grid, $argv)
    Add-Content $env:PREVIEW_LOG ('main button has the focus: ' + ($script:Frm.ActiveControl -eq $script:BtnPower))
    [void](Pump 0.5 $null)
    $clip = [System.Windows.Forms.Clipboard]::GetText()
    Add-Content $env:PREVIEW_LOG ('copied row: ' + ($clip -replace "`t", ' | ') + '  (direction marks: ' + [regex]::Matches($clip, '[\u202A\u202C]').Count + ')')
    $script:BtnConnect.PerformClick()
    [void](Pump 30 { $script:Connected -and -not $script:ConnJob })
    [void](Pump 25 $null)
    Shot 'd-connected'
    State 'connected'
    Show-Page 'saved'; Shot 'e-saved'
    $script:NavButtons[2].PerformClick(); Shot 'f-mine'
    State ('page after tab click: ' + $script:Page)
    Show-Page 'settings'; Shot 'g-settings'
    Show-Page 'log'; Shot 'h-log'
    Show-Page 'results'
    $script:LblBanner.Visible = $true
    $old = $script:Frm.Size
    $script:Frm.Size = $script:Frm.MinimumSize
    Shot 'i-minimum'
    $script:LblBanner.Visible = $false
    $script:Frm.WindowState = 'Maximized'
    Shot 'j-maximized'
    $script:Frm.WindowState = 'Normal'
    $script:Frm.Size = $old

    # a scan while connected: the round button stops, disconnect gets its own button
    Remove-Item $go -Force
    $script:BtnScan.PerformClick()
    [void](Pump 20 { $script:LblStatus.Text -match '60' })
    Shot 'k-connected-searching'
    State 'connected+searching'
    Set-Content $go 1
    [void](Pump 20 { -not $script:SearchJob })

    # round button: disconnect, quick connect, disconnect, search, stop
    Press $script:BtnPower
    [void](Pump 1 $null)
    Shot 'l-disconnected'
    State ('after disconnect [' + $script:LblConn.Text.Length + ' chars]')
    Press $script:BtnPower
    [void](Pump 30 { $script:Connected -and -not $script:ConnJob })
    State 'quick connect from the round button'
    Press $script:BtnPower
    State 'disconnect again'
    Remove-Item $go -Force
    Press $script:BtnPower
    $script:BtnPower.PerformClick()   # a double click must be ignored
    [void](Pump 4 $null)
    State 'quick search started with a double click'
    Press $script:BtnPower
    [void](Pump 20 { -not $script:SearchJob })
    Shot 'm-stopped'
    State 'after stop'
    # cost of the custom drawing (the spinner repaints 25 times a second)
    $bmp = New-Object System.Drawing.Bitmap(400, 200); $gfx = [System.Drawing.Graphics]::FromImage($bmp)
    foreach ($i in 0..59) { [void]$script:History.Add([double](500000 + 9000 * $i)) }
    foreach ($item in @(@('Show-PowerButton', 146, 156), @('Show-MeterCard', 290, 156), @('Show-ProgressLine', 960, 4))) {
        $script:PrgView = @{ On = $true; Marquee = $true; Value = 0; Max = 100 }
        $rect = New-Object System.Drawing.Rectangle(0, 0, $item[1], $item[2])
        $sw = [Diagnostics.Stopwatch]::StartNew()
        for ($i = 0; $i -lt 200; $i++) { & $item[0] $gfx $rect }
        Add-Content $env:PREVIEW_LOG ($item[0] + ': ' + [Math]::Round($sw.Elapsed.TotalMilliseconds / 200, 2) + ' ms')
    }
    $gfx.Dispose(); $bmp.Dispose()
    Add-Content $env:PREVIEW_LOG ('rows after stop: ' + $script:Grid.Rows.Count + ' saved tab: ' + $script:NavSaved.Text.Length)
    Add-Content $env:PREVIEW_LOG ('window errors: ' + (@($script:RtbLog.Text -split "`n" | Where-Object { $_ -match '\[window\]' }) -join ' / '))
}
$script:Frm.TopMost = $true
$script:Frm.Add_Shown({
        $t = New-Object System.Windows.Forms.Timer
        $t.Interval = 1500
        $script:PreviewTimer = $t
        $t.Add_Tick({
                $script:PreviewTimer.Stop()
                try { Invoke-Preview }
                catch { Add-Content $env:PREVIEW_LOG ('DRIVER ERROR: ' + $_ + "`r`n" + $_.ScriptStackTrace) }
                $script:Frm.Close()
            })
        $t.Start()
    })
