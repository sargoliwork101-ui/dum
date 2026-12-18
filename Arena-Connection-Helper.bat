@echo off
setlocal EnableExtensions DisableDelayedExpansion
title Arena Breakout Infinite - Connection Helper
color 0B
set "PS_EXE=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if not exist "%PS_EXE%" set "PS_EXE=powershell.exe"

:MENU
cls
echo ============================================================
echo Arena Breakout: Infinite - connection helper
echo ============================================================
echo.
echo [1] Open the official Steam store page
echo [2] Compare Windows, Cloudflare, and Google DNS
echo [3] Temporarily use Cloudflare DNS on a selected adapter
echo [4] Temporarily use Google DNS on a selected adapter
echo [5] Restore the saved DNS settings
echo [6] Exit
echo.
echo DNS options only address name-resolution problems. They do not
echo change your public IP/location, proxy game traffic, or bypass
echo regional availability. DNS changes require Administrator rights.
echo.
choice /c 123456 /n /m "Choose an option: "
if errorlevel 6 goto END
if errorlevel 5 goto RESTORE_DNS
if errorlevel 4 goto USE_GOOGLE
if errorlevel 3 goto USE_CLOUDFLARE
if errorlevel 2 goto DIAGNOSE_DNS
if errorlevel 1 goto OPEN_STEAM
goto MENU

:OPEN_STEAM
start "" "https://store.steampowered.com/app/2073620/Arena_Breakout_Infinite/"
echo Opened the official Steam listing in your default browser.
echo If the game is available to your Steam account, install or launch it there.
pause
goto MENU

:DIAGNOSE_DNS
cls
echo Comparing DNS answers for the game website and Steam...
echo.
"%PS_EXE%" -NoLogo -NoProfile -Command "$domains=@('arenabreakoutinfinite.com','www.arenabreakoutinfinite.com','store.steampowered.com'); $resolvers=@(@{Name='Windows default';Server=$null},@{Name='Cloudflare';Server='1.1.1.1'},@{Name='Google';Server='8.8.8.8'}); foreach($domain in $domains){Write-Host '';Write-Host ('Domain: '+$domain);foreach($resolver in $resolvers){try{if($null -eq $resolver.Server){$records=Resolve-DnsName -Name $domain -Type A -DnsOnly -ErrorAction Stop}else{$records=Resolve-DnsName -Name $domain -Type A -Server $resolver.Server -DnsOnly -ErrorAction Stop};$ips=@($records|Where-Object{$_.Type -eq 'A' -and $_.IPAddress}|Select-Object -ExpandProperty IPAddress -Unique);if($ips.Count -gt 0){Write-Host ($resolver.Name+': OK -> '+($ips -join ', ')) -ForegroundColor Green}else{Write-Host ($resolver.Name+': no IPv4 address returned') -ForegroundColor Yellow}}catch{Write-Host ($resolver.Name+': FAILED -> '+$_.Exception.Message) -ForegroundColor Red}}};Write-Host '';Write-Host 'If a public resolver succeeds but Windows default fails, option 3 or 4 may help.';Write-Host 'DNS success does not prove game login works or change your public IP/location.'"
if errorlevel 1 echo DNS check could not complete. Confirm Windows PowerShell and Resolve-DnsName are available.
echo.
pause
goto MENU

:USE_CLOUDFLARE
set "DNS_PROVIDER=Cloudflare"
set "DNS_SERVERS=1.1.1.1,1.0.0.1"
goto APPLY_DNS

:USE_GOOGLE
set "DNS_PROVIDER=Google"
set "DNS_SERVERS=8.8.8.8,8.8.4.4"
goto APPLY_DNS

:APPLY_DNS
"%SystemRoot%\System32\fltmc.exe" >nul 2>&1
if errorlevel 1 goto ADMIN_REQUIRED
cls
echo This will change IPv4 DNS on one active physical network adapter.
echo Your current DNS mode and addresses are backed up for restoration.
echo.
"%PS_EXE%" -NoLogo -NoProfile -Command "$ErrorActionPreference='Stop';try{$principal=New-Object -TypeName System.Security.Principal.WindowsPrincipal -ArgumentList ([System.Security.Principal.WindowsIdentity]::GetCurrent());if(-not $principal.IsInRole([System.Security.Principal.WindowsBuiltInRole]::Administrator)){Write-Host 'Run this option as Administrator.' -ForegroundColor Red;exit 5};$root=Join-Path $env:LOCALAPPDATA 'Arena-Connection-Helper';$backup=Join-Path $root 'dns-backup.json';if(Test-Path -LiteralPath $backup){Write-Host 'A DNS backup already exists. Restore it with option 5 before making another change.' -ForegroundColor Yellow;exit 6};$adapters=@(Get-NetAdapter -Physical|Where-Object{$_.Status -eq 'Up'});if($adapters.Count -eq 0){Write-Host 'No active physical network adapter was found.' -ForegroundColor Red;exit 2};$adapters|Select-Object ifIndex,Name,InterfaceDescription,Status|Format-Table -AutoSize;$choice=Read-Host 'Enter the ifIndex for the adapter you use';$idx=0;if(-not [int]::TryParse($choice,[ref]$idx)){Write-Host 'That is not a valid interface index.' -ForegroundColor Red;exit 2};$adapter=$adapters|Where-Object{$_.ifIndex -eq $idx}|Select-Object -First 1;if(-not $adapter){Write-Host 'That index is not in the active-adapter list.' -ForegroundColor Red;exit 2};$old=Get-DnsClientServerAddress -InterfaceIndex $adapter.ifIndex -AddressFamily IPv4 -ErrorAction Stop;$regPath='HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\'+$adapter.InterfaceGuid.ToString('B');$reg=Get-ItemProperty -LiteralPath $regPath -ErrorAction SilentlyContinue;$oldStatic='';if($reg){$oldStatic=[string]$reg.NameServer};$wasStatic=-not [string]::IsNullOrWhiteSpace($oldStatic);Write-Host ('Adapter: '+$adapter.Name);if(@($old.ServerAddresses).Count){Write-Host ('Current IPv4 DNS: '+(@($old.ServerAddresses) -join ', '))}else{Write-Host 'Current IPv4 DNS: automatic / DHCP'};$confirm=Read-Host ('Type YES to use '+$env:DNS_PROVIDER+' DNS, or anything else to cancel');if($confirm -cne 'YES'){Write-Host 'Cancelled; no DNS changes were made.';exit 0};New-Item -Path $root -ItemType Directory -Force|Out-Null;$saved=[pscustomobject]@{InterfaceAlias=$adapter.Name;WasStatic=$wasStatic;ServerAddresses=@($old.ServerAddresses);SavedAt=(Get-Date).ToString('o')};$saved|ConvertTo-Json -Depth 4|Set-Content -LiteralPath $backup -Encoding UTF8;$servers=@($env:DNS_SERVERS -split ',');Set-DnsClientServerAddress -InterfaceIndex $adapter.ifIndex -ServerAddresses $servers -ErrorAction Stop;Clear-DnsClientCache;Write-Host ($env:DNS_PROVIDER+' DNS set to '+($servers -join ', ')+'.') -ForegroundColor Green;Write-Host 'The original DNS settings are saved. Use option 5 to restore them.';try{$answer=@(Resolve-DnsName -Name 'www.arenabreakoutinfinite.com' -Type A -DnsOnly -ErrorAction Stop|Where-Object{$_.Type -eq 'A'}|Select-Object -ExpandProperty IPAddress -Unique);if($answer.Count){Write-Host ('Game website DNS now resolves to: '+($answer -join ', ')) -ForegroundColor Green}else{Write-Host 'No IPv4 address was returned for the game website.' -ForegroundColor Yellow}}catch{Write-Host ('The game website still does not resolve: '+$_.Exception.Message) -ForegroundColor Yellow}}catch{Write-Host ('DNS update failed: '+$_.Exception.Message) -ForegroundColor Red;Write-Host 'If a backup was created, use option 5 to restore.';exit 1}"
if errorlevel 1 echo DNS change did not complete. Check the message above; restore from option 5 if a backup was created.
echo.
pause
goto MENU

:RESTORE_DNS
"%SystemRoot%\System32\fltmc.exe" >nul 2>&1
if errorlevel 1 goto ADMIN_REQUIRED
cls
echo Restoring the DNS settings saved by this helper...
echo.
"%PS_EXE%" -NoLogo -NoProfile -Command "$ErrorActionPreference='Stop';$backup=Join-Path (Join-Path $env:LOCALAPPDATA 'Arena-Connection-Helper') 'dns-backup.json';try{if(-not(Test-Path -LiteralPath $backup)){Write-Host 'No saved DNS backup was found.' -ForegroundColor Yellow;exit 2};$saved=Get-Content -LiteralPath $backup -Raw|ConvertFrom-Json;$adapter=Get-NetAdapter|Where-Object{$_.Name -eq $saved.InterfaceAlias}|Select-Object -First 1;if(-not $adapter){Write-Host ('Saved adapter is not present: '+$saved.InterfaceAlias) -ForegroundColor Red;exit 3};if([bool]$saved.WasStatic -and @($saved.ServerAddresses).Count -gt 0){Set-DnsClientServerAddress -InterfaceIndex $adapter.ifIndex -ServerAddresses @($saved.ServerAddresses) -ErrorAction Stop}else{Set-DnsClientServerAddress -InterfaceIndex $adapter.ifIndex -ResetServerAddresses -ErrorAction Stop};Clear-DnsClientCache;Remove-Item -LiteralPath $backup -Force;Write-Host ('Restored DNS settings for '+$saved.InterfaceAlias+'.') -ForegroundColor Green}catch{Write-Host ('DNS restore failed: '+$_.Exception.Message) -ForegroundColor Red;exit 1}"
if errorlevel 1 echo Restore did not complete. Check the error above; the backup file is kept unless restoration succeeded.
echo.
pause
goto MENU

:ADMIN_REQUIRED
echo.
echo Changing or restoring DNS requires Administrator rights.
echo Close this window, right-click Arena-Connection-Helper.bat, and choose Run as administrator.
echo.
pause
goto MENU

:END
endlocal
exit /b 0
