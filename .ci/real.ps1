# Temporary: old (v8.4) and new (v8.5) engine against the real public V2Ray
# lists, and an independent download through the server each one picked.
. "$env:GITHUB_WORKSPACE\.ci\common.ps1"
try {
    [IO.File]::WriteAllText("$work\new_real.ps1", $newEngine)
    [IO.File]::WriteAllText("$work\old_real.ps1", $oldEngine)

    function Get-RealSpeed([string]$pick) {
        if (-not $pick) { return 'no pick' }
        $conn = "$work\connect.txt"
        Remove-Item $conn -Force -ErrorAction SilentlyContinue
        $p = Start-Process -FilePath $ps -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$work\new_real.ps1`" -Mode connect -Proxy `"$pick`" -ResultFile `"$conn`" -WorkDir `"$work`" -CurlPath `"$curl`" -SaveFile `"$saved`" -CacheFile `"$cache`"" -PassThru -WindowStyle Hidden
        $null = $p.Handle
        [void]$p.WaitForExit(60000)
        $px = [string]@(Get-Content $conn -ErrorAction SilentlyContinue)[0]
        if (-not $px) { return 'no session' }
        $px = $px -replace '^socks5://', 'socks5h://'
        $got = @()
        foreach ($u in @('https://speed.cloudflare.com/__down?bytes=10000000', 'https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb', 'https://speed.cloudflare.com/__down?bytes=10000000')) {
            $o = [string](& $curl -s -L -o NUL -w '%{http_code} %{size_download} %{time_starttransfer} %{time_total}' --connect-timeout 10 --max-time 12 -r 0-9999999 -x $px $u 2>$null)
            $f = $o.Split(' ')
            $kb = 0
            if ($f.Count -ge 4 -and ($f[0] -eq '200' -or $f[0] -eq '206')) {
                $inv = [Globalization.CultureInfo]::InvariantCulture
                $kb = [int]([double]::Parse($f[1], $inv) / 1024 / [Math]::Max(0.2, [double]::Parse($f[3], $inv) - [double]::Parse($f[2], $inv)))
            }
            $got += $kb
        }
        $q = Start-Process -FilePath $ps -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$work\new_real.ps1`" -Mode stopv2 -WorkDir `"$work`"" -PassThru -WindowStyle Hidden
        $null = $q.Handle
        [void]$q.WaitForExit(30000)
        $sorted = @($got | Sort-Object)
        return ('cloudflare ' + $got[0] + ', google ' + $got[1] + ', cloudflare ' + $got[2] + '  -> median ' + $sorted[1] + ' KB/s')
    }

    $sum = @()
    for ($i = 1; $i -le 3; $i++) {
        foreach ($v in @('old', 'new')) {
            Reset-State ''
            $r = Run-Engine "full-$v-$i" "$work\${v}_real.ps1" 'full' ''
            $s = Get-RealSpeed $r.Pick
            $line = "full $v $i : $($r.Secs)s  $($r.Sel)  ::  $s"
            Note ('REAL ' + $line); $sum += $line
            if ($v -eq 'old' -and $r.Code -eq 0 -and -not (Test-Path "$out\saved-old.txt")) { Copy-Item $saved "$out\saved-old.txt" -Force }
        }
    }
    if (Test-Path "$out\saved-old.txt") {
        Note ('saved by the old version: ' + @(Get-Content "$out\saved-old.txt" | Where-Object { $_ -match '^xray://' }).Count + ' V2Ray servers')
        for ($i = 1; $i -le 2; $i++) {
            foreach ($v in @('old', 'new')) {
                Reset-State "$out\saved-old.txt"
                $r = Run-Engine "quick-$v-$i" "$work\${v}_real.ps1" 'quick' ''
                $s = Get-RealSpeed $r.Pick
                $line = "quick $v $i : $($r.Secs)s  $($r.Sel)  ::  $s"
                Note ('REAL ' + $line); $sum += $line
            }
        }
    }
    Note '===== summary'
    foreach ($l in $sum) { Note $l }
    Ck 'every run connected' (@($sum | Where-Object { $_ -match 'no pick|no session' }).Count -eq 0) ''
} catch { Note ('DRIVER ERROR: ' + $_ + ' ' + $_.ScriptStackTrace); $script:Fails++ }
finally {
    Note ('===== total failures: ' + $script:Fails)
    Get-Process xray -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    Get-CimInstance Win32_Process | Where-Object { $_.Name -eq 'chrome.exe' -and $_.CommandLine -like '*ArenaProxyChrome*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
    Send-Results
    if ($script:Fails) { exit 1 }
}
