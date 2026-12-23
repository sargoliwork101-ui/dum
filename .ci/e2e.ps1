# Temporary: switching servers under the open window, on a Windows runner with
# the real engine, a real Xray-core, real Chrome and Firefox. Three local Xray
# instances play the servers, so their access logs show where the traffic goes.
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
    $chrome = [string](Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\chrome.exe').'(default)'
    $firefox = "$env:ProgramFiles\Mozilla Firefox\firefox.exe"
    Note ('chrome ' + (Get-Item $chrome).VersionInfo.ProductVersion + ', firefox ' + (Test-Path $firefox))

    $app = Join-Path $out 'app'
    New-Item -ItemType Directory -Force -Path $app | Out-Null
    Copy-Item "$ws\Arena-Chrome-Proxy.bat" $app
    $env:ARENA_SELF = "$app\Arena-Chrome-Proxy.bat"
    $work = Join-Path $env:LOCALAPPDATA 'ArenaProxyChrome'
    New-Item -ItemType Directory -Force -Path "$work\gui" | Out-Null
    $t = [IO.File]::ReadAllText($env:ARENA_SELF)
    $m = '#' * 3 + 'PSCODE' + '#' * 3
    $engine = $t.Substring($t.IndexOf($m) + $m.Length)
    $lib = "$work\finder_lib.ps1"
    [IO.File]::WriteAllText($lib, $engine.Substring(0, $engine.IndexOf('# ---------------- Main ----------------')))

    Set-Content "$out\install.ps1" ('. "' + $lib + '" -WorkDir "' + $work + '" -CurlPath "' + $curl + '"' + "`r`nif (Install-Xray) { 'installed' } else { 'FAILED' }")
    Note ('xray install: ' + ((& "$PSHOME\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "$out\install.ps1" 2>&1) -join ' '))

    # the servers: an HTTP proxy, a SOCKS5 proxy and a Shadowsocks (V2Ray) server
    $up = "$out\up"; New-Item -ItemType Directory -Force -Path $up | Out-Null
    Copy-Item "$work\xray\xray.exe" "$up\xray.exe"
    $lan = [string]@(Get-WmiObject Win32_NetworkAdapterConfiguration -Filter 'IPEnabled=true' | ForEach-Object { $_.IPAddress } | Where-Object { $_ -match '^\d+\.\d+\.\d+\.\d+$' -and $_ -notlike '127.*' })[0]
    Note ('runner address: ' + $lan)
    $inbounds = @{
        http  = '{"listen":"0.0.0.0","port":18081,"protocol":"http","settings":{}}'
        socks = '{"listen":"127.0.0.1","port":18082,"protocol":"socks","settings":{"auth":"noauth","udp":false}}'
        ss    = '{"listen":"127.0.0.1","port":18083,"protocol":"shadowsocks","settings":{"method":"aes-128-gcm","password":"ci-secret-pw","network":"tcp"}}'
    }
    foreach ($k in $inbounds.Keys) {
        $acc = ($up + "\up-$k.access.log").Replace('\', '\\')
        [IO.File]::WriteAllText("$up\up-$k.json", ('{"log":{"access":"' + $acc + '","loglevel":"warning"},"inbounds":[' + $inbounds[$k] + '],"outbounds":[{"protocol":"freedom"}]}'))
        $null = Start-Process -FilePath "$up\xray.exe" -ArgumentList "run -c `"$up\up-$k.json`"" -PassThru -WindowStyle Hidden
    }
    Start-Sleep -Seconds 3
    Add-Content -Path "$env:SystemRoot\System32\drivers\etc\hosts" -Value "`r`n127.0.0.1 upstream.test" -Encoding ASCII
    $ss = 'ss://' + [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes('aes-128-gcm:ci-secret-pw')) + '@upstream.test:18083#ci-ss'
    Set-Content -Path "$work\xray_registry.txt" -Value ('ci-ss|' + $ss) -Encoding ASCII
    Note ('upstream http: ' + ((& $curl -s -o NUL -w '%{http_code}' -x http://127.0.0.1:18081 https://www.google.com/generate_204) -join ''))
    Note ('upstream socks: ' + ((& $curl -s -o NUL -w '%{http_code}' -x socks5h://127.0.0.1:18082 https://www.google.com/generate_204) -join ''))

    Note '===== the real launcher opens the window; the text menu'
    Remove-Item "$work\gui_ready.flag", "$work\gui_error.txt" -Force -ErrorAction SilentlyContinue
    $lp = Start-Process -FilePath cmd.exe -ArgumentList "/c `"`"$app\Arena-Chrome-Proxy.bat`" > `"$out\launcher.txt`" 2>&1`"" -PassThru -WindowStyle Minimized
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($sw.Elapsed.TotalSeconds -lt 90 -and -not (Test-Path "$work\gui_ready.flag")) { Start-Sleep -Seconds 1 }
    Note ('window ready: ' + (Test-Path "$work\gui_ready.flag") + ' after ' + [int]$sw.Elapsed.TotalSeconds + 's')
    if (Test-Path "$work\gui_error.txt") { Note (Get-Content "$work\gui_error.txt" -Raw) }
    Start-Sleep -Seconds 3
    Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -like '*-Mode gui*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
    try { $lp.Kill() } catch {}
    $menu = (& cmd /c "echo Q| `"$app\Arena-Chrome-Proxy.bat`" menu 2>&1") -join ' / '
    Note ('menu mode, Q pressed: exit=' + $LASTEXITCODE + ' shows menu=' + ($menu -match 'QUICK CONNECT') + ' v8.3=' + ($menu -match 'v8\.3'))

    Note '===== the window: switching servers'
    $guiFile = "$work\finder_gui.ps1"
    $runLine = '    [System.Windows.Forms.Application]::Run($script:Frm)'
    if (-not $engine.Contains($runLine)) { Note 'WARNING: GUI hook point not found' }
    [IO.File]::WriteAllText($guiFile, $engine.Replace($runLine, "    . `$env:GUI_DRIVER`r`n$runLine"))
    $env:GUI_DRIVER = "$ws\.ci\keep.ps1"; $env:GUI_REPORT = "$out\gui.txt"; $env:GUI_SHOTS = "$out"; $env:UP_DIR = $up; $env:UP_LAN = $lan
    $env:ARENA_P_CHROME = $chrome; if (Test-Path $firefox) { $env:ARENA_P_FIREFOX = $firefox }
    $p = Start-Process -FilePath "$PSHOME\powershell.exe" -ArgumentList "-NoProfile -ExecutionPolicy Bypass -STA -File `"$guiFile`" -Mode gui -WorkDir `"$work`" -CurlPath `"$curl`" -SaveFile `"$app\Arena-Saved-Proxies.txt`" -GuiLog `"$work\gui\window.log`"" -PassThru -NoNewWindow -RedirectStandardOutput "$out\gui.out.txt" -RedirectStandardError "$out\gui.err.txt"
    $null = $p.Handle
    if (-not $p.WaitForExit(1500000)) { Note 'TIMEOUT gui'; try { $p.Kill() } catch {} }
    foreach ($l in @(Get-Content "$out\gui.txt" -Encoding UTF8 -ErrorAction SilentlyContinue)) { Note $l }
    Note ('--- gui stderr: ' + ((Get-Content "$out\gui.err.txt" -ErrorAction SilentlyContinue | Select-Object -First 20) -join ' / '))
    if (Test-Path "$work\gui_error.txt") { Note (Get-Content "$work\gui_error.txt" -Raw) }
    foreach ($f in Get-ChildItem "$out\*.png" -ErrorAction SilentlyContinue) { $shots += $f.FullName }
    Note '--- engine logs of the window'
    foreach ($f in @(Get-ChildItem "$work\gui\*.log" | Sort-Object LastWriteTime)) {
        Note ('  ### ' + $f.Name)
        foreach ($l in @(Get-Content $f.FullName -Encoding UTF8 | Where-Object { $_ -notmatch '^\s*$' } | Select-Object -First 40)) { Note ('    ' + $l) }
    }
} catch { Note ('DRIVER ERROR: ' + $_ + ' ' + $_.ScriptStackTrace) }
finally {
    Get-Process xray -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    Get-CimInstance Win32_Process | Where-Object { @('chrome.exe', 'firefox.exe') -contains $_.Name -and $_.CommandLine -like '*ArenaProxyChrome*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
    $lines = @()
    foreach ($f in $shots) { try { $lines += ((Split-Path $f -Leaf) + '=' + (Send-Blob $f)) } catch {} }
    $lines += ('log.txt=' + (Send-Blob $log))
    Write-Host ('::notice title=e2e::' + ($lines -join ' '))
}
