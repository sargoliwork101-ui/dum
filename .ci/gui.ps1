# Temporary: dot-sourced inside Start-Gui just before Application.Run - ticks the
# search-settings tab and checks what the searches then really use.
$script:Notes = New-Object System.Collections.ArrayList
function script:Rep($s) { Add-Content $env:GUI_REPORT ([string]$s) -Encoding UTF8 }
function script:Ck([string]$name, [bool]$ok, [string]$extra) {
    if ($ok) { Rep ('PASS ' + $name + '  ' + $extra) } else { Rep ('FAIL ' + $name + '  ' + $extra) }
}
function script:Show-Ask([string]$text, [string]$buttons) {
    foreach ($k in @('NotFoundAsk', 'KeepAsk', 'NoMoreAsk', 'InfoFailAsk')) { if ($text -eq $script:UiText[$k] -or $text.EndsWith($script:UiText[$k])) { Rep ('  asked ' + $k); return 'No' } }
    Rep ('  asked: ' + $text); return 'No'
}
function script:Show-Note([string]$text) { [void]$script:Notes.Add($text); Rep ('  note: ' + $text) }
function script:Pump([double]$sec, [scriptblock]$until) {
    $clock = [Diagnostics.Stopwatch]::StartNew()
    while ($clock.Elapsed.TotalSeconds -lt $sec) {
        [System.Windows.Forms.Application]::DoEvents()
        if ($until -and (& $until)) { return $true }
        Start-Sleep -Milliseconds 50
    }
    return $false
}
function script:Shot([string]$name) {
    $script:Frm.TopMost = $true; $script:Frm.Activate(); [void](Pump 2 $null)
    $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
    $bmp = New-Object System.Drawing.Bitmap($b.Width, $b.Height)
    $g = [System.Drawing.Graphics]::FromImage($bmp); $g.CopyFromScreen(0, 0, 0, 0, $b.Size); $g.Dispose()
    $bmp.Save((Join-Path $env:GUI_SHOTS ($name + '.png')), [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
    $script:Frm.TopMost = $false
}
function script:Count-Hits {
    $h = @{}
    foreach ($k in @('http', 'socks', 'ss', 'vmess', 'own')) { $h[$k] = @(Get-Content (Join-Path $env:UP_DIR ('up-' + $k + '.access.log')) -ErrorAction SilentlyContinue | Where-Object { $_ -like '*accepted*' }).Count }
    return $h
}
function script:Used($before) {
    $after = Count-Hits
    return (@(@('http', 'socks', 'ss', 'vmess', 'own') | Where-Object { $after[$_] -gt $before[$_] }) -join ',')
}
function script:Setting([string]$key) { $l = [string]@(Get-Content (Join-Path $WorkDir 'settings.txt') | Where-Object { $_ -like ($key + '=*') })[0]; return $l.Substring($key.Length + 1) }
function script:Ticked { return (@($script:ScanKeys | Where-Object { $script:ScanBoxes[$_].Checked }) -join ',') }
function script:Greyed { return (@($script:ScanKeys | Where-Object { -not $script:ScanBoxes[$_].Enabled }) -join ',') }
function script:Tick([string]$key, [bool]$on) { $script:ScanBoxes[$key].Checked = $on; [void](Pump 0.3 $null) }
function script:TickAll { Show-Page 'search'; [void](Pump 0.5 $null); $script:BtnScanAll.PerformClick(); [void](Pump 1 $null) }
function script:Wait-Search { [void](Pump 420 { -not $script:SearchJob }); [void](Pump 3 $null); [void](Pump 200 { -not $script:ConnJob }); [void](Pump 4 $null) }

try {
    $script:Frm.Show()
    [void](Pump 4 $null)
    $u = $script:UiText
    Ck 'six tabs, the new one is fourth' ($script:NavButtons.Count -eq 6 -and [string]$script:NavButtons[3].Tag -eq 'search' -and $script:NavSaved.Tag -eq 'saved') (@($script:NavButtons | ForEach-Object { $_.Tag }) -join ',')
    Ck 'saved ticks are shown at start' ((Ticked) -eq 'v2ray,http,socks5,vless,vmess,ss,hy2,iran,own' -and $script:ChkClassic.Checked) (Ticked)
    Ck 'the results page says part of V2Ray is off' ($script:LnkScan.Text -eq $u.ScanPart) $script:LnkScan.Text
    $script:NavButtons[3].PerformClick(); [void](Pump 1 $null)
    Ck 'the tab opens' ($script:Page -eq 'search') $script:Page
    Shot 'tab-part'
    $script:BtnScanAll.PerformClick(); [void](Pump 1 $null)
    Ck 'tick all' ((Ticked) -eq 'v2ray,http,socks5,vless,vmess,trojan,ss,hy2,iran,big,own' -and -not $script:ChkClassic.Checked -and (Setting 'SCANOFF') -eq '' -and (Setting 'SCANCLASSIC') -eq '' -and -not $script:LnkScan.Text) ((Ticked) + ' / ' + (Setting 'SCANOFF'))
    Shot 'tab-all'

    Tick 'v2ray' $false
    Ck 'V2Ray off greys its rows' ((Greyed) -eq 'vless,vmess,trojan,ss,hy2,iran,big,own' -and -not $script:ChkClassic.Enabled -and (Setting 'SCANOFF') -eq 'v2ray') ((Greyed) + ' / ' + (Setting 'SCANOFF'))
    Ck 'the results page says what is searched' ($script:LnkScan.Text -like ('*' + 'HTTP + SOCKS5' + '*')) $script:LnkScan.Text
    Tick 'http' $false
    Tick 'socks5' $false
    Ck 'the last kind cannot be unticked' ($script:ScanBoxes['socks5'].Checked -and $script:LblStatus.Text -eq $u.ScanNone -and (Setting 'SCANOFF') -eq 'v2ray,http') ((Ticked) + ' / ' + $script:LblStatus.Text)
    Shot 'tab-socks-only'

    Rep '===== round button with V2Ray off'
    $before = Count-Hits
    $script:PowerAt = [datetime]::MinValue
    $script:BtnPower.PerformClick()
    Ck 'it starts a search, not quick connect' ($script:SearchMode -eq 'full') $script:SearchMode
    Wait-Search
    Ck 'connects through SOCKS5 only' ($script:Connected -and $script:Cur.Url -like 'socks5://*' -and (Used $before) -eq 'socks') ('url=' + $script:Cur.Url + ' used=' + (Used $before))
    Show-Page 'results'; [void](Pump 2 $null)
    Shot 'results-note'
    $script:PowerAt = [datetime]::MinValue
    $script:BtnPower.PerformClick()
    [void](Pump 10 { -not $script:Connected }); [void](Pump 4 $null)
    Invoke-UiAction { Show-Page 'results' }
    $onClick = $script:LnkScan.GetType().GetMethod('OnClick', [Reflection.BindingFlags]'Instance,NonPublic')
    [void]$onClick.Invoke($script:LnkScan, @([EventArgs]::Empty)); [void](Pump 1 $null)
    Ck 'clicking that line opens the tab' ($script:Page -eq 'search') $script:Page

    Rep '===== scan with Shadowsocks and own off, HTTP/SOCKS always'
    TickAll
    Tick 'ss' $false
    Tick 'own' $false
    $script:ChkClassic.Checked = $true; [void](Pump 0.5 $null)
    Ck 'settings file' ((Setting 'SCANOFF') -eq 'ss,own' -and (Setting 'SCANCLASSIC') -eq 'ALWAYS') ((Setting 'SCANOFF') + ' / ' + (Setting 'SCANCLASSIC'))
    $before = Count-Hits
    $script:BtnScan.PerformClick()
    Wait-Search
    Ck 'the scan uses VMess, HTTP and SOCKS5' ((Used $before) -eq 'http,socks,vmess') (Used $before)
    Ck 'the table lists them' ($script:Grid.Rows.Count -ge 3) ([string]$script:Grid.Rows.Count)
    Shot 'results-scan'

    Rep '===== test saved with nothing of the ticked kind'
    Set-Content -Path $SaveFile -Value ('socks5://' + $env:CI_LAN + ':18082|10|US|2026-12-22 10:00') -Encoding ASCII
    TickAll
    Ck 'tick all from another tab view' ((Setting 'SCANOFF') -eq '') (Setting 'SCANOFF')
    Tick 'socks5' $false
    $script:Notes.Clear()
    $script:BtnSaved.PerformClick()
    Wait-Search
    Ck 'says nothing saved matches the settings' ($script:Notes -contains $u.ScanNoSaved) ($script:Notes -join ' | ')
    TickAll

    Rep '===== round button, V2Ray on again'
    $script:PowerAt = [datetime]::MinValue
    $script:BtnPower.PerformClick()
    Ck 'quick connect again' ($script:SearchMode -eq 'quick') $script:SearchMode
    Wait-Search
    Ck 'and it connects' $script:Connected ('url=' + $script:Cur.Url)
    $script:PowerAt = [datetime]::MinValue
    $script:BtnPower.PerformClick()
    [void](Pump 10 { -not $script:Connected }); [void](Pump 4 $null)

    Rep '===== the other tabs'
    Show-Page 'settings'; [void](Pump 1 $null)
    Shot 'tab-settings'
    $script:Frm.Size = $script:Frm.MinimumSize; [void](Pump 2 $null)
    Tick 'vmess' $false
    Show-Page 'search'; [void](Pump 1 $null)
    Shot 'small-search'
    Tick 'http' $false
    Show-Page 'results'; [void](Pump 1 $null)
    Shot 'small-results'
    Rep ('window size ' + $script:Frm.Size + ' note ' + $script:LnkScan.Bounds + ' page ' + $script:LnkScan.Parent.Width)
} catch { Rep ('FAIL GUI DRIVER ERROR: ' + $_ + ' ' + $_.ScriptStackTrace) }
Rep '--- window log'
foreach ($l in @($script:RtbLog.Text -split "`n" | Where-Object { $_ -match 'window\]|\[X\]|\[!\]|ERROR|Search settings' } | Select-Object -First 30)) { Rep ('  ' + $l) }
$global:Error | Select-Object -First 15 | ForEach-Object { Rep ('err line ' + $_.InvocationInfo.ScriptLineNumber + ': ' + (([string]$_) -replace '\s+', ' ')) }
Get-CimInstance Win32_Process | Where-Object { $_.Name -eq 'chrome.exe' -and $_.CommandLine -like '*ArenaProxyChrome*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Stop-XraySession
[Environment]::Exit(0)
