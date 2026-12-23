# Temporary: what the new browser test says about a really throttled session.
param($Lib, $Work, $Curl, $ChromeExe, $Proxy, $Report)
$rep = $Report
function Rep($s) { Add-Content -Path $rep -Value ([string]$s) -Encoding UTF8 }
try {
    . $Lib -WorkDir $Work -CurlPath $Curl -SaveFile '' -TestSite 'YOUTUBE' -Browser $ChromeExe -ResultFile "$Work\v_res.txt" -CacheFile "$Work\v_cache.txt"
    $item = New-Object PSObject -Property @{ Url = $Proxy }
    $v = Verify-InBrowser @($item) 1 60
    Rep ('new browser test on the throttled session: verdict=' + [string](Get-Verdict $v $Proxy) + ' reason=' + [string]$v[$Proxy].Reason)
} catch { Rep ('verdict error: ' + $_) }
