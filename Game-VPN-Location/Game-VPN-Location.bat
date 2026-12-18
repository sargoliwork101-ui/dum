@echo off
setlocal
set "GAMELOC_SELF=%~f0"
set "GAMELOC_LOG=%~dp0Game-VPN-Location-diagnostics.txt"
set "GAMELOC_CACHE=%~dp0Game-VPN-Location-ips.txt"
title Free Game Location Switcher

rem All application logic is embedded below; this BAT creates no extra program files.
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -Command "$src=[IO.File]::ReadAllText($env:GAMELOC_SELF); $begin=[regex]::Match($src,'(?m)^::PS-BEGIN::\r?$'); if(-not $begin.Success){exit 1}; $tail=$src.Substring($begin.Index+$begin.Length); $end=[regex]::Match($tail,'(?m)^::PS-END::\r?$'); if(-not $end.Success){exit 1}; & ([scriptblock]::Create($tail.Substring(0,$end.Index)))"
goto :eof

::PS-BEGIN::
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$script:LogPath = $env:GAMELOC_LOG
$script:CachePath = $env:GAMELOC_CACHE

function Write-Log([string]$Text) {
    try { Add-Content -LiteralPath $script:LogPath -Value $Text -Encoding UTF8 } catch {}
}

function Start-Log {
    @(
        ('Run: ' + (Get-Date -Format o)),
        ('PowerShell: ' + $PSVersionTable.PSVersion),
        ('Windows: ' + [Environment]::OSVersion.Version),
        ('TLS: ' + [Net.ServicePointManager]::SecurityProtocol)
    ) | Set-Content -LiteralPath $script:LogPath -Encoding UTF8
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
        Write-Log ('LIST TRY: ' + $url)
        try {
            $response = Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec $timeout
            $rows = @(Convert-ServerCsv $response.Content)
            if ($rows.Count -gt 0) {
                $workingSources += $url
                foreach ($row in $rows) {
                    if (-not $merged.ContainsKey($row.IP) -or [int]$row.Ping -lt [int]$merged[$row.IP].Ping) {
                        $merged[$row.IP] = $row
                    }
                }
                Write-Host ('Source reachable; parsed ' + $rows.Count + ' entries.') -ForegroundColor Green
                Write-Log ('LIST OK: ' + $url + ' | rows=' + $rows.Count)
            } else {
                Write-Host 'Source responded, but did not contain a valid server list.' -ForegroundColor Yellow
                Write-Log ('LIST EMPTY/INVALID: ' + $url)
            }
        } catch {
            $detail = $_.Exception.GetType().FullName + ': ' + $_.Exception.Message
            if ($_.Exception.InnerException) { $detail += ' | Inner: ' + $_.Exception.InnerException.Message }
            Write-Host ('List source unavailable: ' + $_.Exception.Message) -ForegroundColor DarkYellow
            Write-Log ('LIST FAIL: ' + $url + ' | ' + $detail)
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
    $rows = @($Items | Where-Object { $_.IP } | Sort-Object IP -Unique | Select-Object CountryLong,CountryShort,IP,Ping,NumVpnSessions,CheckType,VerifiedUtc)
    if ($rows.Count -gt 0) {
        $rows | Export-Csv -LiteralPath $script:CachePath -Delimiter "`t" -NoTypeInformation -Encoding UTF8
    } else {
        'CountryLong`tCountryShort`tIP`tPing`tNumVpnSessions`tCheckType`tVerifiedUtc' | Set-Content -LiteralPath $script:CachePath -Encoding UTF8
    }
}

function Save-VerifiedServer($Server) {
    try {
        $saved = @(Read-SavedServers | Where-Object { $_.IP -ne $Server.IP })
        $entry = [pscustomobject]@{
            CountryLong = $Server.CountryLong
            CountryShort = $Server.CountryShort
            IP = $Server.IP
            Ping = $Server.Ping
            NumVpnSessions = $Server.NumVpnSessions
            CheckType = 'VPN_DATA'
            VerifiedUtc = (Get-Date).ToUniversalTime().ToString('o')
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
        if ($byIp.ContainsKey($server.IP) -and $byIp[$server.IP].CheckType -eq 'VPN_DATA') { $kind = 'VPN_DATA' }
        $byIp[$server.IP] = [pscustomobject]@{
            CountryLong = $server.CountryLong
            CountryShort = $server.CountryShort
            IP = $server.IP
            Ping = $server.Ping
            NumVpnSessions = $server.NumVpnSessions
            CheckType = $kind
            VerifiedUtc = (Get-Date).ToUniversalTime().ToString('o')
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
    $targets = @(
        'https://speed.cloudflare.com/__down?bytes=65536',
        'https://www.msftconnecttest.com/connecttest.txt',
        'https://example.com/'
    )
    foreach ($url in $targets) {
        try {
            $request = [System.Net.HttpWebRequest]::Create($url)
            $request.Timeout = 6000
            $request.ReadWriteTimeout = 6000
            $response = $request.GetResponse()
            $stream = $response.GetResponseStream()
            $buffer = New-Object byte[] 1
            $read = $stream.Read($buffer, 0, 1)
            $stream.Close()
            $response.Close()
            if ($read -gt 0) { return [pscustomobject]@{ Ok = $true; Target = $url; Error = '' } }
            $lastError = 'Empty response from ' + $url
        } catch { $lastError = $_.Exception.Message }
    }
    return [pscustomobject]@{ Ok = $false; Target = ''; Error = $lastError }
}

function Measure-Download([string]$Url) {
    $request = [System.Net.HttpWebRequest]::Create($Url)
    $request.Timeout = 45000
    $request.ReadWriteTimeout = 45000
    $timer = [Diagnostics.Stopwatch]::StartNew()
    $received = 0
    try {
        $response = $request.GetResponse()
        $stream = $response.GetResponseStream()
        $buffer = New-Object byte[] 65536
        while (($read = $stream.Read($buffer, 0, $buffer.Length)) -gt 0) { $received += $read }
        $stream.Close()
        $response.Close()
    } catch {
        if ($received -le 0) { throw }
    }
    $timer.Stop()
    if ($received -le 0 -or $timer.Elapsed.TotalSeconds -le 0) { throw 'No download bytes received.' }
    return [math]::Round(($received * 8) / ($timer.Elapsed.TotalSeconds * 1000000), 2)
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
    $request.Timeout = 45000
    $request.ReadWriteTimeout = 45000
    $timer = [Diagnostics.Stopwatch]::StartNew()
    $stream = $request.GetRequestStream()
    $stream.Write($payload, 0, $payload.Length)
    $stream.Close()
    $response = $request.GetResponse()
    $timer.Stop()
    $response.Close()
    if ($timer.Elapsed.TotalSeconds -le 0) { throw 'Invalid upload duration.' }
    return [math]::Round(($payload.Length * 8) / ($timer.Elapsed.TotalSeconds * 1000000), 2)
}

function Run-SpeedTest($ProfileName) {
    $active = (Get-VpnConnection -Name $ProfileName -ErrorAction SilentlyContinue).ConnectionStatus
    if ($active -ne 'Connected') {
        Write-Host '*** VPN DISCONNECTED ***' -ForegroundColor Red
        Write-Host 'Windows no longer reports an active VPN connection.' -ForegroundColor Red
        Write-Log 'STATUS AFTER TEST: DISCONNECTED'
        return
    }
    Write-Host ''
    Write-Host '*** VPN CONNECTED + INTERNET DATA VERIFIED ***' -ForegroundColor Green
    Write-Host ('Profile: ' + $ProfileName) -ForegroundColor Cyan
    Write-Host 'Running a short speed test...' -ForegroundColor Cyan
    $downloaded = $false
    foreach ($url in @('https://speed.cloudflare.com/__down?bytes=5000000','https://proof.ovh.net/files/1Mb.dat')) {
        try {
            $down = Measure-Download $url
            Write-Host ('Download: ' + $down + ' Mbps (' + $url + ')') -ForegroundColor Green
            Write-Log ('SPEED DOWNLOAD: ' + $down + ' Mbps | ' + $url)
            $downloaded = $true
            break
        } catch {
            Write-Host ('Download source failed: ' + $url + ' | ' + $_.Exception.Message) -ForegroundColor DarkYellow
            Write-Log ('SPEED DOWNLOAD FAIL: ' + $url + ' | ' + $_.Exception.Message)
        }
    }
    if (-not $downloaded) { Write-Host 'Download speed was not measurable from the available test sites.' -ForegroundColor Yellow }
    try {
        $up = Measure-Upload 1000000
        Write-Host ('Upload: ' + $up + ' Mbps') -ForegroundColor Green
        Write-Log ('SPEED UPLOAD: ' + $up + ' Mbps')
    } catch {
        Write-Host ('Upload test unavailable: ' + $_.Exception.Message) -ForegroundColor Yellow
        Write-Log ('SPEED UPLOAD FAIL: ' + $_.Exception.Message)
    }
    $active = (Get-VpnConnection -Name $ProfileName -ErrorAction SilentlyContinue).ConnectionStatus
    if ($active -eq 'Connected') { Write-Host 'Status after test: CONNECTED' -ForegroundColor Green }
    else { Write-Host 'Status after test: DISCONNECTED' -ForegroundColor Red }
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

function Connect-Flow {
    Clear-Host
    Write-Host 'Refreshing the live server list...' -ForegroundColor Cyan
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
    $servers = @(Measure-LocalPing $servers)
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
    # Start with the user's selection, then test every remaining IP in ping order.
    $attempts = @($selected) + @($ordered | Where-Object { $_.IP -ne $selected.IP })
    Write-Host ('Will test up to ' + $attempts.Count + ' relays in this country, stopping at the first verified internet path.') -ForegroundColor Yellow
    $failedIps = @()
    $profiles = @(Get-VpnConnection -ErrorAction SilentlyContinue | Where-Object { $_.Name -like 'GameLoc-*' })
    foreach ($old in $profiles) { & rasdial.exe $old.Name /disconnect | Out-Null }
    $connectedServer = $null

    $attemptIndex = 0
    foreach ($server in $attempts) {
        $attemptIndex++
        Write-Host ''
        Write-Host ('Relay test ' + $attemptIndex + ' of ' + $attempts.Count + ': ' + $server.IP) -ForegroundColor Cyan
        Write-Log ('RELAY TEST ' + $attemptIndex + '/' + $attempts.Count + ': ' + $server.IP)
        $profileName = 'GameLoc-' + $server.CountryShort + '-' + ($server.IP -replace '\.', '-')
        try {
            Remove-VpnConnection -Name $profileName -Force -ErrorAction SilentlyContinue
            Add-VpnConnection -Name $profileName -ServerAddress $server.IP -TunnelType L2tp -L2tpPsk 'vpn' -AuthenticationMethod MSChapv2 -EncryptionLevel Optional -Force | Out-Null
        } catch {
            Write-Host ('Profile setup failed for ' + $server.IP + ': ' + $_.Exception.Message) -ForegroundColor Red
            Write-Log ('PROFILE FAIL: ' + $server.IP + ' | ' + $_.Exception.Message)
            $failedIps += $server.IP
            continue
        }
        Write-Host ('Connecting to ' + $server.CountryLong + ' (' + $server.IP + ')...') -ForegroundColor Cyan
        $dialOutput = @(& rasdial.exe $profileName 'vpn' 'vpn' 2>&1)
        $dialCode = $LASTEXITCODE
        foreach ($line in $dialOutput) { Write-Host $line; Write-Log ('RASDIAL: ' + $line) }
        $state = (Get-VpnConnection -Name $profileName -ErrorAction SilentlyContinue).ConnectionStatus
        if ($dialCode -eq 0 -and $state -eq 'Connected') {
            Write-Host 'Windows reports Connected. Waiting 5 seconds for VPN routes and DNS to settle...' -ForegroundColor Yellow
            Write-Log ('VPN STABILIZATION WAIT: ' + $server.IP + ' | seconds=5')
            Start-Sleep -Seconds 5
            $state = (Get-VpnConnection -Name $profileName -ErrorAction SilentlyContinue).ConnectionStatus
            if ($state -eq 'Connected') {
                $probe = Test-RelayData
                if ($probe.Ok) {
                    $connectedServer = $server
                    Write-Host ('Internet data verified via ' + $probe.Target) -ForegroundColor Green
                    Write-Log ('DATA VERIFIED: ' + $server.IP + ' via ' + $probe.Target)
                    Save-VerifiedServer $server
                    break
                }
                Write-Host ('Tunnel connected but no internet data (' + $probe.Error + '). Trying next relay...') -ForegroundColor Yellow
                Write-Log ('DATA PROBE FAIL: ' + $server.IP + ' | ' + $probe.Error)
            } else {
                Write-Host 'VPN disconnected during the stabilization wait.' -ForegroundColor Red
                Write-Log ('VPN DROPPED DURING STABILIZATION: ' + $server.IP)
            }
        } else {
            Write-Host ('VPN did not reach Connected state. RAS exit=' + $dialCode + ', status=' + $state) -ForegroundColor Yellow
            Write-Log ('VPN STATE FAIL: ' + $server.IP + ' | ras=' + $dialCode + ' | status=' + $state)
        }
        $failedIps += $server.IP
        & rasdial.exe $profileName /disconnect | Out-Null
        Remove-VpnConnection -Name $profileName -Force -ErrorAction SilentlyContinue
    }

    if ($connectedServer) {
        Write-Host ''
        Write-Host '*** VPN CONNECTED + INTERNET VERIFIED ***' -ForegroundColor Green
        Write-Host ('Profile: GameLoc-' + $connectedServer.CountryShort + '-' + ($connectedServer.IP -replace '\.', '-'))
        Run-SpeedTest ('GameLoc-' + $connectedServer.CountryShort + '-' + ($connectedServer.IP -replace '\.', '-'))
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
    $profiles = @(Get-VpnConnection -ErrorAction SilentlyContinue | Where-Object { $_.Name -like 'GameLoc-*' })
    if ($profiles.Count -eq 0) { Write-Host 'No GameLoc VPN profile found.' -ForegroundColor DarkYellow; return }
    foreach ($profile in $profiles) {
        Write-Host ('Disconnecting ' + $profile.Name + '...') -ForegroundColor Cyan
        & rasdial.exe $profile.Name /disconnect
    }
    Write-Host 'Disconnect command finished.' -ForegroundColor Green
}

Start-Log
while ($true) {
    Clear-Host
    Write-Host '==============================================' -ForegroundColor DarkCyan
    Write-Host '       Free Game Location Switcher' -ForegroundColor Cyan
    Write-Host 'Public volunteer VPN relays may be slow, unavailable, or observe metadata.' -ForegroundColor Yellow
    Write-Host '=============================================='
    Write-Host '1. Refresh IP list and connect / switch server' -ForegroundColor Cyan
    Write-Host '2. Disconnect this tool' -ForegroundColor Cyan
    Write-Host '3. Exit' -ForegroundColor Cyan
    $choice = Read-Host 'Select'
    if ($choice -eq '1') {
        Connect-Flow
        [void](Read-Host 'Press Enter to return to menu')
    } elseif ($choice -eq '2') {
        Disconnect-Flow
        [void](Read-Host 'Press Enter to return to menu')
    } elseif ($choice -eq '3') {
        break
    } else {
        Write-Host 'Choose 1, 2, or 3.' -ForegroundColor Red
        Start-Sleep -Seconds 1
    }
}
::PS-END::
