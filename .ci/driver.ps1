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
