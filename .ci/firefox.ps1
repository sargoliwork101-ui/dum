# Temporary: the Firefox profile of the window, old code against new code.
# Session 1 uses an HTTP proxy, session 2 the running SOCKS5 session proxy.
param($OldEngine, $NewEngine, $Work, $ProxyUrl, $Out, $Report)
function Rep($s) { Add-Content -Path $Report -Value ([string]$s) -Encoding UTF8 }
try {
    $ff = "$env:ProgramFiles\Mozilla Firefox\firefox.exe"
    if (-not (Test-Path $ff)) { Rep 'no firefox on this runner'; return }
    Rep ('firefox ' + (Get-Item $ff).VersionInfo.ProductVersion)
    function Get-PrefsFn($engine) {
        $t = [IO.File]::ReadAllText($engine)
        return [regex]::Match($t, '(?ms)^function Write-FirefoxPrefs.*?^\}').Value
    }
    function Run-Ff($dir, $png) {
        $a = '-headless -no-remote -profile "' + $dir + '" --window-size=900,500 --screenshot "' + $png + '" "https://api.ipify.org/"'
        $p = Start-Process -FilePath $ff -ArgumentList $a -PassThru -NoNewWindow
        if (-not $p.WaitForExit(90000)) { try { $p.Kill() } catch {}; Rep '  firefox timed out' }
        Start-Sleep -Seconds 3
        Get-CimInstance Win32_Process -Filter "Name='firefox.exe'" | Where-Object { $_.CommandLine -like ('*' + $dir + '*') } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
        $sz = 0; if (Test-Path $png) { $sz = (Get-Item $png).Length }
        return $sz
    }
    foreach ($v in @(@('old', $OldEngine), @('new', $NewEngine))) {
        $tag = $v[0]
        . ([scriptblock]::Create((Get-PrefsFn $v[1])))
        $dir = Join-Path $Work ('ff_' + $tag)
        Remove-Item $dir -Recurse -Force -ErrorAction SilentlyContinue
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        Write-FirefoxPrefs $dir 'http://127.0.0.1:9'
        $null = Run-Ff $dir "$Out\ff-$tag-1.png"
        Write-FirefoxPrefs $dir $ProxyUrl
        $sz = Run-Ff $dir "$Out\ff-$tag-2.png"
        Remove-Item "$Out\ff-$tag-1.png" -Force -ErrorAction SilentlyContinue
        $prefs = @(Get-Content "$dir\prefs.js" -ErrorAction SilentlyContinue | Where-Object { $_ -match 'network\.proxy\.(http|ssl|socks)' })
        Rep ("$tag code, second session through $ProxyUrl : screenshot bytes=$sz")
        foreach ($l in $prefs) { Rep ('    ' + $l) }
    }
} catch { Rep ('firefox error: ' + $_ + ' ' + $_.ScriptStackTrace) }
