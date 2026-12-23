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
function script:Invoke-Preview {
    Shot 'a-start'
    $script:BtnScan.PerformClick()
    [void](Pump 20 { $script:Grid.Rows.Count -ge 6 -and $script:LblStatus.Text -match '60' })
    Shot 'b-searching'
    Set-Content (Join-Path $env:PREVIEW_DIR 'go') 1
    [void](Pump 20 { -not $script:SearchJob })
    Shot 'c-results'
    $script:BtnConnect.PerformClick()
    [void](Pump 30 { $script:Connected -and -not $script:ConnJob })
    [void](Pump 14 $null)
    Shot 'd-connected'
    $script:Tabs.SelectedTab = $script:TabSaved; Shot 'e-saved'
    $script:Tabs.SelectedTab = $script:TabMine; Shot 'f-mine'
    $script:Tabs.SelectedTab = $script:TabSettings; Shot 'g-settings'
    $script:Tabs.SelectedTab = $script:TabLog; Shot 'h-log'
    $script:Tabs.SelectedTab = $script:TabResults
    $script:LblBanner.Visible = $true
    $script:Frm.Size = $script:Frm.MinimumSize
    Shot 'i-minimum'
    $script:BtnDisconnect.PerformClick()
    [void](Pump 1 $null)
    Add-Content $env:PREVIEW_LOG ('after disconnect: ' + $script:LblConn.Text)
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
