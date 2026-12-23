$ErrorActionPreference = 'Continue'
$ws = $env:GITHUB_WORKSPACE
$out = Join-Path $env:RUNNER_TEMP 'preview'
New-Item -ItemType Directory -Force -Path $out, "$out\app", "$out\work\gui", "$out\shots" | Out-Null
$log = "$out\preview.log"
function Note($s) { Add-Content $log ([string]$s); Write-Host $s }
function Send-Blob([string]$path) {
    $body = @{ content = [Convert]::ToBase64String([IO.File]::ReadAllBytes($path)); encoding = 'base64' } | ConvertTo-Json -Compress
    $r = Invoke-RestMethod -Method Post -Uri "https://api.github.com/repos/$env:GITHUB_REPOSITORY/git/blobs" -Headers @{ Authorization = "token $env:GH_TOKEN"; 'User-Agent' = 'window-preview' } -Body $body -ContentType 'application/json'
    return $r.sha
}
try {
    Note ('PowerShell ' + $PSVersionTable.PSVersion + ' on ' + [Environment]::OSVersion.VersionString)
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    try { Set-DisplayResolution -Width 1600 -Height 900 -Force | Out-Null } catch { Note "resolution: $_" }
    Note ('screen ' + [System.Windows.Forms.Screen]::PrimaryScreen.Bounds + ' work ' + [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea)

    # ---- 0) static checks with the real parser ----
    $bat0 = [IO.File]::ReadAllText("$ws\Arena-Chrome-Proxy.bat")
    $code0 = $bat0.Substring($bat0.IndexOf('###' + 'PSCODE###') + 12)
    $tok = $null; $err = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseInput($code0, [ref]$tok, [ref]$err)
    Note ('syntax errors: ' + @($err).Count)
    foreach ($e in @($err) | Select-Object -First 5) { Note ('  ' + $e.Extent.StartLineNumber + ': ' + $e.Message) }
    $funcs = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true) | ForEach-Object { $_.Name })
    Note ('functions: ' + $funcs.Count + ', duplicate names: ' + (@($funcs | Group-Object | Where-Object { $_.Count -gt 1 } | ForEach-Object { $_.Name }) -join ' '))
    $names = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.GetCommandName() } | Where-Object { $_ } | Sort-Object -Unique)
    Note ('unresolved commands: ' + (@($names | Where-Object { $funcs -notcontains $_ -and -not (Get-Command $_ -ErrorAction SilentlyContinue) }) -join ' '))
    if (Get-Module -ListAvailable PSScriptAnalyzer) {
        $rules = @{ IncludeRules = @('PSUseCompatibleSyntax'); Rules = @{ PSUseCompatibleSyntax = @{ Enable = $true; TargetVersions = @('3.0', '5.1') } } }
        $found = @(Invoke-ScriptAnalyzer -ScriptDefinition $code0 -Settings $rules)
        Note ('PS 3.0 syntax problems: ' + $found.Count)
        foreach ($f0 in $found | Select-Object -First 5) { Note ('  ' + $f0.Line + ': ' + $f0.Message) }
    } else { Note 'PSScriptAnalyzer not available' }

    # a comma inside method or constructor parentheses splits the arguments, not the operator
    function Find-CommaTraps($tree) {
        foreach ($m in $tree.FindAll({ param($n) $n -is [System.Management.Automation.Language.InvokeMemberExpressionAst] }, $true)) {
            $a = @($m.Arguments)
            for ($i = 0; $i -lt $a.Count - 1; $i++) {
                if ($a[$i] -is [System.Management.Automation.Language.BinaryExpressionAst] -and [string]$a[$i].Operator -match 'Format|replace|split|Join|eq$|ne$') {
                    '{0}: {1}' -f $m.Extent.StartLineNumber, $m.Extent.Text
                }
            }
        }
        foreach ($x in $tree.FindAll({ param($n) $n -is [System.Management.Automation.Language.BinaryExpressionAst] }, $true)) {
            $array = [System.Management.Automation.Language.ArrayLiteralAst]
            if ([string]$x.Operator -match '^(Plus|Minus|Multiply|Divide|Rem)$' -and ($x.Left -is $array -or $x.Right -is $array)) {
                '{0}: {1}' -f $x.Extent.StartLineNumber, $x.Extent.Text
            }
        }
    }
    $sample = [System.Management.Automation.Language.Parser]::ParseInput('[x]::Y(($a) -replace ''b'', ''''); New-Object P(10, $y + 5)', [ref]$tok, [ref]$err)
    Note ('comma-trap detector self-test (expect 2): ' + @(Find-CommaTraps $sample).Count)
    $traps = @(Find-CommaTraps $ast)
    Note ('comma traps in the script: ' + $traps.Count)
    foreach ($t in $traps | Select-Object -First 20) { Note ('  ' + $t) }

    # ---- 1) the real launcher, exactly as a user would run it ----
    $ld = Join-Path $env:RUNNER_TEMP 'launcher'
    New-Item -ItemType Directory -Force -Path $ld | Out-Null
    Copy-Item "$ws\Arena-Chrome-Proxy.bat" $ld
    $flag = "$env:LOCALAPPDATA\ArenaProxyChrome\gui_ready.flag"
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $p = Start-Process cmd.exe -PassThru -ArgumentList "/c `"`"$ld\Arena-Chrome-Proxy.bat`" < NUL > `"$out\launcher.log`" 2>&1`""
    $done = $p.WaitForExit(90000)
    Note ("launcher: exited=$done code=$($p.ExitCode) after $([int]$sw.Elapsed.TotalSeconds)s flag=" + (@(Get-Content $flag -ErrorAction SilentlyContinue) -join ' '))
    Start-Sleep -Seconds 4
    $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
    $bmp = New-Object System.Drawing.Bitmap($b.Width, $b.Height)
    $g = [System.Drawing.Graphics]::FromImage($bmp); $g.CopyFromScreen(0, 0, 0, 0, $b.Size); $g.Dispose()
    $bmp.Save("$out\shots\z-launcher.png", [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
    $wins = @(Get-WmiObject Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -like '*-Mode gui*' -and $_.CommandLine -like '*ArenaProxyChrome*' })
    Note ('window processes: ' + $wins.Count)
    foreach ($w in $wins) { Stop-Process -Id $w.ProcessId -Force -ErrorAction SilentlyContinue }
    if (-not $done) { try { $p.Kill() } catch {} }
    Note ('--- launcher.log'); foreach ($l in @(Get-Content "$out\launcher.log" -ErrorAction SilentlyContinue | Select-Object -Last 15)) { Note $l }
    foreach ($l in @(Get-Content "$env:LOCALAPPDATA\ArenaProxyChrome\gui_error.txt" -ErrorAction SilentlyContinue)) { Note "gui_error: $l" }

    # ---- 2) a scripted walk through the window with a fake engine ----
    $bat = [IO.File]::ReadAllText("$ws\Arena-Chrome-Proxy.bat")
    $mark = '###' + 'PSCODE###'
    $code = $bat.Substring($bat.IndexOf($mark) + $mark.Length)
    $needle = '[System.Windows.Forms.Application]::Run($script:Frm)'
    if ($code.IndexOf($needle) -lt 0) { throw 'hook point not found' }
    $code = $code.Replace($needle, "if (`$env:PREVIEW_DRIVER) { . `$env:PREVIEW_DRIVER }`r`n    " + $needle)
    [IO.File]::WriteAllText("$out\app\finder.ps1", $code)
    Copy-Item "$ws\.ci\fake_engine.ps1" $out
    . "$ws\.ci\sample.ps1" -Out $out

    $stats = Start-Process python -PassThru -WindowStyle Hidden -ArgumentList "`"$ws\.ci\stats.py`" `"$out`""
    for ($i = 0; $i -lt 50 -and -not (Test-Path "$out\stats.port"); $i++) { Start-Sleep -Milliseconds 100 }

    $env:PREVIEW_DIR = $out
    $env:PREVIEW_DRIVER = "$ws\.ci\driver.ps1"
    $env:PREVIEW_LOG = $log
    $env:PREVIEW_SHOTS = "$out\shots"
    $env:ARENA_SELF = "$out\app\Arena-Chrome-Proxy.bat"
    foreach ($v in 'ARENA_P_CHROME', 'ARENA_P_EDGE', 'ARENA_P_FIREFOX') { Set-Item "env:$v" "$env:SystemRoot\System32\where.exe" }
    $a = "-NoProfile -ExecutionPolicy Bypass -STA -File `"$out\app\finder.ps1`" -Mode gui -WorkDir `"$out\work`" -SaveFile `"$out\app\Arena-Saved-Proxies.txt`" -ForGui -GuiLog `"$out\work\gui\window.log`""
    $p = Start-Process powershell.exe -PassThru -WindowStyle Hidden -ArgumentList $a
    if (-not $p.WaitForExit(240000)) { Note 'window did not finish - killed'; try { $p.Kill() } catch {} }
    Note ('window exit code ' + $p.ExitCode)
    foreach ($l in @(Get-Content "$out\work\gui_error.txt" -ErrorAction SilentlyContinue)) { Note "gui_error: $l" }

    # ---- 3) 125% Windows scaling on a 1366x768 laptop screen (sizes and fonts enlarged) ----
    try { Set-DisplayResolution -Width 1366 -Height 768 -Force | Out-Null } catch { Note "resolution: $_" }
    Note ('screen ' + [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea)
    $big = $code.Replace('$script:UiScale = [double]$gfx.DpiX / 96', '$script:UiScale = [double]$gfx.DpiX / 96 * 1.25')
    $big = [regex]::Replace($big, "Font\('(Segoe UI|Consolas)', ([\d.]+)", { param($m) "Font('" + $m.Groups[1].Value + "', " + ([double]$m.Groups[2].Value * 1.25).ToString([Globalization.CultureInfo]::InvariantCulture) })
    [IO.File]::WriteAllText("$out\app\finder125.ps1", $big)
    Remove-Item "$out\go" -ErrorAction SilentlyContinue
    $env:PREVIEW_SHORT = '1'
    $a = $a.Replace('finder.ps1', 'finder125.ps1')
    $p = Start-Process powershell.exe -PassThru -WindowStyle Hidden -ArgumentList $a
    if (-not $p.WaitForExit(120000)) { Note 'scaled window did not finish - killed'; try { $p.Kill() } catch {} }
    Note ('scaled window exit code ' + $p.ExitCode)
    foreach ($l in @(Get-Content "$out\work\gui_error.txt" -ErrorAction SilentlyContinue)) { Note "gui_error: $l" }

    # ---- 4) reopen the window while the browser is still connected ----
    $env:PREVIEW_SHORT = 'restore'
    $p = Start-Process powershell.exe -PassThru -WindowStyle Hidden -ArgumentList ($a.Replace('finder125.ps1', 'finder.ps1'))
    if (-not $p.WaitForExit(60000)) { Note 'reopened window did not finish - killed'; try { $p.Kill() } catch {} }
    Note ('reopened window exit code ' + $p.ExitCode)
    try { $stats.Kill() } catch {}
}
catch { Note ('HARNESS ERROR: ' + $_ + "`r`n" + $_.ScriptStackTrace) }
finally {
    $lines = @()
    foreach ($f in @(Get-ChildItem "$out\shots\*.png" -ErrorAction SilentlyContinue | Sort-Object Name)) { $lines += ($f.BaseName + '=' + (Send-Blob $f.FullName)) }
    $lines += ('log=' + (Send-Blob $log))
    Write-Host ('::notice title=preview::' + ($lines -join ' '))
}
