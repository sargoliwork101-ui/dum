@echo off
setlocal
set "GAMELOC_SELF=%~f0"
set "GAMELOC_LOG=%~dp0Game-VPN-Location-diagnostics.txt"
set "GAMELOC_CACHE=%~dp0Game-VPN-Location-ips.txt"
title Free Game Location Switcher

rem App logic stays embedded; transient OpenVPN profiles live in the user's temp folder and are cleaned on disconnect.
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -Command "$src=[IO.File]::ReadAllText($env:GAMELOC_SELF); $begin=[regex]::Match($src,'(?m)^::PS-BEGIN::\r?$'); if(-not $begin.Success){exit 1}; $tail=$src.Substring($begin.Index+$begin.Length); $end=[regex]::Match($tail,'(?m)^::PS-END::\r?$'); if(-not $end.Success){exit 1}; & ([scriptblock]::Create($tail.Substring(0,$end.Index)))"
goto :eof

::PS-BEGIN::
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$script:LogPath = $env:GAMELOC_LOG
$script:CachePath = $env:GAMELOC_CACHE
$script:OpenVpnStatePath = Join-Path $env:TEMP 'Game-VPN-Location-openvpn.json'
$script:OpenVpnExe = $null
$script:OpenVpnState = $null

function Write-Log([string]$Text) {
    try {
        $script:LogSequence++
        $elapsed = 'n/a'
        if ($script:RunStopwatch) { $elapsed = $script:RunStopwatch.Elapsed.TotalSeconds.ToString('F3', [Globalization.CultureInfo]::InvariantCulture) }
        $stamp = (Get-Date).ToString('o')
        Add-Content -LiteralPath $script:LogPath -Value ($stamp + ' [+' + $elapsed + 's #' + $script:LogSequence + '] ' + $Text) -Encoding UTF8
    } catch {}
}

function Start-Log {
    $script:RunId = [Guid]::NewGuid().ToString('N')
    $script:LogSequence = 0
    $script:RunStopwatch = [Diagnostics.Stopwatch]::StartNew()
    $isAdmin = Test-Administrator
    @(
        ('RunId: ' + $script:RunId),
        ('StartedLocal: ' + (Get-Date).ToString('o')),
        ('PowerShell: ' + $PSVersionTable.PSVersion),
        ('Windows: ' + [Environment]::OSVersion.Version),
        ('TimeZone: ' + [TimeZoneInfo]::Local.Id),
        ('TLS: ' + [Net.ServicePointManager]::SecurityProtocol),
        ('Administrator: ' + $isAdmin),
        ('LogSchema: 2 (timestamp + elapsed seconds + sequence)')
    ) | Set-Content -LiteralPath $script:LogPath -Encoding UTF8
    Write-Log 'SESSION START'
}

function Write-NetworkSnapshot([string]$Stage, [string]$VpnProfileName) {
    Write-Log ('NETWORK SNAPSHOT BEGIN: ' + $Stage)
    if ($VpnProfileName) {
        try {
            $vpn = Get-VpnConnection -Name $VpnProfileName -ErrorAction Stop
            Write-Log ('WINDOWS VPN STATE: stage=' + $Stage + ' name=' + $vpn.Name + ' status=' + $vpn.ConnectionStatus + ' type=' + $vpn.TunnelType + ' server=' + $vpn.ServerAddress + ' split=' + $vpn.SplitTunneling)
        } catch { Write-Log ('WINDOWS VPN STATE READ FAIL: ' + $Stage + ' | ' + $_.Exception.Message) }
    }
    try {
        $interfaces = @(Get-NetIPInterface -AddressFamily IPv4 -ErrorAction Stop | Where-Object { $_.ConnectionState -eq 'Connected' } | Sort-Object InterfaceMetric)
        foreach ($iface in $interfaces) {
            Write-Log ('IP INTERFACE: stage=' + $Stage + ' alias=' + $iface.InterfaceAlias + ' ifIndex=' + $iface.InterfaceIndex + ' metric=' + $iface.InterfaceMetric + ' dhcp=' + $iface.Dhcp)
        }
    } catch { Write-Log ('IP INTERFACE READ FAIL: ' + $Stage + ' | ' + $_.Exception.Message) }
    try {
        $routes = @(Get-NetRoute -AddressFamily IPv4 -ErrorAction Stop | Where-Object { $_.DestinationPrefix -eq '0.0.0.0/0' -or $_.DestinationPrefix -eq '0.0.0.0/1' -or $_.DestinationPrefix -eq '128.0.0.0/1' } | Sort-Object RouteMetric | Select-Object -First 12)
        if ($routes.Count -eq 0) { Write-Log ('IPv4 DEFAULT/SPLIT ROUTE: stage=' + $Stage + ' none returned') }
        foreach ($route in $routes) {
            $iface = Get-NetIPInterface -InterfaceIndex $route.InterfaceIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue | Select-Object -First 1
            $alias = if ($iface) { $iface.InterfaceAlias } else { 'unknown' }
            $ifMetric = if ($iface) { $iface.InterfaceMetric } else { 'unknown' }
            Write-Log ('IPv4 ROUTE: stage=' + $Stage + ' prefix=' + $route.DestinationPrefix + ' alias=' + $alias + ' ifIndex=' + $route.InterfaceIndex + ' nextHop=' + $route.NextHop + ' routeMetric=' + $route.RouteMetric + ' interfaceMetric=' + $ifMetric)
        }
    } catch { Write-Log ('IPv4 DEFAULT/SPLIT ROUTE READ FAIL: ' + $Stage + ' | ' + $_.Exception.Message) }
    try {
        $routes6 = @(Get-NetRoute -AddressFamily IPv6 -ErrorAction Stop | Where-Object { $_.DestinationPrefix -eq '::/0' } | Sort-Object RouteMetric | Select-Object -First 8)
        foreach ($route in $routes6) {
            $iface = Get-NetIPInterface -InterfaceIndex $route.InterfaceIndex -AddressFamily IPv6 -ErrorAction SilentlyContinue | Select-Object -First 1
            $alias = if ($iface) { $iface.InterfaceAlias } else { 'unknown' }
            Write-Log ('IPv6 DEFAULT ROUTE: stage=' + $Stage + ' alias=' + $alias + ' ifIndex=' + $route.InterfaceIndex + ' nextHop=' + $route.NextHop + ' routeMetric=' + $route.RouteMetric)
        }
        if ($routes6.Count -eq 0) { Write-Log ('IPv6 DEFAULT ROUTE: stage=' + $Stage + ' none returned') }
    } catch { Write-Log ('IPv6 DEFAULT ROUTE READ FAIL: ' + $Stage + ' | ' + $_.Exception.Message) }
    try {
        $dns = @(Get-DnsClientServerAddress -ErrorAction Stop | Where-Object { $_.ServerAddresses -and ($_.InterfaceAlias -match '(?i)vpn|wintun|tap|openvpn|gameloc' -or ($VpnProfileName -and $_.InterfaceAlias -eq $VpnProfileName)) })
        if ($dns.Count -eq 0) { Write-Log ('VPN DNS: stage=' + $Stage + ' no matching virtual-interface DNS entry') }
        foreach ($entry in $dns) { Write-Log ('VPN DNS: stage=' + $Stage + ' family=' + $entry.AddressFamily + ' alias=' + $entry.InterfaceAlias + ' servers=' + ($entry.ServerAddresses -join ',')) }
    } catch { Write-Log ('VPN DNS READ FAIL: ' + $Stage + ' | ' + $_.Exception.Message) }
    Write-Log ('NETWORK SNAPSHOT END: ' + $Stage)
}

function Write-RasDiagnostics([datetime]$Since, [string]$ServerIP) {
    Write-Log ('RAS EVENT SCAN: server=' + $ServerIP + ' since=' + $Since.ToString('o'))
    try {
        $events = @(Get-WinEvent -FilterHashtable @{ LogName = 'Microsoft-Windows-RasClient/Operational'; StartTime = $Since.AddSeconds(-2) } -MaxEvents 10 -ErrorAction Stop)
        foreach ($event in $events) {
            $message = ([string]$event.Message -replace '\r?\n', ' | ').Trim()
            if ($message.Length -gt 700) { $message = $message.Substring(0,700) }
            Write-Log ('RAS EVENT: time=' + $event.TimeCreated.ToString('o') + ' id=' + $event.Id + ' level=' + $event.LevelDisplayName + ' message=' + $message)
        }
        if ($events.Count -eq 0) { Write-Log 'RAS EVENT: none found in the interval' }
    } catch { Write-Log ('RAS EVENT READ FAIL: ' + $_.Exception.Message) }
}

function Convert-ServerCsv([string]$Content) {
    $lines = @($Content -split '\r?\n' | Where-Object { $_ -and $_ -notmatch '^\*' })
    if ($lines.Count -lt 2 -or $lines[0] -notmatch '^#?HostName,') { return @() }
    $data = @($lines | Where-Object { $_ -notmatch '^#' })
    $headers = @('HostName','IP','Score','Ping','Speed','CountryLong','CountryShort','NumVpnSessions','Uptime','TotalUsers','TotalTraffic','LogType','Operator','Message','OpenVPN_ConfigData_Base64')
    return @($data | ConvertFrom-Csv -Header $headers | Where-Object {
        $_.CountryLong -and $_.CountryShort -and
        $_.IP -match '^\d{1,3}(\.\d{1,3}){3}$' -and $_.Ping -match '^\d+$'
    })
}

function Get-LiveServerList {
    # Try more than one independent mirror/CDN route. Iran-side reachability
    # varies by ISP, so every attempt is logged on the user's own connection.
    $urls = @(
        'https://rainsstory.github.io/vpngate-mirror/api/iphone/',
        'https://cdn.jsdelivr.net/gh/GeorgeXie2333/vpngate-list-mirror@main/data/vpngate.csv',
        'https://fastly.jsdelivr.net/gh/GeorgeXie2333/vpngate-list-mirror@main/data/vpngate.csv',
        'https://raw.githubusercontent.com/GeorgeXie2333/vpngate-list-mirror/main/data/vpngate.csv',
        'https://cdn.jsdelivr.net/gh/AbolDev/vpngate-mirror@main/vpngate.csv',
        'https://fastly.jsdelivr.net/gh/AbolDev/vpngate-mirror@main/vpngate.csv',
        'https://raw.githubusercontent.com/AbolDev/vpngate-mirror/main/vpngate.csv',
        'https://cdn.jsdelivr.net/gh/ezedin63/vpngate-mirror@main/data/vpngate.csv',
        'https://fastly.jsdelivr.net/gh/ezedin63/vpngate-mirror@main/data/vpngate.csv',
        'https://raw.githubusercontent.com/ezedin63/vpngate-mirror/main/data/vpngate.csv',
        'https://www.vpngate.net/api/iphone/'
    )
    $merged = @{}
    $workingSources = @()
    foreach ($url in $urls) {
        # Probe every source so the diagnostic log shows which hosts this
        # particular network can reach; use short per-site timeouts.
        $timeout = 4
        if ($url -eq $urls[$urls.Count - 1]) { $timeout = 3 }
        Write-Host ('Checking list source: ' + $url) -ForegroundColor Cyan
        $sourceTimer = [Diagnostics.Stopwatch]::StartNew()
        Write-Log ('LIST TRY: ' + $url + ' | timeoutSeconds=' + $timeout)
        try {
            $response = Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec $timeout
            $httpStatus = [int]$response.StatusCode
            $bodyBytes = [int64]$response.RawContentLength
            $rows = @(Convert-ServerCsv $response.Content)
            if ($rows.Count -gt 0) {
                $workingSources += $url
                foreach ($row in $rows) {
                    if (-not $merged.ContainsKey($row.IP) -or [int]$row.Ping -lt [int]$merged[$row.IP].Ping) {
                        $merged[$row.IP] = $row
                    }
                }
                Write-Host ('Source reachable; parsed ' + $rows.Count + ' entries.') -ForegroundColor Green
                $sourceTimer.Stop()
                Write-Log ('LIST OK: ' + $url + ' | http=' + $httpStatus + ' | bytes=' + $bodyBytes + ' | rows=' + $rows.Count + ' | elapsedMs=' + $sourceTimer.ElapsedMilliseconds)
            } else {
                $sourceTimer.Stop()
                Write-Host 'Source responded, but did not contain a valid server list.' -ForegroundColor Yellow
                Write-Log ('LIST EMPTY/INVALID: ' + $url + ' | http=' + $httpStatus + ' | bytes=' + $bodyBytes + ' | elapsedMs=' + $sourceTimer.ElapsedMilliseconds)
            }
        } catch {
            $sourceTimer.Stop()
            $detail = $_.Exception.GetType().FullName + ': ' + $_.Exception.Message
            if ($_.Exception.InnerException) { $detail += ' | Inner: ' + $_.Exception.InnerException.Message }
            Write-Host ('List source unavailable: ' + $_.Exception.Message) -ForegroundColor DarkYellow
            Write-Log ('LIST FAIL: ' + $url + ' | elapsedMs=' + $sourceTimer.ElapsedMilliseconds + ' | ' + $detail)
        }
    }
    if ($merged.Count -gt 0) {
        Write-Host ('Reachable list sources: ' + $workingSources.Count + ' / ' + $urls.Count) -ForegroundColor Green
        Write-Host ('Unique server IPs combined: ' + $merged.Count) -ForegroundColor Cyan
        Write-Log ('LIST SOURCES REACHABLE: ' + $workingSources.Count + '/' + $urls.Count + ' | ' + ($workingSources -join '; '))
        return [pscustomobject]@{ Servers = @($merged.Values); Source = ($workingSources -join '; '); Sources = $workingSources }
    }
    return $null
}

function Read-SavedServers {
    if (-not (Test-Path -LiteralPath $script:CachePath)) { return @() }
    try {
        return @((Import-Csv -LiteralPath $script:CachePath -Delimiter "`t") | Where-Object {
            $_.CountryLong -and $_.CountryShort -and $_.IP -match '^(?:25[0-5]|2[0-4]\d|1?\d?\d)(?:\.(?:25[0-5]|2[0-4]\d|1?\d?\d)){3}$'
        })
    } catch {
        Write-Log ('CACHE READ FAIL: ' + $_.Exception.Message)
        return @()
    }
}

function Write-SavedServers($Items) {
    $rows = @($Items | Where-Object { $_.IP } | Sort-Object IP -Unique | Select-Object CountryLong,CountryShort,IP,Ping,NumVpnSessions,CheckType,VerifiedUtc,OpenVPN_ConfigData_Base64)
    if ($rows.Count -gt 0) {
        $rows | Export-Csv -LiteralPath $script:CachePath -Delimiter "`t" -NoTypeInformation -Encoding UTF8
    } else {
        'CountryLong`tCountryShort`tIP`tPing`tNumVpnSessions`tCheckType`tVerifiedUtc`tOpenVPN_ConfigData_Base64' | Set-Content -LiteralPath $script:CachePath -Encoding UTF8
    }
}

function Clear-CachedOpenVpnProfiles {
    try {
        $saved = @(Read-SavedServers)
        $withProfiles = @($saved | Where-Object { $_.OpenVPN_ConfigData_Base64 })
        if ($withProfiles.Count -eq 0) { Write-Log 'CACHE CLEANUP: no saved OpenVPN profile data to clear'; return }
        foreach ($entry in $saved) { $entry.OpenVPN_ConfigData_Base64 = '' }
        Write-SavedServers $saved
        Write-Log ('CACHE CLEANUP: removed embedded OpenVPN profile data from ' + $withProfiles.Count + ' saved IP entries; IP list retained')
    } catch { Write-Log ('CACHE CLEANUP FAIL: ' + $_.Exception.Message) }
}

function Save-VerifiedServer($Server) {
    try {
        $previous = @(Read-SavedServers | Where-Object { $_.IP -eq $Server.IP } | Select-Object -First 1)
        $profileData = $Server.OpenVPN_ConfigData_Base64
        if (-not $profileData -and $previous.Count -gt 0) { $profileData = $previous[0].OpenVPN_ConfigData_Base64 }
        $saved = @(Read-SavedServers | Where-Object { $_.IP -ne $Server.IP })
        $entry = [pscustomobject]@{
            CountryLong = $Server.CountryLong
            CountryShort = $Server.CountryShort
            IP = $Server.IP
            Ping = $Server.Ping
            NumVpnSessions = $Server.NumVpnSessions
            CheckType = 'VPN_DATA'
            VerifiedUtc = (Get-Date).ToUniversalTime().ToString('o')
            OpenVPN_ConfigData_Base64 = $profileData
        }
        Write-SavedServers (@($saved) + @($entry))
        Write-Log ('CACHE VERIFIED: ' + $Server.CountryLong + ' ' + $Server.IP)
    } catch { Write-Log ('CACHE WRITE FAIL: ' + $_.Exception.Message) }
}

function Save-IcmpResponders($Items) {
    $byIp = @{}
    foreach ($old in @(Read-SavedServers)) { $byIp[$old.IP] = $old }
    foreach ($server in $Items) {
        $kind = 'ICMP'
        $profileData = $server.OpenVPN_ConfigData_Base64
        if ($byIp.ContainsKey($server.IP)) {
            if ($byIp[$server.IP].CheckType -eq 'VPN_DATA') { $kind = 'VPN_DATA' }
            if (-not $profileData) { $profileData = $byIp[$server.IP].OpenVPN_ConfigData_Base64 }
        }
        $byIp[$server.IP] = [pscustomobject]@{
            CountryLong = $server.CountryLong
            CountryShort = $server.CountryShort
            IP = $server.IP
            Ping = $server.Ping
            NumVpnSessions = $server.NumVpnSessions
            CheckType = $kind
            VerifiedUtc = (Get-Date).ToUniversalTime().ToString('o')
            OpenVPN_ConfigData_Base64 = $profileData
        }
    }
    Write-SavedServers @($byIp.Values)
    Write-Log ('CACHE ICMP RESPONDERS: ' + $Items.Count)
}

function Remove-CachedIps([string[]]$Ips) {
    $remove = @{}
    foreach ($ip in $Ips) { if ($ip) { $remove[$ip] = $true } }
    $saved = @(Read-SavedServers | Where-Object { -not $remove.ContainsKey($_.IP) })
    Write-SavedServers $saved
    Write-Log ('CACHE PRUNED: ' + ($remove.Keys -join ', '))
}

function Measure-LocalPing($Servers) {
    $items = @($Servers)
    foreach ($server in $items) {
        $server | Add-Member -NotePropertyName LocalPing -NotePropertyValue 999999 -Force
    }
    # Bound concurrency so checking a large saved list does not launch thousands
    # of simultaneous ICMP requests or exhaust sockets on the user's machine.
    $batchSize = 64
    for ($offset = 0; $offset -lt $items.Count; $offset += $batchSize) {
        $jobs = @()
        $limit = [Math]::Min($offset + $batchSize, $items.Count)
        for ($i = $offset; $i -lt $limit; $i++) {
            $client = New-Object System.Net.NetworkInformation.Ping
            try {
                $task = $client.SendPingAsync([string]$items[$i].IP, 700)
                $jobs += [pscustomobject]@{ Server = $items[$i]; Client = $client; Task = $task }
            } catch { $client.Dispose() }
        }
        $tasks = [System.Threading.Tasks.Task[]]@($jobs | ForEach-Object { $_.Task })
        try { [System.Threading.Tasks.Task]::WaitAll($tasks, 1500) | Out-Null } catch {}
        foreach ($job in $jobs) {
            if ($job.Task.IsCompleted -and -not $job.Task.IsFaulted -and -not $job.Task.IsCanceled) {
                try {
                    $reply = $job.Task.Result
                    if ($reply.Status -eq [System.Net.NetworkInformation.IPStatus]::Success) {
                        $job.Server.LocalPing = [int]$reply.RoundtripTime
                    }
                } catch {}
            }
            $job.Client.Dispose()
        }
    }
    return @($items)
}

function Test-RelayData {
    $lastError = 'No probe returned data.'
    $allProbesTimer = [Diagnostics.Stopwatch]::StartNew()
    $targets = @(
        'https://speed.cloudflare.com/__down?bytes=65536',
        'https://www.msftconnecttest.com/connecttest.txt',
        'https://example.com/'
    )
    foreach ($url in $targets) {
        $probeTimer = [Diagnostics.Stopwatch]::StartNew()
        Write-Log ('DATA PROBE TRY: ' + $url)
        try {
            $request = [System.Net.HttpWebRequest]::Create($url)
            $request.Timeout = 6000
            $request.ReadWriteTimeout = 6000
            $response = $request.GetResponse()
            $statusCode = [int]$response.StatusCode
            $stream = $response.GetResponseStream()
            $buffer = New-Object byte[] 1
            $read = $stream.Read($buffer, 0, 1)
            $stream.Close()
            $response.Close()
            $probeTimer.Stop()
            if ($read -gt 0) {
                $allProbesTimer.Stop()
                Write-Log ('DATA PROBE OK: ' + $url + ' | http=' + $statusCode + ' | elapsedMs=' + $probeTimer.ElapsedMilliseconds + ' | totalProbeElapsedMs=' + $allProbesTimer.ElapsedMilliseconds + ' | bytesRead=1')
                return [pscustomobject]@{ Ok = $true; Target = $url; Error = ''; ElapsedMs = $allProbesTimer.ElapsedMilliseconds }
            }
            $lastError = 'Empty response from ' + $url
            Write-Log ('DATA PROBE EMPTY: ' + $url + ' | http=' + $statusCode + ' | elapsedMs=' + $probeTimer.ElapsedMilliseconds)
        } catch {
            $probeTimer.Stop()
            $lastError = $_.Exception.Message
            Write-Log ('DATA PROBE FAIL: ' + $url + ' | elapsedMs=' + $probeTimer.ElapsedMilliseconds + ' | ' + $lastError)
        }
    }
    $allProbesTimer.Stop()
    Write-Log ('DATA PROBE SET FAILED: all targets exhausted | totalProbeElapsedMs=' + $allProbesTimer.ElapsedMilliseconds + ' | lastError=' + $lastError)
    return [pscustomobject]@{ Ok = $false; Target = ''; Error = $lastError; ElapsedMs = $allProbesTimer.ElapsedMilliseconds }
}

function Find-OpenVpnExecutable {
    $candidates = @()
    if ($env:ProgramFiles) { $candidates += (Join-Path $env:ProgramFiles 'OpenVPN\bin\openvpn.exe') }
    if (${env:ProgramFiles(x86)}) { $candidates += (Join-Path ${env:ProgramFiles(x86)} 'OpenVPN\bin\openvpn.exe') }
    foreach ($candidate in $candidates) {
        if ($candidate -and (Test-Path -LiteralPath $candidate)) { return (Resolve-Path -LiteralPath $candidate).Path }
    }
    return $null
}

function Log-OpenVpnClientInfo([string]$Executable) {
    try {
        $info = [Diagnostics.FileVersionInfo]::GetVersionInfo($Executable)
        Write-Log ('OPENVPN CLIENT: path=' + $Executable + ' | fileVersion=' + $info.FileVersion + ' | productVersion=' + $info.ProductVersion)
    } catch { Write-Log ('OPENVPN CLIENT VERSION READ FAIL: ' + $_.Exception.Message) }
}

function Test-Administrator {
    try {
        $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
        $principal = [Security.Principal.WindowsPrincipal]::new($identity)
        return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    } catch { return $false }
}

function Request-OpenVpnElevation {
    if (Test-Administrator) { return $true }
    if ($env:GAMELOC_ELEVATED_RELAUNCH -eq '1') {
        Write-Host 'The elevated BAT window did not start with administrator rights.' -ForegroundColor Red
        return $false
    }
    $answer = Read-Host 'OpenVPN needs administrator rights for its network adapter. Restart this BAT once as administrator? (Y/N)'
    if ($answer -notmatch '^(?i:y|yes)$') { return $false }
    try {
        $env:GAMELOC_ELEVATED_RELAUNCH = '1'
        Start-Process -FilePath $env:GAMELOC_SELF -Verb RunAs -ErrorAction Stop
        Write-Host 'An elevated BAT window has opened. Select option 1 there to continue.' -ForegroundColor Green
        exit 0
    } catch {
        Write-Host ('Could not relaunch as administrator: ' + $_.Exception.Message) -ForegroundColor Red
        return $false
    }
}

function Install-OpenVpnOfficialMsi {
    $manifestRoot = 'https://api.github.com/repos/microsoft/winget-pkgs/contents/manifests/o/OpenVPNTechnologies/OpenVPN'
    $msiPath = Join-Path $env:TEMP ('GameLoc-OpenVPN-Installer-' + [Guid]::NewGuid().ToString('N') + '.msi')
    try {
        if (-not [Environment]::Is64BitOperatingSystem) { throw 'The direct-install fallback currently supports 64-bit Windows only.' }
        Write-Host 'Resolving the current OpenVPN Community x64 installer from the official WinGet manifest...' -ForegroundColor Cyan
        $manifestEntries = @(Invoke-RestMethod -Uri $manifestRoot -TimeoutSec 25 -Headers @{ 'User-Agent' = 'Game-VPN-Location' } -ErrorAction Stop)
        $versionNames = @($manifestEntries | Where-Object { $_.type -eq 'dir' -and $_.name -is [string] -and $_.name -match '^\d+(?:\.\d+)+$' } | ForEach-Object { [string]$_.name })
        $versionRecords = @()
        foreach ($versionName in $versionNames) {
            try {
                $versionRecords += [pscustomobject]@{ Name = $versionName; SortVersion = [version]::Parse($versionName) }
            } catch { Write-Log ('OPENVPN VERSION SKIP: invalid version string=' + [string]$versionName) }
        }
        $latest = $versionRecords | Sort-Object -Property SortVersion -Descending | Select-Object -First 1
        if (-not $latest) { throw 'No valid OpenVPN version directory was returned by GitHub.' }
        $version = [string]$latest.Name
        $manifestUrl = 'https://raw.githubusercontent.com/microsoft/winget-pkgs/master/manifests/o/OpenVPNTechnologies/OpenVPN/' + $version + '/OpenVPNTechnologies.OpenVPN.installer.yaml'
        $manifest = (Invoke-WebRequest -Uri $manifestUrl -UseBasicParsing -TimeoutSec 25 -ErrorAction Stop).Content
        $installerMatch = [regex]::Match($manifest, '(?ms)- Architecture: x64\s+InstallerUrl:\s*(https://\S+)\s+InstallerSha256:\s*([A-Fa-f0-9]{64})')
        if (-not $installerMatch.Success) { throw 'The x64 installer URL/SHA256 entry could not be parsed from the official manifest.' }
        $installerUrl = [string]$installerMatch.Groups[1].Value
        $expectedHash = [string]$installerMatch.Groups[2].Value.ToUpperInvariant()
        $uri = [uri]$installerUrl
        if ($uri.Scheme -ne 'https' -or $uri.Host -ne 'swupdate.openvpn.org') { throw ('Refusing installer URL outside the official OpenVPN download host: ' + $installerUrl) }
        Write-Log ('OPENVPN DIRECT INSTALL: version=' + $version + ' | url=' + $installerUrl)
        Write-Host ('Downloading official OpenVPN Community ' + $version + ' MSI; verifying its manifest SHA256...') -ForegroundColor Cyan
        Invoke-WebRequest -Uri $installerUrl -UseBasicParsing -OutFile $msiPath -TimeoutSec 120 -ErrorAction Stop
        $actualHash = (Get-FileHash -LiteralPath $msiPath -Algorithm SHA256 -ErrorAction Stop).Hash.ToUpperInvariant()
        if ($actualHash -ne $expectedHash) { throw ('Installer SHA256 mismatch. Expected ' + $expectedHash + ', received ' + $actualHash) }
        Write-Log ('OPENVPN DIRECT INSTALL HASH OK: version=' + $version + ' | sha256=' + $actualHash)
        $msiexec = Join-Path $env:SystemRoot 'System32\msiexec.exe'
        $arguments = '/i "' + $msiPath + '" /qn /norestart'
        $process = Start-Process -FilePath $msiexec -ArgumentList $arguments -Wait -PassThru -WindowStyle Hidden -ErrorAction Stop
        Write-Log ('OPENVPN DIRECT MSI EXIT: ' + $process.ExitCode)
        if ($process.ExitCode -notin @(0, 3010)) { throw ('Official MSI returned exit code ' + $process.ExitCode) }
        Start-Sleep -Seconds 2
        $exe = Find-OpenVpnExecutable
        if (-not $exe) { throw 'MSI completed but openvpn.exe was not found in the standard install paths.' }
        Log-OpenVpnClientInfo $exe
        Write-Host ('OpenVPN Community installed and verified: ' + $exe) -ForegroundColor Green
        return $exe
    } catch {
        Write-Log ('OPENVPN DIRECT INSTALL FAIL: ' + $_.Exception.Message)
        Write-Host ('Official direct install failed: ' + $_.Exception.Message) -ForegroundColor Red
        return $null
    } finally {
        Remove-Item -LiteralPath $msiPath -Force -ErrorAction SilentlyContinue
    }
}

function Ensure-OpenVpnExecutable {
    $exe = Find-OpenVpnExecutable
    if (-not $exe) {
        Write-Host 'OpenVPN Community is not installed.' -ForegroundColor Yellow
        $answer = Read-Host 'Install the official free OpenVPN Community client using winget? (Y/N)'
        if ($answer -notmatch '^(?i:y|yes)$') { return $null }
    }
    if (-not (Request-OpenVpnElevation)) { return $null }
    if ($exe) { Log-OpenVpnClientInfo $exe; return $exe }

    $winget = Get-Command winget.exe -ErrorAction SilentlyContinue
    if (-not $winget) {
        Write-Host 'winget was not found. Install OpenVPN Community from https://openvpn.net/community-downloads/ and run this BAT again.' -ForegroundColor Red
        Write-Log 'OPENVPN INSTALL: winget.exe not found'
        return $null
    }
    Write-Host 'Installing OpenVPN Community. Windows may request administrator approval...' -ForegroundColor Cyan
    Write-Log 'OPENVPN INSTALL: winget install OpenVPNTechnologies.OpenVPN'
    $installOutput = @(& $winget.Source install --id OpenVPNTechnologies.OpenVPN --exact --source winget --accept-source-agreements --accept-package-agreements 2>&1)
    $installCode = $LASTEXITCODE
    foreach ($line in $installOutput) { Write-Log ('WINGET: ' + ([string]$line).Trim()) }
    Write-Log ('OPENVPN INSTALL EXIT: ' + $installCode)
    if ($installCode -ne 0) {
        $hexBytes = [BitConverter]::GetBytes([int]$installCode)
        $hexUnsigned = [BitConverter]::ToUInt32($hexBytes, 0)
        $hexCode = '0x' + $hexUnsigned.ToString('X8')
        Write-Host ('WinGet installation failed (exit ' + $installCode + ', ' + $hexCode + ').') -ForegroundColor Red
        $directAnswer = Read-Host 'Try the official OpenVPN x64 MSI directly, validating its SHA256 against the WinGet GitHub manifest? (Y/N)'
        if ($directAnswer -match '^(?i:y|yes)$') { return (Install-OpenVpnOfficialMsi) }
        return $null
    }
    Start-Sleep -Seconds 2
    $exe = Find-OpenVpnExecutable
    if (-not $exe) {
        Write-Host 'WinGet reported success, but openvpn.exe was not found.' -ForegroundColor Red
        $directAnswer = Read-Host 'Try the official OpenVPN x64 MSI directly and verify its SHA256? (Y/N)'
        if ($directAnswer -match '^(?i:y|yes)$') { return (Install-OpenVpnOfficialMsi) }
        return $null
    }
    Write-Host ('OpenVPN ready: ' + $exe) -ForegroundColor Green
    Log-OpenVpnClientInfo $exe
    return $exe
}

function Get-UsableOpenVpnExecutable($Result) {
    foreach ($candidate in @($Result)) {
        if ($candidate -is [string] -and -not [string]::IsNullOrWhiteSpace($candidate)) {
            $candidatePath = $candidate.Trim()
            if (Test-Path -LiteralPath $candidatePath -PathType Leaf) {
                return (Resolve-Path -LiteralPath $candidatePath).Path
            }
        }
    }
    return $null
}

function Set-L2tpNatTCompatibility {
    $path = 'HKLM:\SYSTEM\CurrentControlSet\Services\PolicyAgent'
    $name = 'AssumeUDPEncapsulationContextOnSendRule'
    try {
        $existing = Get-ItemProperty -LiteralPath $path -Name $name -ErrorAction SilentlyContinue
        $oldValue = if ($existing) { [int]$existing.$name } else { 0 }
        if ($oldValue -eq 2) {
            Write-Log 'L2TP NAT-T SETTING: already set to 2'
            return [pscustomobject]@{ Ok = $true; Changed = $false; Error = '' }
        }
        New-ItemProperty -LiteralPath $path -Name $name -Value 2 -PropertyType DWord -Force -ErrorAction Stop | Out-Null
        Write-Log ('L2TP NAT-T SETTING CHANGED: old=' + $oldValue + ' new=2 path=' + $path)
        return [pscustomobject]@{ Ok = $true; Changed = $true; Error = '' }
    } catch {
        Write-Log ('L2TP NAT-T SETTING FAIL: ' + $_.Exception.Message)
        return [pscustomobject]@{ Ok = $false; Changed = $false; Error = $_.Exception.Message }
    }
}

function Start-OpenVpnRelay($Server, [string]$Executable) {
    if (-not $Executable -or -not (Test-Path -LiteralPath $Executable -PathType Leaf)) {
        return [pscustomobject]@{ Ok = $false; Error = 'OpenVPN executable was not found after installation/check: ' + $Executable; State = $null }
    }
    $encoded = [string]$Server.OpenVPN_ConfigData_Base64
    if (-not $encoded) { return [pscustomobject]@{ Ok = $false; Error = 'This saved entry has no OpenVPN profile; refresh the online list first.'; State = $null } }
    try {
        $bytes = [Convert]::FromBase64String($encoded)
        if ($bytes.Length -gt 1000000) { throw 'OpenVPN profile is unexpectedly large.' }
        $configText = [Text.Encoding]::UTF8.GetString($bytes)
    } catch { return [pscustomobject]@{ Ok = $false; Error = 'Invalid OpenVPN profile: ' + $_.Exception.Message; State = $null } }
    if ($configText -match "`0" -or $configText -notmatch '(?im)^\s*client\s*$') {
        return [pscustomobject]@{ Ok = $false; Error = 'OpenVPN profile failed basic validation.'; State = $null }
    }

    $safeLines = @()
    $remoteCount = 0
    $remotePort = ''
    $remoteProtocol = 'unspecified'
    $dangerous = '^\s*(?:up|down|plugin|script-security|config|management|cd|askpass|route-up|route-pre-down|ipchange|tls-verify|client-connect|client-disconnect|learn-address|daemon|service|writepid)\b'
    foreach ($line in ($configText -split '\r?\n')) {
        if ($line -match '^\s*[#;]') { $safeLines += $line; continue }
        if ($line -match $dangerous) {
            return [pscustomobject]@{ Ok = $false; Error = 'Profile contains a blocked executable or management directive: ' + $line.Trim(); State = $null }
        }
        if ($line -match '^\s*remote\s+') {
            $remoteMatch = [regex]::Match($line, '^\s*remote\s+(\S+)\s+(\d+)(?:\s+\S+)?\s*$')
            if (-not $remoteMatch.Success) {
                return [pscustomobject]@{ Ok = $false; Error = 'Profile has an invalid remote endpoint.'; State = $null }
            }
            if ($remoteMatch.Groups[1].Value -ne [string]$Server.IP) {
                return [pscustomobject]@{ Ok = $false; Error = 'Profile remote does not match the selected IP.'; State = $null }
            }
            $remoteCount++
            if (-not $remotePort) { $remotePort = $remoteMatch.Groups[2].Value }
            $safeLines += $line
            continue
        }
        # Replace external paths/options that could bypass our local credential/log handling.
        if ($line -match '^\s*(?:auth-user-pass|verb|log|log-append|status|resolv-retry|connect-timeout|connect-retry|connect-retry-max)\b') { continue }
        if ($line -match '^\s*(?:ca|cert|key|pkcs12|tls-auth|tls-crypt|crl-verify|dh)\s+\S+') {
            return [pscustomobject]@{ Ok = $false; Error = 'Profile references an external key/certificate file; only self-contained VPN Gate profiles are accepted.'; State = $null }
        }
        $safeLines += $line
    }
    if ($remoteCount -eq 0) { return [pscustomobject]@{ Ok = $false; Error = 'Profile contains no validated remote endpoint.'; State = $null } }
    $protoMatch = [regex]::Match($configText, '(?im)^\s*proto\s+(\S+)')
    if ($protoMatch.Success) { $remoteProtocol = $protoMatch.Groups[1].Value }
    Write-Log ('OPENVPN CONFIG SUMMARY: ip=' + $Server.IP + ' | protocol=' + $remoteProtocol + ' | port=' + $remotePort + ' | profileBytes=' + $bytes.Length)

    $runtimeDir = Join-Path $env:TEMP ('GameLoc-OpenVPN-' + [Guid]::NewGuid().ToString('N'))
    try {
        New-Item -ItemType Directory -Path $runtimeDir -Force | Out-Null
        $configPath = Join-Path $runtimeDir 'relay.ovpn'
        $authPath = Join-Path $runtimeDir 'auth.txt'
        $logPath = Join-Path $runtimeDir 'openvpn.log'
        $safeLines += ('auth-user-pass "' + $authPath + '"')
        $safeLines += 'auth-nocache'
        $safeLines += 'resolv-retry 5'
        $safeLines += 'connect-timeout 10'
        $safeLines += 'connect-retry 3 3'
        $safeLines += 'connect-retry-max 1'
        $safeLines += 'verb 3'
        $safeLines += ('log "' + $logPath + '"')
        $utf8NoBom = [System.Text.UTF8Encoding]::new($false)
        [IO.File]::WriteAllText($configPath, ($safeLines -join "`r`n"), $utf8NoBom)
        [IO.File]::WriteAllText($authPath, "vpn`r`nvpn`r`n", $utf8NoBom)
        $arguments = '--config "' + $configPath + '"'
        Write-Host 'Starting OpenVPN. Approve the Windows administrator prompt if shown...' -ForegroundColor Cyan
        Write-Log ('OPENVPN START: ' + $Server.IP + ' | profile=' + $configPath)
        $openVpnTimer = [Diagnostics.Stopwatch]::StartNew()
        $process = Start-Process -FilePath $Executable -ArgumentList $arguments -PassThru -WindowStyle Hidden -ErrorAction Stop
    } catch {
        if ($openVpnTimer) { $openVpnTimer.Stop(); Write-Log ('OPENVPN SPAWN FAIL: elapsedMs=' + $openVpnTimer.ElapsedMilliseconds + ' | ' + $_.Exception.Message) }
        try { Remove-Item -LiteralPath $runtimeDir -Recurse -Force -ErrorAction SilentlyContinue } catch {}
        return [pscustomobject]@{ Ok = $false; Error = 'Could not start OpenVPN: ' + $_.Exception.Message; State = $null }
    }

    $ready = $false
    $errorText = ''
    for ($second = 1; $second -le 30; $second++) {
        $process.Refresh()
        if ($process.HasExited) {
            $errorText = 'OpenVPN process exited with code ' + $process.ExitCode
            if (Test-Path -LiteralPath $logPath) {
                try {
                    $earlyLog = Get-Content -LiteralPath $logPath -Tail 30
                    $fatalLine = $earlyLog | Where-Object { $_ -match 'AUTH_FAILED|Options error|Cannot open TUN|Failed to open TUN|Exiting due to fatal error' } | Select-Object -Last 1
                    if ($fatalLine) { $errorText = [string]$fatalLine }
                } catch {}
            }
            break
        }
        if (Test-Path -LiteralPath $logPath) {
            try { $logText = [IO.File]::ReadAllText($logPath) } catch { $logText = '' }
            if ($logText -match 'Initialization Sequence Completed') { $ready = $true; break }
            if ($logText -match 'AUTH_FAILED|Options error:|Exiting due to fatal error|Cannot open TUN|Failed to open TUN') {
                $errorText = ($Matches[0] + ' (see diagnostics and temporary OpenVPN log)')
                break
            }
        }
        if (($second % 5) -eq 0) { Write-Host ('Waiting for OpenVPN handshake... ' + $second + 's') -ForegroundColor DarkCyan }
        Start-Sleep -Seconds 1
    }
    $openVpnTimer.Stop()
    if (-not $ready) {
        if (-not $errorText) { $errorText = 'OpenVPN handshake timed out after 30 seconds.' }
        Write-Log ('OPENVPN HANDSHAKE FAILED: ' + $Server.IP + ' | elapsedMs=' + $openVpnTimer.ElapsedMilliseconds + ' | ' + $errorText)
        try { Stop-Process -Id $process.Id -Force -ErrorAction SilentlyContinue } catch {}
        if (Test-Path -LiteralPath $logPath) {
            try { Get-Content -LiteralPath $logPath -Tail 12 | ForEach-Object { Write-Log ('OPENVPN: ' + $_) } } catch {}
        }
        Write-Log ('OPENVPN FAIL: ' + $Server.IP + ' | ' + $errorText)
        try { Remove-Item -LiteralPath $runtimeDir -Recurse -Force -ErrorAction SilentlyContinue } catch {}
        return [pscustomobject]@{ Ok = $false; Error = $errorText; State = $null }
    }

    $state = [pscustomobject]@{
        ProcessId = [int]$process.Id
        Executable = $Executable
        ConfigPath = $configPath
        AuthPath = $authPath
        LogPath = $logPath
        RuntimeDir = $runtimeDir
        ServerIP = [string]$Server.IP
    }
    try { $state | ConvertTo-Json | Set-Content -LiteralPath $script:OpenVpnStatePath -Encoding UTF8 } catch { Write-Log ('OPENVPN STATE SAVE FAIL: ' + $_.Exception.Message) }
    $script:OpenVpnState = $state
    $script:OpenVpnProcess = $process
    Write-Log ('OPENVPN HANDSHAKE READY: ' + $Server.IP + ' | elapsedMs=' + $openVpnTimer.ElapsedMilliseconds + ' | pid=' + $process.Id)
    Write-OpenVpnLogTail $state
    return [pscustomobject]@{ Ok = $true; Error = ''; State = $state }
}

function Get-SavedOpenVpnState {
    if (-not (Test-Path -LiteralPath $script:OpenVpnStatePath)) { return $null }
    try { $state = Get-Content -LiteralPath $script:OpenVpnStatePath -Raw | ConvertFrom-Json } catch { return $null }
    if (-not $state.ProcessId -or -not $state.ConfigPath) { return $null }
    try {
        $proc = Get-Process -Id ([int]$state.ProcessId) -ErrorAction Stop
        if ($proc.ProcessName -ne 'openvpn') { return $null }
        $procInfo = Get-CimInstance Win32_Process -Filter ('ProcessId = ' + [int]$state.ProcessId) -ErrorAction Stop
        if (-not $procInfo.CommandLine -or $procInfo.CommandLine.IndexOf([string]$state.ConfigPath, [StringComparison]::OrdinalIgnoreCase) -lt 0) { return $null }
        return $state
    } catch { return $null }
}

function Test-OpenVpnActive($State) {
    if (-not $State) { return $false }
    try {
        $proc = Get-Process -Id ([int]$State.ProcessId) -ErrorAction Stop
        if ($proc.ProcessName -ne 'openvpn' -or -not (Test-Path -LiteralPath $State.LogPath)) { return $false }
        $procInfo = Get-CimInstance Win32_Process -Filter ('ProcessId = ' + [int]$State.ProcessId) -ErrorAction Stop
        if (-not $procInfo.CommandLine -or $procInfo.CommandLine.IndexOf([string]$State.ConfigPath, [StringComparison]::OrdinalIgnoreCase) -lt 0) { return $false }
        $logText = [IO.File]::ReadAllText($State.LogPath)
        $readyAt = $logText.LastIndexOf('Initialization Sequence Completed', [StringComparison]::OrdinalIgnoreCase)
        if ($readyAt -lt 0) { return $false }
        $downAt = -1
        foreach ($pattern in @('AUTH_FAILED','Exiting due to fatal error','SIGTERM','SIGUSR1\[soft,ping-restart\]','Connection reset, restarting','Restart pause')) {
            $match = [regex]::Matches($logText, $pattern, [Text.RegularExpressions.RegexOptions]::IgnoreCase)
            if ($match.Count -gt 0 -and $match[$match.Count - 1].Index -gt $downAt) { $downAt = $match[$match.Count - 1].Index }
        }
        return ($readyAt -gt $downAt)
    } catch { return $false }
}

function Write-OpenVpnLogTail($State) {
    if (-not $State -or -not (Test-Path -LiteralPath $State.LogPath)) { return }
    try { Get-Content -LiteralPath $State.LogPath -Tail 20 | ForEach-Object { Write-Log ('OPENVPN TAIL: ' + $_) } } catch { Write-Log ('OPENVPN LOG READ FAIL: ' + $_.Exception.Message) }
}

function Stop-OpenVpnRelay {
    $state = $script:OpenVpnState
    if (-not $state -and (Test-Path -LiteralPath $script:OpenVpnStatePath)) {
        try { $state = Get-Content -LiteralPath $script:OpenVpnStatePath -Raw | ConvertFrom-Json } catch {}
    }
    if (-not $state) { Write-Host 'No OpenVPN session created by this tool was found.' -ForegroundColor DarkYellow; return }
    try {
        $proc = Get-Process -Id ([int]$state.ProcessId) -ErrorAction Stop
        if ($proc.ProcessName -eq 'openvpn') {
            $procInfo = Get-CimInstance Win32_Process -Filter ('ProcessId = ' + [int]$state.ProcessId) -ErrorAction Stop
            if ($procInfo.CommandLine -and $procInfo.CommandLine.IndexOf([string]$state.ConfigPath, [StringComparison]::OrdinalIgnoreCase) -ge 0) {
                Stop-Process -Id ([int]$state.ProcessId) -Force -ErrorAction Stop
                Write-Host 'OpenVPN disconnected.' -ForegroundColor Green
                Write-Log ('OPENVPN DISCONNECTED: ' + $state.ServerIP)
            } else { Write-Host 'OpenVPN process did not match this tool profile; it was left untouched.' -ForegroundColor Yellow }
        }
    } catch { Write-Log ('OPENVPN DISCONNECT NOTE: ' + $_.Exception.Message) }
    Start-Sleep -Milliseconds 500
    if ($state.RuntimeDir -and (Test-Path -LiteralPath $state.RuntimeDir)) {
        try { Remove-Item -LiteralPath $state.RuntimeDir -Recurse -Force -ErrorAction Stop } catch { Write-Log ('OPENVPN TEMP CLEANUP FAIL: ' + $_.Exception.Message) }
    }
    Remove-Item -LiteralPath $script:OpenVpnStatePath -Force -ErrorAction SilentlyContinue
    $script:OpenVpnState = $null
    $script:OpenVpnProcess = $null
}

function Measure-Download([string]$Url, [int]$MaxSeconds = 10) {
    $request = [System.Net.HttpWebRequest]::Create($Url)
    $request.Timeout = 12000
    $request.ReadWriteTimeout = 2500
    $timer = [Diagnostics.Stopwatch]::StartNew()
    $received = 0
    $statusCode = 0
    $response = $null
    $stream = $null
    try {
        $response = $request.GetResponse()
        $statusCode = [int]$response.StatusCode
        $stream = $response.GetResponseStream()
        $buffer = New-Object byte[] 65536
        while ($timer.Elapsed.TotalSeconds -lt $MaxSeconds) {
            $read = $stream.Read($buffer, 0, $buffer.Length)
            if ($read -le 0) { break }
            $received += $read
        }
    } catch {
        if ($received -le 0) { throw }
    } finally {
        if ($stream) { $stream.Close() }
        if ($response) { $response.Close() }
        $request.Abort()
    }
    $timer.Stop()
    if ($received -le 0 -or $timer.Elapsed.TotalSeconds -le 0) { throw 'No download bytes received.' }
    $mbps = [math]::Round(($received * 8) / ($timer.Elapsed.TotalSeconds * 1000000), 2)
    Write-Log ('DOWNLOAD DETAIL: url=' + $Url + ' | http=' + $statusCode + ' | bytes=' + $received + ' | elapsedSeconds=' + [math]::Round($timer.Elapsed.TotalSeconds,3) + ' | maxSeconds=' + $MaxSeconds + ' | Mbps=' + $mbps)
    return $mbps
}

function Measure-Upload([int]$Size) {
    $payload = New-Object byte[] $Size
    $random = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    $random.GetBytes($payload)
    $random.Dispose()
    $request = [System.Net.HttpWebRequest]::Create('https://speed.cloudflare.com/__up')
    $request.Method = 'POST'
    $request.ContentType = 'application/octet-stream'
    $request.ContentLength = $payload.Length
    $request.Timeout = 15000
    $request.ReadWriteTimeout = 5000
    $timer = [Diagnostics.Stopwatch]::StartNew()
    $stream = $request.GetRequestStream()
    $stream.Write($payload, 0, $payload.Length)
    $stream.Close()
    $response = $request.GetResponse()
    $statusCode = [int]$response.StatusCode
    $timer.Stop()
    $response.Close()
    if ($timer.Elapsed.TotalSeconds -le 0) { throw 'Invalid upload duration.' }
    $mbps = [math]::Round(($payload.Length * 8) / ($timer.Elapsed.TotalSeconds * 1000000), 2)
    Write-Log ('UPLOAD DETAIL: http=' + $statusCode + ' | bytes=' + $payload.Length + ' | elapsedSeconds=' + [math]::Round($timer.Elapsed.TotalSeconds,3) + ' | Mbps=' + $mbps)
    return $mbps
}

function Run-SpeedTest($ProfileName, $OpenVpnState) {
    if ($OpenVpnState) { $active = Test-OpenVpnActive $OpenVpnState }
    else { $active = ((Get-VpnConnection -Name $ProfileName -ErrorAction SilentlyContinue).ConnectionStatus -eq 'Connected') }
    if (-not $active) {
        Write-Host '*** VPN DISCONNECTED ***' -ForegroundColor Red
        Write-Host 'The VPN process or Windows connection is no longer active.' -ForegroundColor Red
        Write-Log 'STATUS BEFORE SPEED TEST: DISCONNECTED'
        if ($OpenVpnState) { Write-NetworkSnapshot 'SPEED-TEST-ALREADY-DISCONNECTED' ''; Write-OpenVpnLogTail $OpenVpnState }
        else { Write-NetworkSnapshot 'SPEED-TEST-ALREADY-DISCONNECTED' $ProfileName }
        return
    }
    Write-Host ''
    Write-Host '*** VPN CONNECTED + INTERNET DATA VERIFIED ***' -ForegroundColor Green
    Write-Host ('Profile: ' + $ProfileName) -ForegroundColor Cyan
    Write-Host 'Running a short speed test...' -ForegroundColor Cyan
    $speedTestStarted = Get-Date
    if ($OpenVpnState) {
        Write-NetworkSnapshot 'BEFORE-SPEED-TEST-OPENVPN' ''
        Write-OpenVpnLogTail $OpenVpnState
    } else { Write-NetworkSnapshot 'BEFORE-SPEED-TEST-L2TP' $ProfileName }
    $downloaded = $false
    foreach ($url in @('https://speed.cloudflare.com/__down?bytes=5000000','https://proof.ovh.net/files/1Mb.dat')) {
        $speedDownloadTimer = [Diagnostics.Stopwatch]::StartNew()
        try {
            $down = Measure-Download $url
            $speedDownloadTimer.Stop()
            Write-Host ('Download: ' + $down + ' Mbps (' + $url + ')') -ForegroundColor Green
            Write-Log ('SPEED DOWNLOAD: ' + $down + ' Mbps | ' + $url)
            $downloaded = $true
            break
        } catch {
            $speedDownloadTimer.Stop()
            Write-Host ('Download source failed: ' + $url + ' | ' + $_.Exception.Message) -ForegroundColor DarkYellow
            Write-Log ('SPEED DOWNLOAD FAIL: ' + $url + ' | elapsedMs=' + $speedDownloadTimer.ElapsedMilliseconds + ' | ' + $_.Exception.Message)
        }
    }
    if (-not $downloaded) { Write-Host 'Download speed was not measurable from the available test sites.' -ForegroundColor Yellow }
    $speedUploadTimer = [Diagnostics.Stopwatch]::StartNew()
    try {
        $up = Measure-Upload 256000
        $speedUploadTimer.Stop()
        Write-Host ('Upload: ' + $up + ' Mbps') -ForegroundColor Green
        Write-Log ('SPEED UPLOAD: ' + $up + ' Mbps')
    } catch {
        $speedUploadTimer.Stop()
        Write-Host ('Upload test unavailable: ' + $_.Exception.Message) -ForegroundColor Yellow
        Write-Log ('SPEED UPLOAD FAIL: elapsedMs=' + $speedUploadTimer.ElapsedMilliseconds + ' | ' + $_.Exception.Message)
    }
    if ($OpenVpnState) { $active = Test-OpenVpnActive $OpenVpnState }
    else { $active = ((Get-VpnConnection -Name $ProfileName -ErrorAction SilentlyContinue).ConnectionStatus -eq 'Connected') }
    if ($active) { Write-Host 'Status after test: CONNECTED' -ForegroundColor Green; Write-Log 'STATUS AFTER TEST: CONNECTED' }
    else { Write-Host 'Status after test: DISCONNECTED' -ForegroundColor Red; Write-Log 'STATUS AFTER TEST: DISCONNECTED' }
    if ($OpenVpnState) { Write-NetworkSnapshot 'AFTER-SPEED-TEST-OPENVPN' ''; Write-OpenVpnLogTail $OpenVpnState }
    else {
        Write-NetworkSnapshot 'AFTER-SPEED-TEST-L2TP' $ProfileName
        if (-not $active) { Write-RasDiagnostics $speedTestStarted $ProfileName }
    }
    Write-Host 'Speed is approximate; game ping/quality can differ.' -ForegroundColor DarkGray
}

function Remove-StaleCacheEntries($Items) {
    $removeIps = @($Items | ForEach-Object { $_.IP } | Sort-Object -Unique)
    if ($removeIps.Count -eq 0) { return }
    Write-Host ''
    Write-Host 'These saved IPs did not answer ICMP or failed the VPN data check:' -ForegroundColor Yellow
    foreach ($ip in $removeIps) { Write-Host ('  ' + $ip) -ForegroundColor Red }
    Write-Host 'No ICMP reply does not prove a VPN is dead; relays may block ping.' -ForegroundColor Yellow
    Write-Host 'Review this list carefully; only confirmed entries are deleted.' -ForegroundColor Cyan
    $answer = Read-Host 'Delete these entries from Game-VPN-Location-ips.txt? (Y/N)'
    if ($answer -match '^(?i:y|yes)$') {
        Remove-CachedIps $removeIps
        Write-Host 'Unresponsive entries removed from the saved list.' -ForegroundColor Green
    } else { Write-Host 'Saved list kept unchanged.' -ForegroundColor Green }
}

function Open-ExternalConnectionMethod([string]$Choice) {
    Write-Log ('EXTERNAL METHOD HANDLER BEGIN: choice=' + $Choice)
    $methods = @{
        '4'  = @{ Name = 'SoftEther VPN Gate'; Url = 'https://www.vpngate.net/en/howto_softether.aspx'; Exes = @((Join-Path $env:ProgramFiles 'SoftEther VPN Client\vpncmgr.exe'), (Join-Path ${env:ProgramFiles(x86)} 'SoftEther VPN Client\vpncmgr.exe')) }
        '5'  = @{ Name = 'VPN Gate SSTP (manual setup)'; Url = 'https://www.vpngate.net/en/howto_sstp.aspx'; Exes = @() }
        '6'  = @{ Name = 'WireGuard provider configuration'; Url = 'https://www.wireguard.com/install/'; Exes = @((Join-Path $env:ProgramFiles 'WireGuard\wireguard.exe')) }
        '7'  = @{ Name = 'Self-hosted WireGuard on a VPS'; Url = 'https://www.wireguard.com/quickstart/'; Exes = @((Join-Path $env:ProgramFiles 'WireGuard\wireguard.exe')) }
        '8'  = @{ Name = 'Proton VPN'; Url = 'https://protonvpn.com/download-windows'; Exes = @((Join-Path $env:LOCALAPPDATA 'Programs\ProtonVPN\ProtonVPN.exe'), (Join-Path $env:ProgramFiles 'Proton\VPN\ProtonVPN.exe')) }
        '9'  = @{ Name = 'NordVPN / NordLynx'; Url = 'https://nordvpn.com/download/windows/'; Exes = @((Join-Path $env:ProgramFiles 'NordVPN\NordVPN.exe'), (Join-Path ${env:ProgramFiles(x86)} 'NordVPN\NordVPN.exe')) }
        '10' = @{ Name = 'Mudfish (game routing / optional Full VPN)'; Url = 'https://mudfish.net/download'; Exes = @((Join-Path $env:ProgramFiles 'Mudfish Cloud VPN\mudrun.exe'), (Join-Path ${env:ProgramFiles(x86)} 'Mudfish Cloud VPN\mudrun.exe')) }
        '11' = @{ Name = 'ExitLag (game route optimizer; not a country VPN)'; Url = 'https://www.exitlag.com/download'; Exes = @((Join-Path $env:ProgramFiles 'ExitLag\ExitLag.exe'), (Join-Path ${env:ProgramFiles(x86)} 'ExitLag\ExitLag.exe')) }
        '12' = @{ Name = 'Tailscale Exit Node'; Url = 'https://tailscale.com/download/windows'; Exes = @((Join-Path $env:ProgramFiles 'Tailscale\tailscale-ipn.exe')) }
        '13' = @{ Name = 'Cloudflare WARP (not for choosing a country)'; Url = 'https://1.1.1.1/'; Exes = @((Join-Path $env:ProgramFiles 'Cloudflare\Cloudflare WARP\Cloudflare WARP.exe')) }
    }
    $method = $methods[$Choice]
    if (-not $method) { return $false }
    Write-Host ('Selected: ' + $method.Name) -ForegroundColor Cyan
    Write-Host 'This option is managed separately; it does not use the VPN Gate relay selected by this BAT.' -ForegroundColor Yellow
    Write-Host 'Connect/disconnect and cleanup are controlled by that app or its manual setup, not by this BAT.' -ForegroundColor DarkYellow
    Write-Log ('EXTERNAL METHOD SELECTED: ' + $method.Name + ' | guide=' + $method.Url)
    $exe = @($method.Exes | Where-Object { $_ -and (Test-Path -LiteralPath $_ -PathType Leaf) } | Select-Object -First 1)
    try {
        if ($exe.Count -gt 0) {
            Start-Process -FilePath $exe[0] -ErrorAction Stop | Out-Null
            Write-Host 'The installed application was opened. Configure/connect it in its own window.' -ForegroundColor Green
            Write-Log ('EXTERNAL APPLICATION STARTED: ' + $exe[0])
        } else {
            Start-Process -FilePath $method.Url -ErrorAction Stop | Out-Null
            Write-Host 'No supported installed application was found; the official setup/download page was opened.' -ForegroundColor Yellow
            Write-Log ('OFFICIAL SETUP PAGE OPENED: ' + $method.Url)
        }
    } catch {
        Write-Host ('Could not open it automatically: ' + $_.Exception.Message) -ForegroundColor Red
        Write-Host ('Open this official page manually: ' + $method.Url) -ForegroundColor Cyan
        Write-Log ('EXTERNAL METHOD OPEN FAIL: ' + $_.Exception.Message)
    }
    return $true
}

function Connect-Flow {
    Clear-Host
    Write-Host 'Connection methods:' -ForegroundColor Cyan
    Write-Host '1. Automatic: OpenVPN first, then legacy L2TP/IPsec if needed' -ForegroundColor Green
    Write-Host '2. OpenVPN Community (VPN Gate relay)' -ForegroundColor Cyan
    Write-Host '3. L2TP/IPsec (legacy compatibility; previously returned RAS 789)' -ForegroundColor DarkYellow
    Write-Host '4. SoftEther VPN Gate (official setup guide / client)' -ForegroundColor Cyan
    Write-Host '5. VPN Gate SSTP (manual Windows setup guide)' -ForegroundColor Cyan
    Write-Host '6. WireGuard provider config (country selection depends on provider)' -ForegroundColor Cyan
    Write-Host '7. Self-hosted WireGuard on a VPS (your VPS country/IP)' -ForegroundColor Cyan
    Write-Host '8. Proton VPN' -ForegroundColor Cyan
    Write-Host '9. NordVPN / NordLynx' -ForegroundColor Cyan
    Write-Host '10. Mudfish (game routing; optional Full VPN)' -ForegroundColor Cyan
    Write-Host '11. ExitLag (game route optimizer; does not change country/IP)' -ForegroundColor Cyan
    Write-Host '12. Tailscale Exit Node (requires your own remote device)' -ForegroundColor Cyan
    Write-Host '13. Cloudflare WARP (does not offer country selection)' -ForegroundColor Cyan
    Write-Host '0. Cancel' -ForegroundColor DarkGray
    $methodChoice = Read-Host 'Select method [1]'
    if (-not $methodChoice) { $methodChoice = '1' }
    Write-Log ('CONNECTION METHOD MENU CHOICE: ' + $methodChoice)
    if ($methodChoice -eq '0') { Write-Host 'Cancelled.' -ForegroundColor DarkGray; return }
    if ($methodChoice -match '^(4|5|6|7|8|9|10|11|12|13)$') {
        [void](Open-ExternalConnectionMethod $methodChoice)
        return
    }
    if ($methodChoice -notmatch '^(1|2|3)$') { Write-Host 'Choose a method from 0 through 13.' -ForegroundColor Red; return }
    Write-Host ''
    Write-Host 'Refreshing the live VPN Gate server list...' -ForegroundColor Cyan
    $live = Get-LiveServerList
    $usingCache = $false
    if ($live -and $live.Servers.Count -gt 0) {
        $servers = @($live.Servers)
        Write-Host ('List sites responding on this connection: ' + $live.Sources.Count) -ForegroundColor Green
        foreach ($source in $live.Sources) { Write-Host ('  + ' + ([uri]$source).Host) -ForegroundColor Green }
        Write-Log ('LIST SOURCES USED: ' + $live.Source)
    } else {
        $servers = @(Read-SavedServers)
        $usingCache = $true
        if ($servers.Count -eq 0) {
            Write-Host 'No list site responded and no IPs are saved in the reusable list.' -ForegroundColor Red
            Write-Host ('See log: ' + $script:LogPath) -ForegroundColor Cyan
            Write-Log 'STOP: no live server list and no verified IP cache.'
            return
        }
        Write-Host ('List sites unavailable. Rechecking all ' + $servers.Count + ' saved IPs.') -ForegroundColor Yellow
        Write-Log ('RECHECKING SAVED IP LIST: ' + $servers.Count + ' entries')
    }

    Write-Host ('Checking reachability for ' + $servers.Count + ' IPs...') -ForegroundColor Cyan
    $pingScanTimer = [Diagnostics.Stopwatch]::StartNew()
    Write-Log ('ICMP SCAN BEGIN: count=' + $servers.Count)
    $servers = @(Measure-LocalPing $servers)
    $pingScanTimer.Stop()
    Write-Log ('ICMP SCAN END: count=' + $servers.Count + ' | elapsedSeconds=' + [math]::Round($pingScanTimer.Elapsed.TotalSeconds,3))
    $responsive = @($servers | Where-Object { $_.LocalPing -lt 999999 })
    $noPing = @($servers | Where-Object { $_.LocalPing -ge 999999 })
    Write-Host ('ICMP replied: ' + $responsive.Count + ' / ' + $servers.Count) -ForegroundColor Green
    Write-Log ('ICMP REPLIED: ' + $responsive.Count + ' / ' + $servers.Count)
    if (-not $usingCache -and $responsive.Count -gt 0) {
        try {
            Save-IcmpResponders $responsive
            Write-Host ('Saved ' + $responsive.Count + ' ICMP-responsive IPs to: ' + $script:CachePath) -ForegroundColor Green
        } catch {
            Write-Host ('Could not save the reusable IP list: ' + $_.Exception.Message) -ForegroundColor Yellow
            Write-Log ('CACHE ICMP SAVE FAIL: ' + $_.Exception.Message)
        }
    }

    $countries = @($servers | Group-Object CountryLong | Sort-Object Name)
    if ($countries.Count -eq 0) { Write-Host 'No countries found in the server list.' -ForegroundColor Red; return }
    Write-Host ''
    Write-Host 'Countries:' -ForegroundColor Cyan
    for ($i = 0; $i -lt $countries.Count; $i++) {
        Write-Host (($i + 1).ToString() + '. ' + $countries[$i].Name + ' (' + $countries[$i].Count + ' IPs)') -ForegroundColor Cyan
    }
    $countryChoice = Read-Host 'Enter country number'
    if ($countryChoice -notmatch '^\d+$') { Write-Host 'Enter a number from the list.' -ForegroundColor Red; return }
    $countryIndex = [int]$countryChoice - 1
    if ($countryIndex -lt 0 -or $countryIndex -ge $countries.Count) { Write-Host 'Country number out of range.' -ForegroundColor Red; return }
    $country = $countries[$countryIndex].Name

    $allCountryServers = @($servers | Where-Object { $_.CountryLong -eq $country } | Sort-Object { [int]$_.Ping })
    # Include every relay in the selected country; do not silently truncate to 30.
    $countryCandidates = $allCountryServers
    if ($countryCandidates.Count -eq 0) { Write-Host 'No IPs for this country.' -ForegroundColor Red; return }

    $ordered = @($countryCandidates | Sort-Object `
        @{ Expression = { if ($_.LocalPing -lt 999999) { [int]$_.LocalPing } else { 999999 } } }, `
        @{ Expression = { [int]$_.Ping } },
        @{ Expression = { [int]$_.NumVpnSessions } })
    $noPing = if ($usingCache) { @($servers | Where-Object { $_.LocalPing -ge 999999 }) } else { @() }
    Write-Host ''
    for ($i = 0; $i -lt $ordered.Count; $i++) {
        $server = $ordered[$i]
        $local = 'no ICMP reply'
        if ($server.LocalPing -lt 999999) { $local = $server.LocalPing.ToString() + ' ms' }
        if ($server.LocalPing -lt 999999) { Write-Host (($i + 1).ToString() + '. ' + $server.CountryLong + ' | ' + $server.IP + ' | local ping ' + $local + ' | list ping ' + $server.Ping + ' ms | sessions ' + $server.NumVpnSessions) -ForegroundColor Green } else { Write-Host (($i + 1).ToString() + '. ' + $server.CountryLong + ' | ' + $server.IP + ' | local ping ' + $local + ' | list ping ' + $server.Ping + ' ms | sessions ' + $server.NumVpnSessions) -ForegroundColor DarkYellow }
        Write-Log ('PING: ' + $server.IP + ' | local=' + $local + ' | list=' + $server.Ping)
    }
    $serverChoice = Read-Host 'Enter server number'
    if ($serverChoice -notmatch '^\d+$') { Write-Host 'Enter a number from the list.' -ForegroundColor Red; return }
    $serverIndex = [int]$serverChoice - 1
    if ($serverIndex -lt 0 -or $serverIndex -ge $ordered.Count) { Write-Host 'Server number out of range.' -ForegroundColor Red; return }

    $selected = $ordered[$serverIndex]
    $openVpnCount = @($ordered | Where-Object { $_.OpenVPN_ConfigData_Base64 }).Count
    $openVpnExe = $null
    if ($openVpnCount -gt 0) {
        Write-Host ('OpenVPN profiles available for ' + $openVpnCount + ' relays.') -ForegroundColor Cyan
    } else {
        Write-Host 'No cached/live OpenVPN profiles are available for this selection.' -ForegroundColor Yellow
    }
    $methodPlan = @()
    if ($methodChoice -eq '1') {
        if ($openVpnCount -gt 0) {
            $openVpnResult = @(Ensure-OpenVpnExecutable)
            $openVpnExe = Get-UsableOpenVpnExecutable $openVpnResult
            if ($openVpnExe) { $methodPlan += 'OpenVPN' }
            else { Write-Host 'OpenVPN is unavailable; automatic mode will try L2TP/IPsec next.' -ForegroundColor Yellow }
        } else {
            Write-Log 'AUTO METHOD: skipped OpenVPN; no profiles are available'
        }
        $methodPlan += 'L2TP/IPsec'
        Write-Host 'Automatic mode: OpenVPN first, L2TP/IPsec only as fallback.' -ForegroundColor Green
    } elseif ($methodChoice -eq '2') {
        if ($openVpnCount -eq 0) { Write-Host 'OpenVPN profiles are unavailable. Refresh the online list.' -ForegroundColor Red; return }
        $openVpnResult = @(Ensure-OpenVpnExecutable)
        $openVpnExe = Get-UsableOpenVpnExecutable $openVpnResult
        if (-not $openVpnExe) { Write-Host 'OpenVPN is not ready; no connection was attempted.' -ForegroundColor Red; return }
        $methodPlan = @('OpenVPN')
    } elseif ($methodChoice -eq '3') {
        $methodPlan = @('L2TP/IPsec')
    }
    # Start with the user's selected relay, then test the rest in measured order.
    $attempts = @($selected) + @($ordered | Where-Object { $_.IP -ne $selected.IP })
    Write-Host ('Will test up to ' + $attempts.Count + ' relays in this country, stopping at the first verified internet path.') -ForegroundColor Yellow
    Write-Log ('CONNECT PLAN: country=' + $country + ' | candidates=' + $attempts.Count + ' | selected=' + $selected.IP + ' | localPing=' + $selected.LocalPing + ' | listPing=' + $selected.Ping + ' | methodPlan=' + ($methodPlan -join ' -> '))
    $failedIps = @()
    if (Test-Path -LiteralPath $script:OpenVpnStatePath) { Stop-OpenVpnRelay }
    $profiles = @(Get-VpnConnection -ErrorAction SilentlyContinue | Where-Object { $_.Name -like 'GameLoc-*' })
    foreach ($old in $profiles) {
        Write-Log ('STALE TOOL PROFILE CLEANUP BEGIN: ' + $old.Name + ' | status=' + $old.ConnectionStatus)
        & rasdial.exe $old.Name /disconnect | Out-Null
        Remove-VpnConnection -Name $old.Name -Force -ErrorAction SilentlyContinue
        Write-Log ('STALE TOOL PROFILE CLEANUP END: ' + $old.Name)
    }
    try { Clear-DnsClientCache -ErrorAction Stop; Write-Log 'DNS CLIENT CACHE: cleared before new connection' }
    catch { Write-Log ('DNS CLIENT CACHE CLEAR FAIL BEFORE CONNECT: ' + $_.Exception.Message) }
    Write-NetworkSnapshot 'PRE-CONNECT' ''
    $connectedServer = $null
    $connectedOpenVpnState = $null
    $consecutiveL2tp789 = 0
    $l2tp789PromptShown = $false

    foreach ($method in $methodPlan) {
        $useOpenVpn = ($method -eq 'OpenVPN')
        Write-Host ''
        Write-Host ('Trying connection method: ' + $method) -ForegroundColor Cyan
        Write-Log ('METHOD PASS BEGIN: ' + $method + ' | relayCount=' + $attempts.Count)
        $attemptIndex = 0
        foreach ($server in $attempts) {
            $attemptIndex++
            Write-Host ''
            Write-Host ('Relay test ' + $attemptIndex + ' of ' + $attempts.Count + ': ' + $server.IP) -ForegroundColor Cyan
            $attemptStarted = Get-Date
            Write-Log ('RELAY TEST BEGIN: ' + $attemptIndex + '/' + $attempts.Count + ' | country=' + $server.CountryLong + ' | ip=' + $server.IP + ' | localPing=' + $server.LocalPing + ' | listPing=' + $server.Ping)
            $profileName = 'GameLoc-' + $server.CountryShort + '-' + ($server.IP -replace '\.', '-')
            if ($useOpenVpn) {
                $openResult = Start-OpenVpnRelay $server $openVpnExe
                if (-not $openResult.Ok) {
                    Write-Host ('OpenVPN failed for ' + $server.IP + ': ' + $openResult.Error) -ForegroundColor Yellow
                    Write-Log ('OPENVPN RELAY FAIL: ' + $server.IP + ' | ' + $openResult.Error)
                    Write-Log ('RELAY ATTEMPT END: protocol=OpenVPN | ip=' + $server.IP + ' | elapsedMs=' + [math]::Round(((Get-Date) - $attemptStarted).TotalMilliseconds))
                    $failedIps += $server.IP
                    if ($openResult.Error -match 'Could not start OpenVPN|AUTH_FAILED|Options error|Cannot open TUN|Failed to open TUN') {
                        Write-Host 'This looks like a local OpenVPN installation/configuration problem; stopping the relay scan.' -ForegroundColor Red
                        Write-Log ('OPENVPN LOCAL FATAL: ' + $openResult.Error)
                        break
                    }
                    continue
                }
                $attemptOpenVpnState = $openResult.State
                Write-Host 'OpenVPN handshake completed. Waiting 5 seconds for routes to settle...' -ForegroundColor Yellow
                Write-Log ('OPENVPN STABILIZATION WAIT: ' + $server.IP + ' | seconds=5')
                Start-Sleep -Seconds 5
                Write-NetworkSnapshot 'OPENVPN-STABILIZED' ''
                Write-OpenVpnLogTail $attemptOpenVpnState
                if (Test-OpenVpnActive $attemptOpenVpnState) {
                    $probe = Test-RelayData
                    if ($probe.Ok) {
                        $connectedServer = $server
                        $connectedOpenVpnState = $attemptOpenVpnState
                        Write-Host ('OpenVPN internet data verified via ' + $probe.Target) -ForegroundColor Green
                        Write-Log ('OPENVPN DATA VERIFIED: ' + $server.IP + ' via ' + $probe.Target + ' | probeElapsedMs=' + $probe.ElapsedMs)
                        Write-NetworkSnapshot 'OPENVPN-DATA-VERIFIED' ''
                        Write-OpenVpnLogTail $attemptOpenVpnState
                        Write-Log ('RELAY ATTEMPT END: protocol=OpenVPN | ip=' + $server.IP + ' | result=verified | elapsedMs=' + [math]::Round(((Get-Date) - $attemptStarted).TotalMilliseconds))
                        Save-VerifiedServer $server
                        break
                    }
                    Write-Host ('OpenVPN was up but no internet data passed (' + $probe.Error + '). Trying next relay...') -ForegroundColor Yellow
                    Write-Log ('OPENVPN DATA PROBE FAIL: ' + $server.IP + ' | ' + $probe.Error)
                    Write-NetworkSnapshot 'OPENVPN-DATA-PROBE-FAILED' ''
                    Write-OpenVpnLogTail $attemptOpenVpnState
                } else {
                    Write-Host 'OpenVPN disconnected before the data test.' -ForegroundColor Red
                    Write-Log ('OPENVPN DROPPED BEFORE DATA TEST: ' + $server.IP)
                    Write-NetworkSnapshot 'OPENVPN-DROPPED-BEFORE-PROBE' ''
                    Write-OpenVpnLogTail $attemptOpenVpnState
                }
                $failedIps += $server.IP
                Stop-OpenVpnRelay
                Write-Log ('RELAY ATTEMPT END: protocol=OpenVPN | ip=' + $server.IP + ' | result=failed | elapsedMs=' + [math]::Round(((Get-Date) - $attemptStarted).TotalMilliseconds))
                continue
            }

            try {
                Remove-VpnConnection -Name $profileName -Force -ErrorAction SilentlyContinue
                Add-VpnConnection -Name $profileName -ServerAddress $server.IP -TunnelType L2tp -L2tpPsk 'vpn' -AuthenticationMethod MSChapv2 -EncryptionLevel Optional -Force | Out-Null
            } catch {
                Write-Host ('Profile setup failed for ' + $server.IP + ': ' + $_.Exception.Message) -ForegroundColor Red
                Write-Log ('PROFILE FAIL: ' + $server.IP + ' | ' + $_.Exception.Message)
                Write-RasDiagnostics $attemptStarted $server.IP
                Write-Log ('RELAY ATTEMPT END: protocol=L2TP/IPsec | ip=' + $server.IP + ' | result=profile-failed | elapsedMs=' + [math]::Round(((Get-Date) - $attemptStarted).TotalMilliseconds))
                $failedIps += $server.IP
                continue
            }
            Write-NetworkSnapshot 'L2TP-PRE-DIAL' $profileName
            Write-Host ('Connecting to ' + $server.CountryLong + ' (' + $server.IP + ')...') -ForegroundColor Cyan
            $dialOutput = @(& rasdial.exe $profileName 'vpn' 'vpn' 2>&1)
            $dialCode = $LASTEXITCODE
            foreach ($line in $dialOutput) { Write-Host $line; Write-Log ('RASDIAL: ' + $line) }
            $state = (Get-VpnConnection -Name $profileName -ErrorAction SilentlyContinue).ConnectionStatus
            Write-Log ('RAS RESULT: server=' + $server.IP + ' | exitCode=' + $dialCode + ' | profileState=' + $state)
            if ($dialCode -eq 789) { $consecutiveL2tp789++ } else { $consecutiveL2tp789 = 0 }
            if ($dialCode -eq 0 -and $state -eq 'Connected') {
                Write-Host 'Windows reports Connected. Waiting 5 seconds for VPN routes and DNS to settle...' -ForegroundColor Yellow
                Write-Log ('VPN STABILIZATION WAIT: ' + $server.IP + ' | seconds=5')
                Start-Sleep -Seconds 5
                $state = (Get-VpnConnection -Name $profileName -ErrorAction SilentlyContinue).ConnectionStatus
                Write-Log ('L2TP POST-WAIT STATE: server=' + $server.IP + ' | profileState=' + $state)
                Write-NetworkSnapshot 'L2TP-STABILIZED' $profileName
                if ($state -eq 'Connected') {
                    $probe = Test-RelayData
                    if ($probe.Ok) {
                        $connectedServer = $server
                        Write-Host ('Internet data verified via ' + $probe.Target) -ForegroundColor Green
                        Write-Log ('DATA VERIFIED: ' + $server.IP + ' via ' + $probe.Target + ' | probeElapsedMs=' + $probe.ElapsedMs)
                        Write-NetworkSnapshot 'L2TP-DATA-VERIFIED' $profileName
                        Write-Log ('RELAY ATTEMPT END: protocol=L2TP/IPsec | ip=' + $server.IP + ' | result=verified | elapsedMs=' + [math]::Round(((Get-Date) - $attemptStarted).TotalMilliseconds))
                        Save-VerifiedServer $server
                        break
                    }
                    Write-Host ('Tunnel connected but no internet data (' + $probe.Error + '). Trying next relay...') -ForegroundColor Yellow
                    Write-Log ('DATA PROBE FAIL: ' + $server.IP + ' | ' + $probe.Error + ' | probeElapsedMs=' + $probe.ElapsedMs)
                    Write-NetworkSnapshot 'L2TP-DATA-PROBE-FAILED' $profileName
                } else {
                    Write-Host 'VPN disconnected during the stabilization wait.' -ForegroundColor Red
                    Write-Log ('VPN DROPPED DURING STABILIZATION: ' + $server.IP)
                    Write-NetworkSnapshot 'L2TP-DROPPED-DURING-WAIT' $profileName
                    Write-RasDiagnostics $attemptStarted $server.IP
                }
            } else {
                Write-Host ('VPN did not reach Connected state. RAS exit=' + $dialCode + ', status=' + $state) -ForegroundColor Yellow
                Write-Log ('VPN STATE FAIL: ' + $server.IP + ' | ras=' + $dialCode + ' | status=' + $state)
                Write-RasDiagnostics $attemptStarted $server.IP
            }
            $failedIps += $server.IP
            & rasdial.exe $profileName /disconnect | Out-Null
            Remove-VpnConnection -Name $profileName -Force -ErrorAction SilentlyContinue
            Write-Log ('RELAY ATTEMPT END: protocol=L2TP/IPsec | ip=' + $server.IP + ' | result=failed | elapsedMs=' + [math]::Round(((Get-Date) - $attemptStarted).TotalMilliseconds))
            if ($method -eq 'L2TP/IPsec' -and $consecutiveL2tp789 -ge 3 -and -not $l2tp789PromptShown) {
                $l2tp789PromptShown = $true
                Write-Host ''
                Write-Host 'Three relays in a row returned Windows RAS error 789 during IPsec negotiation.' -ForegroundColor Red
                Write-Host 'This is not the saved IP cache; common causes are blocked UDP 500/4500, NAT-T, or server-side IPsec negotiation.' -ForegroundColor Yellow
                Write-Host '1. Stop this scan (recommended)' -ForegroundColor Cyan
                Write-Host '2. Continue testing all remaining relays (may take a long time)' -ForegroundColor Cyan
                Write-Host '3. Set optional Windows NAT-T compatibility value to 2 and stop (requires restart)' -ForegroundColor DarkYellow
                $ras789Choice = Read-Host 'Choose 1, 2, or 3 [1]'
                if (-not $ras789Choice) { $ras789Choice = '1' }
                if ($ras789Choice -eq '2') {
                    Write-Log 'RAS 789 HANDLING: user chose to continue remaining relays'
                    $consecutiveL2tp789 = 0
                    continue
                } elseif ($ras789Choice -eq '3') {
                    $natResult = Set-L2tpNatTCompatibility
                    if ($natResult.Ok -and $natResult.Changed) {
                        Write-Host 'The Windows NAT-T value was set. Restart Windows before another L2TP attempt.' -ForegroundColor Yellow
                        Write-Log 'RAS 789 HANDLING: NAT-T compatibility value changed; scan stopped for restart'
                    } elseif ($natResult.Ok) {
                        Write-Host 'The NAT-T value is already 2; changing it again would not help. Try another network or OpenVPN.' -ForegroundColor Yellow
                        Write-Log 'RAS 789 HANDLING: NAT-T compatibility already set; scan stopped'
                    } else {
                        Write-Host ('Could not change the Windows setting: ' + $natResult.Error) -ForegroundColor Red
                        Write-Log 'RAS 789 HANDLING: registry setting failed; scan stopped'
                    }
                    break
                } else {
                    Write-Log 'RAS 789 HANDLING: user stopped repetitive L2TP scan'
                    break
                }
            }
        }
        Write-Log ('METHOD PASS END: ' + $method + ' | result=' + $(if ($connectedServer) { 'connected' } else { 'no verified relay' }))
        if ($connectedServer) { break }
    }

    if ($connectedServer) {
        Write-Host ''
        Write-Host '*** VPN CONNECTED + INTERNET VERIFIED ***' -ForegroundColor Green
        Write-Host ('Protocol: ' + $(if ($connectedOpenVpnState) { 'OpenVPN' } else { 'L2TP/IPsec' })) -ForegroundColor Cyan
        Write-Host ('Profile: GameLoc-' + $connectedServer.CountryShort + '-' + ($connectedServer.IP -replace '\.', '-'))
        Run-SpeedTest ('GameLoc-' + $connectedServer.CountryShort + '-' + ($connectedServer.IP -replace '\.', '-')) $connectedOpenVpnState
    } else {
        Write-Host ''
        Write-Host '*** NO WORKING VPN DATA PATH ***' -ForegroundColor Red
        Write-Host 'The tunnel may handshake, but these relays did not pass internet data.' -ForegroundColor Yellow
        Write-Log ('NO WORKING DATA PATH: ' + ($failedIps -join ', '))
    }

    if ($usingCache) {
        $purgeIps = @(@($noPing | ForEach-Object { $_.IP }) + @($failedIps) | Sort-Object -Unique)
        if ($connectedServer) { $purgeIps = @($purgeIps | Where-Object { $_ -ne $connectedServer.IP }) }
        Remove-StaleCacheEntries $purgeIps
    }
}

function Disconnect-Flow {
    $hadOpenVpnState = Test-Path -LiteralPath $script:OpenVpnStatePath
    if ($hadOpenVpnState) { Stop-OpenVpnRelay }
    $profiles = @(Get-VpnConnection -ErrorAction SilentlyContinue | Where-Object { $_.Name -like 'GameLoc-*' })
    if ($profiles.Count -eq 0 -and -not $hadOpenVpnState) {
        Write-Host 'No GameLoc VPN profile found; checking DNS cache cleanup.' -ForegroundColor DarkYellow
    }
    foreach ($profile in $profiles) {
        Write-Host ('Disconnecting and removing tool profile: ' + $profile.Name + '...') -ForegroundColor Cyan
        $rasOutput = @(& rasdial.exe $profile.Name /disconnect 2>&1)
        $rasCode = $LASTEXITCODE
        foreach ($line in $rasOutput) { Write-Log ('DISCONNECT RASDIAL: ' + $line) }
        Write-Log ('DISCONNECT RAS RESULT: profile=' + $profile.Name + ' | exitCode=' + $rasCode)
        Remove-VpnConnection -Name $profile.Name -Force -ErrorAction SilentlyContinue
        Write-Log ('TOOL VPN PROFILE REMOVED: ' + $profile.Name)
    }
    try {
        $tempDirs = @(Get-ChildItem -LiteralPath $env:TEMP -Directory -Filter 'GameLoc-OpenVPN-*' -ErrorAction SilentlyContinue)
        foreach ($dir in $tempDirs) {
            Remove-Item -LiteralPath $dir.FullName -Recurse -Force -ErrorAction SilentlyContinue
            Write-Log ('OPENVPN TEMP ARTIFACT REMOVED: ' + $dir.FullName)
        }
    } catch { Write-Log ('OPENVPN TEMP SCAN FAIL: ' + $_.Exception.Message) }
    Clear-CachedOpenVpnProfiles
    try {
        Clear-DnsClientCache -ErrorAction Stop
        Write-Log 'DNS CLIENT CACHE: cleared after disconnect'
    } catch { Write-Log ('DNS CLIENT CACHE CLEAR FAIL: ' + $_.Exception.Message) }
    Write-NetworkSnapshot 'AFTER-DISCONNECT-CLEANUP' ''
    Write-Host 'Tool VPN disconnected; temporary OpenVPN files and GameLoc profiles were cleaned.' -ForegroundColor Green
    Write-Host 'The IP list was preserved; cached OpenVPN profile data was cleared.' -ForegroundColor DarkGray
}

Start-Log
try {
while ($true) {
    Clear-Host
    Write-Host '==============================================' -ForegroundColor DarkCyan
    Write-Host '       Free Game Location Switcher' -ForegroundColor Cyan
    Write-Host 'Public volunteer VPN relays may be slow, unavailable, or observe metadata.' -ForegroundColor Yellow
    Write-Host '=============================================='
    Write-Host '1. Refresh IP list and connect / switch server' -ForegroundColor Cyan
    Write-Host '2. Disconnect this tool' -ForegroundColor Cyan
    Write-Host '3. Disconnect and exit (clean VPN profile and temp files)' -ForegroundColor Cyan
    $choice = Read-Host 'Select'
    if ($choice -eq '1') {
        Connect-Flow
        [void](Read-Host 'Press Enter to return to menu')
    } elseif ($choice -eq '2') {
        Disconnect-Flow
        [void](Read-Host 'Press Enter to return to menu')
    } elseif ($choice -eq '3') {
        Write-Log 'SESSION EXIT: user selected cleanup and exit'
        break
    } else {
        Write-Host 'Choose 1, 2, or 3.' -ForegroundColor Red
        Start-Sleep -Seconds 1
    }
}
} catch {
    $fatal = $_.Exception.GetType().FullName + ': ' + $_.Exception.Message
    Write-Log ('UNHANDLED SCRIPT ERROR: ' + $fatal)
    Write-Host ('The tool encountered an error and will remain open: ' + $fatal) -ForegroundColor Red
    [void](Read-Host 'Press Enter to continue')
} finally {
    Disconnect-Flow
    Write-Log 'SESSION EXIT: cleanup handler finished'
}
::PS-END::
