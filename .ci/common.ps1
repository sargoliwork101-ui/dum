# Temporary: shared by the checks of the speed change (v8.5 against v8.4).
$ErrorActionPreference = 'Continue'
$ProgressPreference = 'SilentlyContinue'
$ws = $env:GITHUB_WORKSPACE
$out = Join-Path $env:RUNNER_TEMP 'e2e'
New-Item -ItemType Directory -Force -Path $out | Out-Null
$log = Join-Path $out ($env:CI_JOB + '-log.txt')
$script:Fails = 0
function Note($s) { Add-Content -Path $log -Value ([string]$s) -Encoding UTF8; Write-Host $s }
function Ck([string]$name, [bool]$ok, [string]$extra) {
    if ($ok) { Note ('PASS ' + $name + '  ' + $extra) } else { Note ('FAIL ' + $name + '  ' + $extra); $script:Fails++ }
}
function Send-Blob([string]$path) {
    $body = @{ content = [Convert]::ToBase64String([IO.File]::ReadAllBytes($path)); encoding = 'base64' } | ConvertTo-Json -Compress
    $r = Invoke-RestMethod -Method Post -Uri "https://api.github.com/repos/$env:GITHUB_REPOSITORY/git/blobs" -Headers @{ Authorization = "token $env:GH_TOKEN"; 'User-Agent' = 'e2e' } -Body $body -ContentType 'application/json'
    return $r.sha
}
function Send-Results {
    $lines = @()
    foreach ($f in @(Get-ChildItem "$out\*.png" -ErrorAction SilentlyContinue)) { try { $lines += ($f.Name + '=' + (Send-Blob $f.FullName)) } catch {} }
    $lines += ($env:CI_JOB + '-log.txt=' + (Send-Blob $log))
    Write-Host ('::notice title=e2e::' + ($lines -join ' '))
}

Note ('PowerShell ' + $PSVersionTable.PSVersion + ' / ' + (Get-Date).ToUniversalTime().ToString('u'))
$curl = "$env:SystemRoot\System32\curl.exe"
$ps = "$PSHOME\powershell.exe"
$chrome = [string](Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\chrome.exe').'(default)'
$app = Join-Path $out 'app'
New-Item -ItemType Directory -Force -Path $app | Out-Null
Copy-Item "$ws\Arena-Chrome-Proxy.bat" $app
$env:ARENA_SELF = "$app\Arena-Chrome-Proxy.bat"
$work = Join-Path $env:LOCALAPPDATA 'ArenaProxyChrome'
New-Item -ItemType Directory -Force -Path "$work\gui" | Out-Null
# the version before this change
cmd /c "git -C `"$ws`" show 57ca8ed:Arena-Chrome-Proxy.bat > `"$out\old.bat`""
$saved = "$app\Arena-Saved-Proxies.txt"
$cache = "$work\last_good.txt"

function Get-Engine([string]$bat) {
    $t = [IO.File]::ReadAllText($bat); $m = '#' * 3 + 'PSCODE' + '#' * 3
    return $t.Substring($t.IndexOf($m) + $m.Length)
}
$newEngine = Get-Engine $env:ARENA_SELF
$oldEngine = Get-Engine "$out\old.bat"
Ck 'old and new engines read' ($oldEngine.Contains('(v8.4:') -and $newEngine.Contains('(v8.5:')) ''

$lib = "$work\finder_lib.ps1"
[IO.File]::WriteAllText($lib, $newEngine.Substring(0, $newEngine.IndexOf('# ---------------- Main ----------------')))
Set-Content "$out\install.ps1" ('. "' + $lib + '" -WorkDir "' + $work + '" -CurlPath "' + $curl + '"' + "`r`nif (Install-Xray) { 'installed' } else { 'FAILED' }")
Note ('xray install: ' + ((& $ps -NoProfile -ExecutionPolicy Bypass -File "$out\install.ps1" 2>&1) -join ' '))

function Reset-State([string]$savedFrom) {
    Remove-Item $saved, $cache, "$work\xray_registry.txt", "$work\speeds.txt" -Force -ErrorAction SilentlyContinue
    if ($savedFrom) { Copy-Item $savedFrom $saved -Force }
}

# one search of the real engine; its log is the window's log file
function Run-Engine([string]$name, [string]$engine, [string]$mode, [string]$off) {
    $gl = "$out\run-$name.log"; $res = "$out\res-$name.txt"
    Remove-Item $gl, $res -Force -ErrorAction SilentlyContinue
    $a = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $engine, '-Mode', $mode, '-ResultFile', $res, '-CacheFile', $cache, '-SaveFile', $saved,
        '-WorkDir', $work, '-CurlPath', $curl, '-TestSite', 'YOUTUBE', '-Browser', $chrome, '-ForGui', '-GuiLog', $gl)
    if ($off) { $a += @('-ScanOff', $off) }
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $std = (& $ps $a 2>&1) -join ' / '
    $code = $LASTEXITCODE
    $secs = [int]$sw.Elapsed.TotalSeconds
    $lines = @(); if (Test-Path $gl) { $lines = @(Get-Content $gl -Encoding UTF8) }
    $msgs = @($lines | Where-Object { $_ -notmatch '^@@' } | ForEach-Object { $_ -replace '^[^|]*\|', '' } | Where-Object { $_.Trim() })
    $sel = [string]@($msgs | Where-Object { $_ -match 'Selected:' } | Select-Object -Last 1)
    $port = 0; if ($sel -match ':(\d+)\s*$') { $port = [int]$matches[1] }
    $pick = [string]@(Get-Content $res -ErrorAction SilentlyContinue)[0]
    Note ('--- ' + $name + ': exit=' + $code + '  ' + $secs + 's  ' + $sel.Trim() + '  pick=' + $pick)
    if ($std) { Note ('    stdout/err: ' + $std.Substring(0, [Math]::Min(1500, $std.Length))) }
    foreach ($l in @($msgs | Where-Object { $_ -notmatch '^[-=\s]+$' -and $_ -notmatch '^\s+\S+://' } | Select-Object -First 140)) { Note ('      ' + $l.TrimEnd()) }
    return (New-Object PSObject -Property @{ Code = $code; Pick = $pick; Port = $port; Secs = $secs; Msgs = $msgs; Sel = $sel.Trim() })
}
