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
    $rows = @($Items | Where-Object { $_.IP } | Sort-Object IP -Unique | Select-Object CountryLong,CountryShort,IP,Ping,NumVpnSessions,CheckType,VerifiedUtc,OpenVPN_ConfigData_Base64)
    if ($rows.Count -gt 0) {
        $rows | Export-Csv -LiteralPath $script:CachePath -Delimiter "`t" -NoTypeInformation -Encoding UTF8
    } else {
        'CountryLong`tCountryShort`tIP`tPing`tNumVpnSessions`tCheckType`tVerifiedUtc`tOpenVPN_ConfigData_Base64' | Set-Content -LiteralPath $script:CachePath -Encoding UTF8
    }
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

function Find-OpenVpnExecutable {
    $candidates = @()
    if ($env:ProgramFiles) { $candidates += (Join-Path $env:ProgramFiles 'OpenVPN\bin\openvpn.exe') }
    if (${env:ProgramFiles(x86)}) { $candidates += (Join-Path ${env:ProgramFiles(x86)} 'OpenVPN\bin\openvpn.exe') }
    foreach ($candidate in $candidates) {
        if ($candidate -and (Test-Path -LiteralPath $candidate)) { return (Resolve-Path -LiteralPath $candidate).Path }
    }
    return $null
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

function Ensure-OpenVpnExecutable {
    $exe = Find-OpenVpnExecutable
    if (-not $exe) {
        Write-Host 'OpenVPN Community is not installed.' -ForegroundColor Yellow
        $answer = Read-Host 'Install the official free OpenVPN Community client using winget? (Y/N)'
        if ($answer -notmatch '^(?i:y|yes)$') { return $null }
    }
    if (-not (Request-OpenVpnElevation)) { return $null }
    if ($exe) { return $exe }

    $winget = Get-Command winget.exe -ErrorAction SilentlyContinue
    if (-not $winget) {
        Write-Host 'winget was not found. Install OpenVPN Community from https://openvpn.net/community-downloads/ and run this BAT again.' -ForegroundColor Red
        Write-Log 'OPENVPN INSTALL: winget.exe not found'
        return $null
    }
    Write-Host 'Installing OpenVPN Community. Windows may request administrator approval...' -ForegroundColor Cyan
    Write-Log 'OPENVPN INSTALL: winget install OpenVPNTechnologies.OpenVPN'
    & $winget.Source install --id OpenVPNTechnologies.OpenVPN --exact --source winget --accept-source-agreements --accept-package-agreements
    $installCode = $LASTEXITCODE
    Write-Log ('OPENVPN INSTALL EXIT: ' + $installCode)
    if ($installCode -ne 0) {
        Write-Host ('OpenVPN installation did not finish (winget exit ' + $installCode + ').') -ForegroundColor Red
        return $null
    }
    Start-Sleep -Seconds 2
    $exe = Find-OpenVpnExecutable
    if (-not $exe) { Write-Host 'OpenVPN was installed, but openvpn.exe was not found. Restart this BAT and try again.' -ForegroundColor Red; return $null }
    Write-Host ('OpenVPN ready: ' + $exe) -ForegroundColor Green
    return $exe
}

function Start-OpenVpnRelay($Server, [string]$Executable) {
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
        $process = Start-Process -FilePath $Executable -ArgumentList $arguments -PassThru -WindowStyle Hidden -ErrorAction Stop
    } catch {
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
    if (-not $ready) {
        if (-not $errorText) { $errorText = 'OpenVPN handshake timed out after 30 seconds.' }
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
    Write-Log ('OPENVPN INITIALIZED: ' + $Server.IP + ' | pid=' + $process.Id)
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

function Run-SpeedTest($ProfileName, $OpenVpnState) {
    if ($OpenVpnState) { $active = Test-OpenVpnActive $OpenVpnState }
    else { $active = ((Get-VpnConnection -Name $ProfileName -ErrorAction SilentlyContinue).ConnectionStatus -eq 'Connected') }
    if (-not $active) {
        Write-Host '*** VPN DISCONNECTED ***' -ForegroundColor Red
        Write-Host 'The VPN process or Windows connection is no longer active.' -ForegroundColor Red
        Write-Log 'STATUS BEFORE SPEED TEST: DISCONNECTED'
        Write-OpenVpnLogTail $OpenVpnState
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
    if ($OpenVpnState) { $active = Test-OpenVpnActive $OpenVpnState }
    else { $active = ((Get-VpnConnection -Name $ProfileName -ErrorAction SilentlyContinue).ConnectionStatus -eq 'Connected') }
    if ($active) { Write-Host 'Status after test: CONNECTED' -ForegroundColor Green; Write-Log 'STATUS AFTER TEST: CONNECTED' }
    else { Write-Host 'Status after test: DISCONNECTED' -ForegroundColor Red; Write-Log 'STATUS AFTER TEST: DISCONNECTED'; Write-OpenVpnLogTail $OpenVpnState }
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
    $openVpnCount = @($ordered | Where-Object { $_.OpenVPN_ConfigData_Base64 }).Count
    $openVpnExe = $null
    $useOpenVpn = $false
    if ($openVpnCount -gt 0) {
        Write-Host ('OpenVPN profiles available for ' + $openVpnCount + ' relays.') -ForegroundColor Cyan
        $openVpnExe = Ensure-OpenVpnExecutable
        if ($openVpnExe) { $useOpenVpn = $true }
    } else {
        Write-Host 'These saved entries do not contain OpenVPN profiles; an online refresh is needed for the modern protocol.' -ForegroundColor Yellow
    }
    if (-not $useOpenVpn) {
        $legacyAnswer = Read-Host 'OpenVPN is not ready. Try the older L2TP connection method instead? (Y/N)'
        if ($legacyAnswer -notmatch '^(?i:y|yes)$') { Write-Host 'Connection attempt cancelled.' -ForegroundColor DarkYellow; return }
        Write-Log 'CONNECTION METHOD: L2TP/IPsec legacy fallback'
    } else {
        Write-Host 'Connection method: OpenVPN Community (modern protocol).' -ForegroundColor Green
        Write-Log 'CONNECTION METHOD: OpenVPN Community'
    }
    # Start with the user's selection, then test every remaining IP in ping order.
    $attempts = @($selected) + @($ordered | Where-Object { $_.IP -ne $selected.IP })
    Write-Host ('Will test up to ' + $attempts.Count + ' relays in this country, stopping at the first verified internet path.') -ForegroundColor Yellow
    $failedIps = @()
    if (Test-Path -LiteralPath $script:OpenVpnStatePath) { Stop-OpenVpnRelay }
    $profiles = @(Get-VpnConnection -ErrorAction SilentlyContinue | Where-Object { $_.Name -like 'GameLoc-*' })
    foreach ($old in $profiles) { & rasdial.exe $old.Name /disconnect | Out-Null }
    $connectedServer = $null
    $connectedOpenVpnState = $null

    $attemptIndex = 0
    foreach ($server in $attempts) {
        $attemptIndex++
        Write-Host ''
        Write-Host ('Relay test ' + $attemptIndex + ' of ' + $attempts.Count + ': ' + $server.IP) -ForegroundColor Cyan
        Write-Log ('RELAY TEST ' + $attemptIndex + '/' + $attempts.Count + ': ' + $server.IP)
        $profileName = 'GameLoc-' + $server.CountryShort + '-' + ($server.IP -replace '\.', '-')
        if ($useOpenVpn) {
            $openResult = Start-OpenVpnRelay $server $openVpnExe
            if (-not $openResult.Ok) {
                Write-Host ('OpenVPN failed for ' + $server.IP + ': ' + $openResult.Error) -ForegroundColor Yellow
                Write-Log ('OPENVPN RELAY FAIL: ' + $server.IP + ' | ' + $openResult.Error)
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
            if (Test-OpenVpnActive $attemptOpenVpnState) {
                $probe = Test-RelayData
                if ($probe.Ok) {
                    $connectedServer = $server
                    $connectedOpenVpnState = $attemptOpenVpnState
                    Write-Host ('OpenVPN internet data verified via ' + $probe.Target) -ForegroundColor Green
                    Write-Log ('OPENVPN DATA VERIFIED: ' + $server.IP + ' via ' + $probe.Target)
                    Save-VerifiedServer $server
                    break
                }
                Write-Host ('OpenVPN was up but no internet data passed (' + $probe.Error + '). Trying next relay...') -ForegroundColor Yellow
                Write-Log ('OPENVPN DATA PROBE FAIL: ' + $server.IP + ' | ' + $probe.Error)
                Write-OpenVpnLogTail $attemptOpenVpnState
            } else {
                Write-Host 'OpenVPN disconnected before the data test.' -ForegroundColor Red
                Write-Log ('OPENVPN DROPPED BEFORE DATA TEST: ' + $server.IP)
                Write-OpenVpnLogTail $attemptOpenVpnState
            }
            $failedIps += $server.IP
            Stop-OpenVpnRelay
            continue
        }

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
    if ($profiles.Count -eq 0 -and -not $hadOpenVpnState) { Write-Host 'No GameLoc VPN profile found.' -ForegroundColor DarkYellow; return }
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
