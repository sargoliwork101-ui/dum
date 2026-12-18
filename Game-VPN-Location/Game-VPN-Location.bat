@echo off
setlocal
set "GAMELOC_LOG=%~dp0Game-VPN-Location-diagnostics.txt"
title Free Game Location Switcher

rem Free country selection through VPN Gate public relays and Windows built-in L2TP/IPsec.
rem This is a volunteer-run service; the warning below is intentional.

:menu
cls
echo ==============================================
echo       Free Game Location Switcher
echo ==============================================
echo  1. Connect (choose country and server by number)
echo  2. Disconnect this tool's VPN connection
echo  3. Exit
echo.
choice /c 123 /n /m "Select: "
if errorlevel 3 goto :eof
if errorlevel 2 goto disconnect
if errorlevel 1 goto connect
goto menu

:connect
cls
echo Free public VPN Gate relays are operated by volunteers.
echo Your traffic passes through the selected relay. Operators may see
echo connection metadata. Mirror lists can also be stale or altered.
echo Do not use this for sensitive activity.
echo A remote relay can increase game ping; speed is not guaranteed.
echo.
echo Trying VPN Gate mirror sites for the current relay list...
powershell.exe -NoProfile -Command "$ErrorActionPreference='Stop'; try {[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12; $urls=@('https://raw.githubusercontent.com/AbolDev/vpngate-mirror/main/vpngate.csv','https://raw.githubusercontent.com/GeorgeXie2333/vpngate-list-mirror/main/data/vpngate.csv','https://cdn.jsdelivr.net/gh/GeorgeXie2333/vpngate-list-mirror@main/data/vpngate.csv','https://fastly.jsdelivr.net/gh/GeorgeXie2333/vpngate-list-mirror@main/data/vpngate.csv','https://www.vpngate.net/api/iphone/'); $servers=@(); $logPath=$env:GAMELOC_LOG; $log=@('Run: '+(Get-Date -Format o),'PowerShell: '+$PSVersionTable.PSVersion.ToString(),'Windows: '+[Environment]::OSVersion.Version.ToString(),'TLS: '+[Net.ServicePointManager]::SecurityProtocol); $log | Set-Content -Path $logPath -Encoding UTF8; foreach($url in $urls){Write-Host ('[TRY] '+$url); Add-Content -Path $logPath -Value ('Trying: '+$url); try{$r=Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec 10; $lines=$r.Content -split '\r?\n' | Where-Object {$_ -and $_ -notmatch '^\*'}; if($lines.Count -lt 2 -or $lines[0] -notmatch '^#?HostName,'){$why='Unexpected response or CSV header'; Write-Host ('[BAD DATA] '+$url+' - '+$why); Add-Content -Path $logPath -Value ('BAD DATA: '+$url+' | '+$why); continue}; $dataLines=@($lines | Where-Object {$_ -notmatch '^#'}); $csvHeaders=@('HostName','IP','Score','Ping','Speed','CountryLong','CountryShort','NumVpnSessions','Uptime','TotalUsers','TotalTraffic','LogType','Operator','Message','OpenVPN_ConfigData_Base64'); $candidate=@($dataLines | ConvertFrom-Csv -Header $csvHeaders | Where-Object {$_.CountryLong -and $_.IP -match '^\d{1,3}(\.\d{1,3}){3}$' -and $_.Ping -match '^\d+$'}); if($candidate.Count -gt 0){$servers=$candidate; Write-Host ('[OK] Loaded '+$candidate.Count+' rows from: '+$url); Add-Content -Path $logPath -Value ('SUCCESS: '+$url+' | parsed rows: '+$candidate.Count); break} else {Write-Host ('[NO ROWS] '+$url+' | data lines: '+$dataLines.Count); Add-Content -Path $logPath -Value ('NO ROWS: '+$url+' | data lines: '+$dataLines.Count)}} catch {$ex=$_.Exception; $detail=$ex.GetType().FullName+': '+$ex.Message; if($ex.InnerException){$detail+=' | Inner: '+$ex.InnerException.GetType().FullName+': '+$ex.InnerException.Message}; Write-Host ('[FAIL] '+$url); Write-Host ('       '+$detail); Add-Content -Path $logPath -Value ('FAILED: '+$url+' | '+$detail)}}; if($servers.Count -eq 0){Write-Host ('Full diagnostics: '+$logPath); throw 'All server-list sources failed. See diagnostics log.'}; $countries=@($servers | Group-Object CountryLong | Sort-Object Name); Write-Host 'Countries:'; for($ci=0;$ci -lt $countries.Count;$ci++){Write-Host (($ci+1).ToString()+'. '+$countries[$ci].Name+' ('+$countries[$ci].Count+' relays)')}; $countryNumber=Read-Host 'Enter country number'; if($countryNumber -notmatch '^\d+$'){throw 'Enter a number from the country list.'}; $countryIndex=[int]$countryNumber-1; if($countryIndex -lt 0 -or $countryIndex -ge $countries.Count){throw 'Country number is out of range.'}; $country=$countries[$countryIndex].Name; Write-Host ('Selected country: '+$country); $countryCandidates=@($servers | Where-Object {$_.CountryLong -eq $country} | Sort-Object {[int]$_.Ping} | Select-Object -First 30); if($countryCandidates.Count -eq 0){throw 'No matching country or relay found.'}; Write-Host 'Measuring local ICMP ping to candidates; blocked replies use the list ping instead...'; $pingJobs=@(); foreach($server in $countryCandidates){$server | Add-Member -NotePropertyName LocalPing -NotePropertyValue 999999 -Force; $pingClient=New-Object System.Net.NetworkInformation.Ping; try{$pingTask=$pingClient.SendPingAsync($server.IP,700); $pingJobs+= [PSCustomObject]@{Server=$server; Client=$pingClient; Task=$pingTask}} catch {$pingClient.Dispose()}}; $pingTasks=[System.Threading.Tasks.Task[]]@($pingJobs | ForEach-Object {$_.Task}); try{[System.Threading.Tasks.Task]::WaitAll($pingTasks,1000) | Out-Null} catch {}; foreach($job in $pingJobs){if($job.Task.IsCompleted -and -not $job.Task.IsFaulted){$reply=$job.Task.Result; if($reply.Status -eq [System.Net.NetworkInformation.IPStatus]::Success){$job.Server.LocalPing=[int]$reply.RoundtripTime}}; $job.Client.Dispose()}; $relaysForCountry=@($countryCandidates | Sort-Object @{Expression={$_.LocalPing}},@{Expression={[int]$_.Ping}}); Write-Host ''; for($i=0;$i -lt $relaysForCountry.Count;$i++){$s=$relaysForCountry[$i]; $localPingText='no ICMP reply'; if($s.LocalPing -lt 999999){$localPingText=$s.LocalPing.ToString()+' ms'}; $pingLine=($i+1).ToString()+'. '+$s.CountryLong+' | '+$s.IP+' | local ICMP '+$localPingText+' | VPN Gate ping '+$s.Ping+' ms | sessions '+$s.NumVpnSessions; Write-Host $pingLine; Add-Content -Path $logPath -Value ('PING: '+$pingLine)}; $pick=Read-Host 'Choose relay number'; if($pick -notmatch '^\d+$'){throw 'Invalid selection.'}; $n=[int]$pick; if($n -lt 1 -or $n -gt $relaysForCountry.Count){throw 'Selection is out of range.'}; $selected=$relaysForCountry[$n-1]; $attempts=@($selected)+@($relaysForCountry | Where-Object {$_.IP -ne $selected.IP} | Select-Object -First 2); $others=@(Get-VpnConnection -ErrorAction SilentlyContinue | Where-Object {$_.Name -like 'GameLoc-*'}); foreach($oldVpn in $others){& rasdial.exe $oldVpn.Name /disconnect | Out-Null}; $connected=$false; foreach($s in $attempts){$name='GameLoc-'+$s.CountryShort+'-'+($s.IP -replace '\.','-'); $old=Get-VpnConnection -Name $name -ErrorAction SilentlyContinue; if($old){Remove-VpnConnection -Name $name -Force -ErrorAction SilentlyContinue}; try{Add-VpnConnection -Name $name -ServerAddress $s.IP -TunnelType L2tp -L2tpPsk 'vpn' -AuthenticationMethod MSChapv2 -EncryptionLevel Optional -Force; Write-Host ('Connecting to '+$s.CountryLong+' ('+$s.IP+')...'); $dialOutput=& rasdial.exe $name 'vpn' 'vpn' 2>&1; $dialCode=$LASTEXITCODE; foreach($dialLine in $dialOutput){Write-Host $dialLine; Add-Content -Path $logPath -Value ('RASDIAL: '+$dialLine)}; if($dialCode -eq 0){$connected=$true; Add-Content -Path $logPath -Value ('CONNECTED: '+$s.CountryLong+' '+$s.IP); break}; Add-Content -Path $logPath -Value ('CONNECT FAILED: '+$s.CountryLong+' '+$s.IP+' exit='+$dialCode); Write-Host 'That relay failed; trying the next lowest-ping relay...'; & rasdial.exe $name /disconnect | Out-Null; Remove-VpnConnection -Name $name -Force -ErrorAction SilentlyContinue} catch {$connectError=$_.Exception.Message; Write-Host ('Relay setup failed: '+$connectError); Add-Content -Path $logPath -Value ('SETUP FAILED: '+$s.CountryLong+' '+$s.IP+' | '+$connectError)}}; if(-not $connected){throw 'Could not connect to the selected relay or the next two lowest-ping relays. See the log.'}; Write-Host ''; Write-Host 'Connected. If the relay drops during play, VPN Gate may have gone offline.'} catch {Write-Host ('ERROR: '+$_.Exception.Message); if($logPath){Write-Host ('Diagnostic log: '+$logPath)}; exit 1}"
echo.
pause
goto menu

:disconnect
cls
echo Disconnecting the connection created by this tool...
powershell.exe -NoProfile -Command "$p=@(Get-VpnConnection -ErrorAction SilentlyContinue | Where-Object {$_.Name -like 'GameLoc-*'}); if($p.Count -eq 0){Write-Host 'No GameLoc connection found.'; exit 0}; foreach($vpn in $p){Write-Host ('Disconnecting '+$vpn.Name); & rasdial.exe $vpn.Name /disconnect; if($LASTEXITCODE -ne 0){Write-Host ('Could not disconnect '+$vpn.Name)}}"
echo.
pause
goto menu
