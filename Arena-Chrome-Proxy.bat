@echo off
setlocal EnableExtensions EnableDelayedExpansion
title Arena.ai - Auto Proxy v3.2 (TOP 100 by ping, Windows 7+)
color 0B

rem ============================================================================
rem  Arena-Chrome-Proxy.bat
rem  - Downloads FRESH free-proxy lists on every run (lists update hourly)
rem  - Fast TCP pre-scan -> keeps only closest / lowest-ping proxies
rem  - STRICT test: the proxy must load the REAL arena.ai page and pass a
rem    real-Chrome render test (not just connect) - filters out proxies
rem    that Cloudflare blocks with an endless 'Just a moment' page
rem  - Launches Chrome through ONE stable proxy (v1 switched proxies
rem    mid-session; the changing IP made Cloudflare loop forever)
rem  - Your normal Chrome, Windows proxy settings and other apps: NOT touched
rem  - Remember the last working proxies for a near-instant next start
rem  - Optional [6] direct HTTPS check for the Arena Breakout: Infinite
rem    website and Steam; it does NOT route game traffic or bypass region locks
rem  - Use /breakout-check to run that check before browser/curl setup
rem
rem  SAFETY: Free proxies are NOT private. Proxy launch is ONLY for arena.ai.
rem  The game check is direct website reachability, not a game-server test.
rem  Never enter banking / important passwords through a free proxy, and if
rem  Chrome ever shows a certificate warning, close the window immediately
rem  and choose another proxy.
rem ============================================================================

set "TARGET_URL=https://arena.ai/"
set "PS_EXE=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if not exist "%PS_EXE%" set "PS_EXE=powershell.exe"
if /i "%~1"=="/breakout-check" set "DIAG_EARLY=1"
if defined DIAG_EARLY goto BREAKOUT_CHECK
set "WORKDIR=%LOCALAPPDATA%\ArenaProxyChrome"
set "PROFILE=%WORKDIR%\ChromeProfileV2"
set "CACHE=%WORKDIR%\last_good.txt"
set "RESULT=%WORKDIR%\best_proxy.txt"
set "PS1FILE=%WORKDIR%\finder.ps1"

rem ---------------- Detect installed browsers ----------------
rem The automatic verification during the search uses a Chromium browser
rem when available. The user chooses the FINAL browser from a list shown
rem after a proxy has been found (see :LAUNCH below).
set "P_CHROME="
set "P_EDGE="
set "P_BRAVE="
set "P_FIREFOX="
set "P_OPERA="
set "P_OPERAGX="
set "P_VIVALDI="

for %%P in ("%ProgramFiles%\Google\Chrome\Application\chrome.exe" "%ProgramFiles(x86)%\Google\Chrome\Application\chrome.exe" "%LOCALAPPDATA%\Google\Chrome\Application\chrome.exe") do (
    if not defined P_CHROME if exist "%%~P" set "P_CHROME=%%~P"
)
if not defined P_CHROME (
    for /f "tokens=2*" %%A in ('reg query "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\chrome.exe" /ve 2^>nul') do set "P_CHROME=%%B"
)
for %%P in ("%ProgramFiles(x86)%\Microsoft\Edge\Application\msedge.exe" "%ProgramFiles%\Microsoft\Edge\Application\msedge.exe") do (
    if not defined P_EDGE if exist "%%~P" set "P_EDGE=%%~P"
)
for %%P in ("%ProgramFiles%\BraveSoftware\Brave-Browser\Application\brave.exe" "%ProgramFiles(x86)%\BraveSoftware\Brave-Browser\Application\brave.exe" "%LOCALAPPDATA%\BraveSoftware\Brave-Browser\Application\brave.exe") do (
    if not defined P_BRAVE if exist "%%~P" set "P_BRAVE=%%~P"
)
for %%P in ("%ProgramFiles%\Mozilla Firefox\firefox.exe" "%ProgramFiles(x86)%\Mozilla Firefox\firefox.exe" "%LOCALAPPDATA%\Mozilla Firefox\firefox.exe") do (
    if not defined P_FIREFOX if exist "%%~P" set "P_FIREFOX=%%~P"
)
for %%P in ("%LOCALAPPDATA%\Programs\Opera\opera.exe" "%ProgramFiles%\Opera\opera.exe" "%ProgramFiles(x86)%\Opera\opera.exe" "%LOCALAPPDATA%\Programs\Opera\launcher.exe" "%ProgramFiles%\Opera\launcher.exe" "%ProgramFiles(x86)%\Opera\launcher.exe") do (
    if not defined P_OPERA if exist "%%~P" set "P_OPERA=%%~P"
)
for %%P in ("%LOCALAPPDATA%\Programs\Opera GX\opera.exe" "%ProgramFiles%\Opera GX\opera.exe" "%ProgramFiles(x86)%\Opera GX\opera.exe" "%LOCALAPPDATA%\Programs\Opera GX\launcher.exe" "%ProgramFiles%\Opera GX\launcher.exe" "%ProgramFiles(x86)%\Opera GX\launcher.exe") do (
    if not defined P_OPERAGX if exist "%%~P" set "P_OPERAGX=%%~P"
)
for %%P in ("%LOCALAPPDATA%\Vivaldi\Application\vivaldi.exe" "%ProgramFiles%\Vivaldi\Application\vivaldi.exe" "%ProgramFiles(x86)%\Vivaldi\Application\vivaldi.exe") do (
    if not defined P_VIVALDI if exist "%%~P" set "P_VIVALDI=%%~P"
)

rem Browser used only for the automatic test inside the search
set "TESTBROWSER="
if defined P_CHROME set "TESTBROWSER=%P_CHROME%"
if not defined TESTBROWSER if defined P_EDGE set "TESTBROWSER=%P_EDGE%"
if not defined TESTBROWSER if defined P_BRAVE set "TESTBROWSER=%P_BRAVE%"
if not defined TESTBROWSER if defined P_VIVALDI set "TESTBROWSER=%P_VIVALDI%"
if not defined TESTBROWSER if defined P_OPERA set "TESTBROWSER=%P_OPERA%"
if not defined TESTBROWSER if defined P_OPERAGX set "TESTBROWSER=%P_OPERAGX%"
set "BROWSER=%TESTBROWSER%"
set "BROWSERNAME=Not chosen yet"
set "BTYPE=chromium"

rem Numbered list of installed browsers (shown at the end)
set "BCOUNT=0"
if defined P_CHROME (
    set /a BCOUNT+=1
    set "BNAME_!BCOUNT!=Google Chrome"
    set "BPATH_!BCOUNT!=!P_CHROME!"
    set "BTYPE_!BCOUNT!=chromium"
    set "BKEY_!BCOUNT!=Chrome"
)
if defined P_EDGE (
    set /a BCOUNT+=1
    set "BNAME_!BCOUNT!=Microsoft Edge"
    set "BPATH_!BCOUNT!=!P_EDGE!"
    set "BTYPE_!BCOUNT!=chromium"
    set "BKEY_!BCOUNT!=Edge"
)
if defined P_BRAVE (
    set /a BCOUNT+=1
    set "BNAME_!BCOUNT!=Brave"
    set "BPATH_!BCOUNT!=!P_BRAVE!"
    set "BTYPE_!BCOUNT!=chromium"
    set "BKEY_!BCOUNT!=Brave"
)
if defined P_FIREFOX (
    set /a BCOUNT+=1
    set "BNAME_!BCOUNT!=Mozilla Firefox"
    set "BPATH_!BCOUNT!=!P_FIREFOX!"
    set "BTYPE_!BCOUNT!=firefox"
    set "BKEY_!BCOUNT!=Firefox"
)
if defined P_OPERA (
    set /a BCOUNT+=1
    set "BNAME_!BCOUNT!=Opera"
    set "BPATH_!BCOUNT!=!P_OPERA!"
    set "BTYPE_!BCOUNT!=chromium"
    set "BKEY_!BCOUNT!=Opera"
)
if defined P_OPERAGX (
    set /a BCOUNT+=1
    set "BNAME_!BCOUNT!=Opera GX"
    set "BPATH_!BCOUNT!=!P_OPERAGX!"
    set "BTYPE_!BCOUNT!=chromium"
    set "BKEY_!BCOUNT!=OperaGX"
)
if defined P_VIVALDI (
    set /a BCOUNT+=1
    set "BNAME_!BCOUNT!=Vivaldi"
    set "BPATH_!BCOUNT!=!P_VIVALDI!"
    set "BTYPE_!BCOUNT!=chromium"
    set "BKEY_!BCOUNT!=Vivaldi"
)
:MENU
cls
echo ============================================================
echo            Arena.ai  ^<--^>  Auto-Proxy v3.2
echo ============================================================
echo  Browser : you choose it at the END, after the search (%BCOUNT% found)
echo  Windows : 7 SP1 / 8 / 8.1 / 10 / 11 supported
echo  Target  : %TARGET_URL%
echo  Profile : a separate one is made for the browser you choose
echo ------------------------------------------------------------
echo  [1] TOP 100 LIST  (DEFAULT - just press Enter)
echo      Fresh list sorted by PING + COUNTRY. Suggested ones in color.
echo      YOU choose the proxy by its number.
echo  [2] Automatic pick
echo      The script chooses a suggested proxy for you
echo      (last working ones first, then searches fresh)
echo  [3] Automatic fresh search
echo      Ignore the saved proxies, script chooses a fresh suggested one
echo  [4] Instant start
echo      Uses the last proxy WITHOUT testing it
echo  [5] Exit
echo  [6] Arena Breakout: Infinite basic network check
echo      Direct HTTPS check only; it does not route game traffic.
echo  Run with /breakout-check to test before browser/curl setup.
echo ------------------------------------------------------------
set "CHOICE=1"
set /p "CHOICE=Choose [1-6] then press Enter (default = 1): "
if "!CHOICE!"=="5" exit /b 0
if "!CHOICE!"=="6" goto BREAKOUT_CHECK
if "%BCOUNT%"=="0" goto NO_BROWSER
if "!CHOICE!"=="4" goto INSTANT
set "MODE=top100"
if "!CHOICE!"=="2" set "MODE=fast"
if "!CHOICE!"=="3" set "MODE=full"
goto PREPARE_CURL

:BREAKOUT_CHECK
cls
echo ============================================================
echo  Arena Breakout: Infinite - basic network diagnostics
echo ============================================================
echo  Direct HTTPS checks to the official game website and Steam.
echo  No proxy is used; routing and game files are not changed.
echo  This does not test game login/match servers or bypass region locks.
echo.
"%PS_EXE%" -NoProfile -Command "$targets=@(@{Name='Arena Breakout: Infinite';Url='https://www.arenabreakoutinfinite.com/'},@{Name='Steam Store';Url='https://store.steampowered.com/'}); try{[Net.ServicePointManager]::SecurityProtocol=[Net.ServicePointManager]::SecurityProtocol -bor 3072}catch{}; foreach($t in $targets){$sw=[Diagnostics.Stopwatch]::StartNew();$resp=$null;try{$req=[Net.HttpWebRequest]::Create($t.Url);$req.Method='GET';$req.Timeout=10000;$req.ReadWriteTimeout=10000;$req.AllowAutoRedirect=$true;$req.Proxy=$null;try{$req.AddRange(0,0)}catch{};$resp=$req.GetResponse();$code=[int]$resp.StatusCode;$resp.Close();$sw.Stop();Write-Host ($t.Name+': HTTP '+$code+' in '+$sw.ElapsedMilliseconds+' ms')}catch{$sw.Stop();$resp=$_.Exception.Response;if($resp){$code=[int]$resp.StatusCode;$resp.Close();Write-Host ($t.Name+': HTTP '+$code+' in '+$sw.ElapsedMilliseconds+' ms')}else{Write-Host ($t.Name+': FAILED - '+$_.Exception.Message)}}}"
echo.
echo Basic website check only; an HTTP error may be a site or region policy.
pause
if defined DIAG_EARLY exit /b 0
goto MENU

:INSTANT
if not exist "%CACHE%" (
    echo.
    echo [*] No saved proxy yet. Building the TOP 100 list first...
    set "MODE=top100"
    goto PREPARE_CURL
)
set "PROXY="
for /f "usebackq delims=" %%L in ("%CACHE%") do if not defined PROXY set "PROXY=%%L"
if not defined PROXY (
    echo.
    echo [*] Saved proxy file is empty. Building the TOP 100 list...
    set "MODE=top100"
    goto PREPARE_CURL
)
echo.
echo [*] Using last saved proxy (not tested): %PROXY%
set "GRADE=UNTESTED"
set "IDX=0"
goto LAUNCH

:NO_BROWSER
echo.
echo [ERROR] No supported browser was found on this PC.
echo Install Google Chrome, Edge, Brave or Firefox to use proxy-launch modes.
echo The direct network check and Exit options do not require a browser.
echo.
pause
exit /b 1

:PREPARE_CURL
if not exist "%WORKDIR%" mkdir "%WORKDIR%" >nul 2>&1
rem ---------------- Find or download curl ----------------
rem Windows 10 1803+ / 11 include curl.exe. Windows 7/8 do not, so there
rem the OFFICIAL portable curl from curl.se is downloaded once (about
rem 8 MB, SHA-256 checked) into the work folder. Nothing is installed.
set "TOOLSDIR=%WORKDIR%\Tools"
set "CURLDIR=%TOOLSDIR%\curl"
set "CURL_EXE="
if exist "%SystemRoot%\System32\curl.exe" set "CURL_EXE=%SystemRoot%\System32\curl.exe"
if not defined CURL_EXE if exist "%ProgramFiles%\Git\mingw64\bin\curl.exe" set "CURL_EXE=%ProgramFiles%\Git\mingw64\bin\curl.exe"
if not defined CURL_EXE if exist "%ProgramFiles%\Git\usr\bin\curl.exe" set "CURL_EXE=%ProgramFiles%\Git\usr\bin\curl.exe"
if not defined CURL_EXE if exist "%CURLDIR%" for /r "%CURLDIR%" %%F in (curl.exe) do if not defined CURL_EXE if exist "%%F" set "CURL_EXE=%%F"
if not defined CURL_EXE for /f "delims=" %%C in ('where curl.exe 2^>nul') do if not defined CURL_EXE set "CURL_EXE=%%C"
if defined CURL_EXE (
    "%CURL_EXE%" --version >nul 2>&1
    if not errorlevel 1 goto CURL_READY
    echo [*] A curl.exe was found but it does not run - looking for another copy...
    set "CURL_EXE="
)
if not defined CURL_EXE if exist "%CURLDIR%" for /r "%CURLDIR%" %%F in (curl.exe) do if not defined CURL_EXE if exist "%%F" set "CURL_EXE=%%F"
if not defined CURL_EXE for /f "delims=" %%C in ('where curl.exe 2^>nul') do if not defined CURL_EXE set "CURL_EXE=%%C"
if defined CURL_EXE (
    "%CURL_EXE%" --version >nul 2>&1
    if not errorlevel 1 goto CURL_READY
    set "CURL_EXE="
)

echo.
echo [*] curl.exe was not found - this is normal on Windows 7/8.
echo [*] Downloading the official portable curl from curl.se (one time)...
if not exist "%TOOLSDIR%" mkdir "%TOOLSDIR%" >nul 2>&1
if not exist "%CURLDIR%" mkdir "%CURLDIR%" >nul 2>&1
set "CURL_ZIP=%TOOLSDIR%\curl.zip"
set "CURL_URL=https://curl.se/windows/dl-8.23.0_5/curl-8.23.0_5-win64-mingw.zip"
set "CURL_SHA256=b0af3896433242213f6d1388a104115e6dfdd3b16727e5b00c2ab0f48fbc904a"
if /i "%PROCESSOR_ARCHITECTURE%"=="x86" if not defined PROCESSOR_ARCHITEW6432 set "CURL_URL=https://web.archive.org/web/20260106010715/https://curl.se/windows/dl-8.15.0_5/curl-8.15.0_5-win32-mingw.zip"
if /i "%PROCESSOR_ARCHITECTURE%"=="x86" if not defined PROCESSOR_ARCHITEW6432 set "CURL_SHA256=54980467bfc32b8bca5c01a34fd1b383caa90918968c7d292c5f5c905ed02aa5"
if exist "%CURL_ZIP%" del "%CURL_ZIP%" >nul 2>&1

certutil -urlcache -split -f "%CURL_URL%" "%CURL_ZIP%" >nul 2>&1
set "ZIP_OK="
if exist "%CURL_ZIP%" for %%F in ("%CURL_ZIP%") do if %%~zF GTR 1000000 set "ZIP_OK=1"
if defined ZIP_OK goto CURL_VERIFY
"%PS_EXE%" -NoProfile -Command "try{[Net.ServicePointManager]::SecurityProtocol=3072}catch{}; $w=New-Object Net.WebClient; $w.Headers.Add('User-Agent','Mozilla/5.0'); $w.DownloadFile($env:CURL_URL,$env:CURL_ZIP)" >nul 2>&1
set "ZIP_OK="
if exist "%CURL_ZIP%" for %%F in ("%CURL_ZIP%") do if %%~zF GTR 1000000 set "ZIP_OK=1"
if defined ZIP_OK goto CURL_VERIFY
bitsadmin /transfer ArenaCurlDownload /priority foreground "%CURL_URL%" "%CURL_ZIP%" >nul 2>&1
set "ZIP_OK="
if exist "%CURL_ZIP%" for %%F in ("%CURL_ZIP%") do if %%~zF GTR 1000000 set "ZIP_OK=1"
if not defined ZIP_OK goto CURL_FAILED

:CURL_VERIFY
"%PS_EXE%" -NoProfile -Command "$sha=New-Object System.Security.Cryptography.SHA256Managed; $bytes=[IO.File]::ReadAllBytes($env:CURL_ZIP); $h=[BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-','').ToLower(); if($h -ne $env:CURL_SHA256){exit 2}" >nul 2>&1
if errorlevel 1 goto CURL_FAILED
echo [*] Download verified. Extracting...
"%PS_EXE%" -NoProfile -Command "$sh=New-Object -ComObject Shell.Application; $zip=$sh.NameSpace($env:CURL_ZIP); $dst=$sh.NameSpace($env:CURLDIR); if($zip -and $dst){$dst.CopyHere($zip.Items(),16)}" >nul 2>&1
set /a CURL_WAIT=0
set /a CURL_TEST_WAIT=0
:CURL_FIND
for /r "%CURLDIR%" %%F in (curl.exe) do if not defined CURL_EXE if exist "%%F" set "CURL_EXE=%%F"
if defined CURL_EXE goto CURL_TEST
set /a CURL_WAIT+=1
if %CURL_WAIT% GEQ 30 goto CURL_FAILED
timeout /t 1 /nobreak >nul
goto CURL_FIND

:CURL_FAILED
echo.
echo [ERROR] Could not download a working curl automatically.
echo Your internet may be blocking the download, or Windows 7 TLS is too old.
echo Manual fix: open https://curl.se/windows/ in your browser, download
echo the zip for your Windows (x64), extract it, and copy the "bin" folder
echo contents into:
echo   %CURLDIR%
echo Then run this file again. Windows 7 SP1 with .NET 4.5.2+ and
echo PowerShell 5.1 installed works best, but is not required.
echo.
pause
exit /b 1

:CURL_TEST
"%CURL_EXE%" --version >nul 2>&1
if not errorlevel 1 goto CURL_TEST_OK
set /a CURL_TEST_WAIT+=1
if %CURL_TEST_WAIT% GEQ 30 goto CURL_FAILED
timeout /t 1 /nobreak >nul
goto CURL_TEST
:CURL_TEST_OK
echo [*] Portable curl is ready: %CURL_EXE%

:CURL_READY
goto SEARCH

:SEARCH
echo.
echo [*] Preparing the search engine...
rem --- Extract the embedded PowerShell code (everything after the marker) ---
set "ARENA_SELF=%~f0"
set "PS1NEW=%PS1FILE%.new"
if exist "%PS1NEW%" del "%PS1NEW%" >nul 2>&1
if exist "%PS1FILE%" del "%PS1FILE%" >nul 2>&1
if exist "%PS1FILE%" goto PS1_FAILED
"%PS_EXE%" -NoProfile -Command "$m='#'*3+'PSCODE'+'#'*3; $t=[IO.File]::ReadAllText($env:ARENA_SELF); $i=$t.IndexOf($m); if($i -ge 0){[IO.File]::WriteAllText($env:PS1NEW,$t.Substring($i+$m.Length))}"
if not exist "%PS1NEW%" goto PS1_FAILED
findstr /C:"function Run-Top100" "%PS1NEW%" >nul 2>&1
if errorlevel 1 goto PS1_FAILED
move /y "%PS1NEW%" "%PS1FILE%" >nul 2>&1
if errorlevel 1 goto PS1_FAILED
if not exist "%PS1FILE%" goto PS1_FAILED
if exist "%RESULT%" del "%RESULT%" >nul 2>&1
echo [*] Working... In TOP 100 mode it measures the ping of hundreds of
echo     proxies and tests the best 100, so this can take 2 to 6 minutes.
echo     Do not close this window while it works.
echo.
"%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -File "%PS1FILE%" -Mode "%MODE%" -ResultFile "%RESULT%" -CacheFile "%CACHE%" -Target "%TARGET_URL%" -Browser "%TESTBROWSER%" -WorkDir "%WORKDIR%" -CurlPath "%CURL_EXE%"
if errorlevel 1 goto NOTFOUND
if not exist "%RESULT%" goto NOTFOUND
set "PROXY="
for /f "usebackq delims=" %%L in ("%RESULT%") do if not defined PROXY set "PROXY=%%L"
if not defined PROXY goto NOTFOUND
set "GRADE="
if exist "%WORKDIR%\grade.txt" for /f "usebackq delims=" %%L in ("%WORKDIR%\grade.txt") do if not defined GRADE set "GRADE=%%L"
set "IDX=0"
goto LAUNCH

:LAUNCH
if defined BROWSER_CHOSEN goto BROWSER_READY
echo.
echo ============================================================
echo  A proxy is ready: %PROXY%
echo  Which browser / app should open arena.ai?
echo ============================================================
for /L %%I in (1,1,%BCOUNT%) do call echo   [%%I] %%BNAME_%%I%%
echo ------------------------------------------------------------
echo  Just press Enter = use [1]
set "BSEL=1"
set /p "BSEL=Type the number of your browser, then Enter: "
set "BSEL_OK="
for /L %%I in (1,1,%BCOUNT%) do if "!BSEL!"=="%%I" set "BSEL_OK=1"
if not defined BSEL_OK echo Invalid number - using [1].
if not defined BSEL_OK set "BSEL=1"
call set "BROWSERNAME=%%BNAME_%BSEL%%%"
call set "BROWSER=%%BPATH_%BSEL%%%"
call set "BTYPE=%%BTYPE_%BSEL%%%"
call set "BKEY=%%BKEY_%BSEL%%%"
set "PROFILE=%WORKDIR%\Profile-%BKEY%"
if /i "%BKEY%"=="Chrome" set "PROFILE=%WORKDIR%\ChromeProfileV2"
if not exist "%PROFILE%" mkdir "%PROFILE%" >nul 2>&1
set "BROWSER_CHOSEN=1"
:BROWSER_READY
echo.
echo ============================================================
echo  Starting %BROWSERNAME% with proxy: %PROXY%
echo ============================================================
if "%GRADE%"=="BROWSER_VERIFIED" echo  Verification: PASSED - your browser really loaded arena.ai
if "%GRADE%"=="BROWSER_VERIFIED" echo  through this proxy during the test. This is the best result.
if "%GRADE%"=="ROOT_VERIFIED" echo  Verification: STRONG - the real arena.ai home page was received
if "%GRADE%"=="ROOT_VERIFIED" echo  through this proxy. It should open normally.
if "%GRADE%"=="FALLBACK" echo  Verification: NOT fully passed. If Cloudflare shows a checkbox,
if "%GRADE%"=="FALLBACK" echo  tick it and WAIT 30 seconds. If it loops, answer N below to
if "%GRADE%"=="FALLBACK" echo  switch to the next candidate proxy.
if "%GRADE%"=="UNTESTED" echo  Verification: skipped by you - instant mode.
echo  NOTE: If an OLD Arena-%BROWSERNAME% window (from this file) is still
echo  open, the new proxy will NOT apply until that window is closed.
echo  - Press Enter      : launch now (old window already closed)
echo  - Type K then Enter: force-close ONLY the old Arena window, then launch
set "KILLOLD="
set /p "KILLOLD=Your choice: "
if /i "!KILLOLD!"=="K" (
    "%PS_EXE%" -NoProfile -Command "Get-WmiObject Win32_Process | Where-Object { @('chrome.exe','msedge.exe','brave.exe','firefox.exe','opera.exe','vivaldi.exe') -contains $_.Name -and $_.CommandLine -like '*ArenaProxyChrome*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }"
    timeout /t 2 /nobreak >nul
)
rem Single stable proxy on purpose: Cloudflare ties its clearance to your
rem exit IP, so switching proxy mid-session (v1 behavior) caused endless
rem "Just a moment" loops. One stable proxy per launch.

:START_BROWSER
if /i "%BTYPE%"=="firefox" goto START_FIREFOX
start "" "%BROWSER%" --proxy-server="%PROXY%" --user-data-dir="%PROFILE%" --no-first-run --disable-quic --force-webrtc-ip-handling-policy=disable_non_proxied_udp --new-window "%TARGET_URL%"
goto STARTED_ASK

:START_FIREFOX
rem Firefox has no --proxy-server flag: write the proxy into its own
rem dedicated profile (user.js) and open that profile instead.
if not exist "%PROFILE%" mkdir "%PROFILE%" >nul 2>&1
for /f "tokens=1,2,3 delims=:/" %%A in ("%PROXY%") do (
    set "PSCHEME=%%A"
    set "PIP=%%B"
    set "PPORT=%%C"
)
> "%PROFILE%\user.js" echo user_pref("network.proxy.type", 1);
>> "%PROFILE%\user.js" echo user_pref("network.proxy.no_proxies_on", "localhost, 127.0.0.1");
>> "%PROFILE%\user.js" echo user_pref("network.proxy.socks_remote_dns", true);
if /i "%PSCHEME%"=="socks5" goto FF_SOCKS
>> "%PROFILE%\user.js" echo user_pref("network.proxy.http", "%PIP%");
>> "%PROFILE%\user.js" echo user_pref("network.proxy.http_port", %PPORT%);
>> "%PROFILE%\user.js" echo user_pref("network.proxy.ssl", "%PIP%");
>> "%PROFILE%\user.js" echo user_pref("network.proxy.ssl_port", %PPORT%);
goto FF_COMMON
:FF_SOCKS
>> "%PROFILE%\user.js" echo user_pref("network.proxy.socks", "%PIP%");
>> "%PROFILE%\user.js" echo user_pref("network.proxy.socks_port", %PPORT%);
>> "%PROFILE%\user.js" echo user_pref("network.proxy.socks_version", 5);
:FF_COMMON
>> "%PROFILE%\user.js" echo user_pref("network.http.http3.enable", false);
>> "%PROFILE%\user.js" echo user_pref("network.http.http3.enabled", false);
>> "%PROFILE%\user.js" echo user_pref("network.trr.mode", 5);
>> "%PROFILE%\user.js" echo user_pref("media.peerconnection.ice.default_address_only", true);
>> "%PROFILE%\user.js" echo user_pref("media.peerconnection.ice.proxy_only_if_behind_proxy", true);
start "" "%BROWSER%" -profile "%PROFILE%" -no-remote -new-window "%TARGET_URL%"

:STARTED_ASK
set /a SHOWNUM=%IDX%+1
echo.
echo ============================================================
echo  NOW CHECK THE %BROWSERNAME% WINDOW  (candidate %SHOWNUM%: %PROXY%)
echo ============================================================
echo  Give it up to 30 seconds. If Cloudflare shows a checkbox, tick it
echo  and wait. Did arena.ai OPEN?
echo    Enter or Y : YES, it works (this proxy will be remembered first)
echo    N          : NO / stuck on Cloudflare - try the NEXT proxy now
echo    Q          : Quit this black window, keep %BROWSERNAME% as it is
set "OPENED=Y"
set /p "OPENED=Your answer [Y/N/Q]: "
if /i "!OPENED!"=="N" goto NEXTPROXY
if /i "!OPENED!"=="Q" exit /b 0
rem User confirmed it works: remember THIS proxy at the top of the cache
"%PS_EXE%" -NoProfile -Command "$p=$env:PROXY; $rest=@(); if(Test-Path $env:CACHE){$rest=@(Get-Content $env:CACHE | Where-Object { $_ -and $_ -ne $p })}; Set-Content -Path $env:CACHE -Value (@($p)+$rest) -Encoding ASCII; Set-Content -Path $env:RESULT -Value $p -Encoding ASCII"
echo.
echo [Saved] Great - this working proxy is now remembered for next time.
echo  - This %BROWSERNAME% window has its OWN profile: your arena.ai login
echo    in it is saved for the next runs.
echo  - Closing that %BROWSERNAME% window = proxy OFF. Nothing else changed.
echo.
timeout /t 6 /nobreak >nul
exit /b 0

:NEXTPROXY
set /a IDX+=1
set "NEXT="
set "LISTFILE=%WORKDIR%\candidates.txt"
if not exist "%LISTFILE%" set "LISTFILE=%CACHE%"
set /a CAND_NO=-1
if exist "%LISTFILE%" for /f "usebackq delims=" %%L in ("%LISTFILE%") do (
    set /a CAND_NO+=1
    if !CAND_NO! EQU %IDX% if not defined NEXT set "NEXT=%%L"
)
if not defined NEXT goto CANDIDATES_DONE
set "PROXY=%NEXT%"
set "GRADE=NEXT"
echo.
echo [*] Closing the Arena %BROWSERNAME% window, trying next: %PROXY%
"%PS_EXE%" -NoProfile -Command "Get-WmiObject Win32_Process | Where-Object { @('chrome.exe','msedge.exe','brave.exe','firefox.exe','opera.exe','vivaldi.exe') -contains $_.Name -and $_.CommandLine -like '*ArenaProxyChrome*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }"
timeout /t 2 /nobreak >nul
goto START_BROWSER

:CANDIDATES_DONE
echo.
echo ============================================================
echo  [*] No more ready candidates in this list.
echo  Type R then Enter = build a fresh TOP 100 list
echo  Just Enter        = exit for now (you can also try again later,
echo                      the free lists refresh about every hour)
echo ============================================================
set "AGAIN="
set /p "AGAIN=Your choice [R/Enter]: "
if /i not "!AGAIN!"=="R" exit /b 0
set "MODE=top100"
set "IDX=0"
"%PS_EXE%" -NoProfile -Command "Get-WmiObject Win32_Process | Where-Object { @('chrome.exe','msedge.exe','brave.exe','firefox.exe','opera.exe','vivaldi.exe') -contains $_.Name -and $_.CommandLine -like '*ArenaProxyChrome*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }"
timeout /t 2 /nobreak >nul
goto SEARCH

:PS1_FAILED
echo [ERROR] Could not prepare finder.ps1 in "%WORKDIR%"
pause
exit /b 1

:NOTFOUND
echo.
echo ============================================================
echo  [*] No working proxy was found this time.
echo ============================================================
echo  Possible reasons:
echo   1) Your internet connection is down / very restricted right now
echo   2) The proxy-list sites themselves are unreachable at this moment
echo   3) All currently-listed free proxies are dead or blocked (this
echo      happens with free lists - they refresh every hour)
echo  Just try again in a few minutes, it usually works on a retry.
echo ============================================================
set "RETRY="
set /p "RETRY=Type R then Enter to build a fresh TOP 100 list, or just Enter to exit: "
if /i "!RETRY!"=="R" (
    set "MODE=top100"
    goto SEARCH
)
pause
exit /b 1

goto :EOF
###PSCODE###
param(
    [string]$Mode = 'fast',
    [Parameter(Mandatory=$true)][string]$ResultFile,
    [Parameter(Mandatory=$true)][string]$CacheFile,
    [string]$Target = 'https://arena.ai/',
    [string]$Browser = '',
    [string]$WorkDir = '',
    [string]$CurlPath = ''
)

$ErrorActionPreference = 'SilentlyContinue'
$ProgressPreference = 'SilentlyContinue'
try { [Net.ServicePointManager]::SecurityProtocol = ([Net.ServicePointManager]::SecurityProtocol -bor 3072) } catch {}
try { [Net.ServicePointManager]::SecurityProtocol = ([Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12) } catch {}
try { [Net.ServicePointManager]::Expect100Continue = $false } catch {}

$UA = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Safari/537.36'
$CurlExe = Join-Path $env:SystemRoot 'System32\curl.exe'
if ($CurlPath -and (Test-Path $CurlPath)) { $CurlExe = $CurlPath }
elseif (-not (Test-Path $CurlExe)) { $CurlExe = 'curl.exe' }
$Invariant = [Globalization.CultureInfo]::InvariantCulture
if (-not $WorkDir) { $WorkDir = Split-Path $ResultFile -Parent }
if ($WorkDir -and -not (Test-Path $WorkDir)) { New-Item -ItemType Directory -Path $WorkDir -Force | Out-Null }

# Stage-2 test endpoints:
# - $TestUrl : tiny favicon on arena.ai -> fast, honest speed measurement
# - $Target  : the real home page -> its HTML <title> proves the proxy gets
#              the REAL page and not a Cloudflare "Just a moment" page
$TestUrl = $Target
if ($Target -match 'arena\.ai') { $TestUrl = 'https://arena.ai/favicon.ico' }

$script:BrowserTestsDone = 0
$script:BrowserTestCap = 8
$script:BrowserFailed = @{}
$script:FallbackPool = @()

function Info($msg, $color) {
    if (-not $color) { $color = 'Cyan' }
    Write-Host $msg -ForegroundColor $color
}

function Parse-Proxies($text, $proto) {
    $list = New-Object System.Collections.ArrayList
    if (-not $text) { return @() }
    foreach ($m in [regex]::Matches([string]$text, '(\d{1,3}(?:\.\d{1,3}){3}):(\d{2,5})')) {
        # Reject invalid, private, shared, documentation, benchmark, and multicast IPs before probing.
        $parts = $m.Groups[1].Value.Split('.')
        if ($parts.Count -ne 4) { continue }
        $a = [int]$parts[0]; $b = [int]$parts[1]; $c = [int]$parts[2]; $d = [int]$parts[3]
        if ($a -gt 255 -or $b -gt 255 -or $c -gt 255 -or $d -gt 255) { continue }
        if ($a -eq 0 -or $a -eq 10 -or $a -eq 127 -or $a -ge 224 -or
            ($a -eq 100 -and $b -ge 64 -and $b -le 127) -or
            ($a -eq 169 -and $b -eq 254) -or
            ($a -eq 172 -and $b -ge 16 -and $b -le 31) -or
            ($a -eq 192 -and (($b -eq 0 -and $c -eq 0) -or $b -eq 168)) -or
            ($a -eq 192 -and (($b -eq 0 -and $c -eq 2) -or ($b -eq 88 -and $c -eq 99))) -or
            ($a -eq 198 -and ($b -eq 18 -or $b -eq 19 -or ($b -eq 51 -and $c -eq 100))) -or
            ($a -eq 203 -and $b -eq 0 -and $c -eq 113)) { continue }
        $port = [int]$m.Groups[2].Value
        if ($port -lt 1 -or $port -gt 65535) { continue }
        $address = $a.ToString() + '.' + $b.ToString() + '.' + $c.ToString() + '.' + $d.ToString() + ':' + $port.ToString()
        [void]$list.Add((New-Object PSObject -Property @{ Proto = $proto; Addr = $address }))
    }
    return $list.ToArray()
}

function Download-List($url) {
    try {
        $txt = & $CurlExe -sfL --max-time 20 -A $UA $url 2>$null
        if ($txt) { return ($txt -join "`n") }
    } catch {}
    try {
        $wc = New-Object System.Net.WebClient
        try {
            $wc.Headers.Add('User-Agent', $UA)
            return $wc.DownloadString($url)
        } finally { $wc.Dispose() }
    } catch { return '' }
}


# Fisher-Yates shuffle / random sample (Get-Random -Count is not in PS2)
function Sample-Shuffle {
    param([array]$Items, [int]$Max)
    $arr = @($Items)
    if ($arr.Count -le 1) { return $arr }
    $rnd = New-Object System.Random
    if ($Max -gt 0 -and $arr.Count -gt $Max) {
        $chosen = @{}
        while ($chosen.Count -lt $Max) { $chosen[$rnd.Next(0, $arr.Count)] = $true }
        $picked = New-Object System.Collections.ArrayList
        foreach ($k in $chosen.Keys) { [void]$picked.Add($arr[[int]$k]) }
        return $picked.ToArray()
    }
    $list = New-Object System.Collections.ArrayList
    foreach ($it in $arr) { [void]$list.Add($it) }
    for ($i = $list.Count - 1; $i -gt 0; $i--) {
        $j = $rnd.Next(0, $i + 1)
        $tmp = $list[$i]; $list[$i] = $list[$j]; $list[$j] = $tmp
    }
    return $list.ToArray()
}

# --- Stage 1: super-fast parallel TCP scan, sorted by real ping from you ---
function Tcp-Filter {
    param([array]$Candidates, [int]$TimeoutMs = 2600)
    $pending = New-Object System.Collections.ArrayList
    foreach ($c in $Candidates) {
        $parts = $c.Addr.Split(':')
        $client = New-Object System.Net.Sockets.TcpClient
        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        try { $async = $client.BeginConnect($parts[0], [int]$parts[1], $null, $null) }
        catch { try { $client.Close() } catch {}; continue }
        [void]$pending.Add((New-Object PSObject -Property @{ C = $c; Client = $client; Async = $async; SW = $sw }))
    }
    $alive = @()
    $deadline = [DateTime]::UtcNow.AddMilliseconds($TimeoutMs)
    while ($pending.Count -gt 0 -and [DateTime]::UtcNow -lt $deadline) {
        Start-Sleep -Milliseconds 10
        for ($i = $pending.Count - 1; $i -ge 0; $i--) {
            $p = $pending[$i]
            if ($p.Async.IsCompleted) {
                $p.SW.Stop()
                $ok = $false
                try { $p.Client.EndConnect($p.Async); $ok = $p.Client.Connected } catch { $ok = $false }
                if ($ok) {
                    $alive += New-Object PSObject -Property @{ Proto = $p.C.Proto; Addr = $p.C.Addr; TcpMs = [int]$p.SW.ElapsedMilliseconds }
                }
                try { $p.Client.Close() } catch {}
                $pending.RemoveAt($i)
            }
        }
    }
    foreach ($p in $pending) { try { $p.Client.Close() } catch {} }
    return @($alive | Sort-Object TcpMs)
}

# --- Stage 2 (parallel): favicon HTTPS + Google-204 check + REAL home-page
# --- HTML check. RootClean = the proxy received arena's real "<title>Arena
# --- AI" page; RootChallenge = Cloudflare served a challenge/block page.
function Test-Batch {
    param([array]$Candidates)
    $pairs = @()
    foreach ($c in $Candidates) {
        if ($c.Proto -eq 'socks5') { $scheme = 'socks5h' } else { $scheme = 'http' }
        $proxyArg = $scheme + '://' + $c.Addr
        $job = Start-Job -ArgumentList $CurlExe, $proxyArg, $TestUrl, $Target, $UA -ScriptBlock {
            param($curl, $px, $fav, $root, $ua)
            $o1 = & $curl -s -o NUL -w "%{http_code} %{time_total}" --connect-timeout 4 --max-time 8 -x $px -A $ua $fav 2>$null
            $parts = ("$o1" -split ' ')
            $code = $parts[0]
            $t1 = $parts[1]
            $ok204 = '0'; $rootCode = '000'; $rootClean = '0'; $rootChal = '0'
            if (@('200','301','302','303','307','308','403') -contains $code) {
                $o2 = & $curl -s -o NUL -w "%{http_code}" --connect-timeout 4 --max-time 7 -x $px 'https://www.gstatic.com/generate_204' 2>$null
                if ("$o2" -eq '204') { $ok204 = '1' }
                try {
                    $raw = & $curl -sL --range 0-65535 --connect-timeout 4 --max-time 12 -x $px -A $ua -w "`n__CODE__:%{http_code}" $root 2>$null
                    $body = ($raw -join "`n")
                    $mm = [regex]::Match($body, '__CODE__:(\d{3})')
                    if ($mm.Success) { $rootCode = $mm.Groups[1].Value }
                    if (($rootCode -eq '200' -or $rootCode -eq '206') -and $body -match '<title>Arena AI') { $rootClean = '1' }
                    if ($body -match '<title>Just a moment' -or $body -match 'Attention Required' -or $rootCode -eq '403') { $rootChal = '1' }
                    if ($rootChal -eq '1') { $rootClean = '0' }
                } catch {}
            }
            return "$code|$t1|$ok204|$rootCode|$rootClean|$rootChal"
        }
        $pairs += New-Object PSObject -Property @{ Job = $job; C = $c }
    }
    if ($pairs.Count -gt 0) {
        $jobList = @($pairs | ForEach-Object { $_.Job })
        $waitDeadline = (Get-Date).AddSeconds(55)
        while ((Get-Date) -lt $waitDeadline) {
            $stillRunning = @($jobList | Where-Object { $_.State -eq 'Running' -or $_.State -eq 'NotStarted' })
            if ($stillRunning.Count -eq 0) { break }
            Start-Sleep -Milliseconds 500
        }
        foreach ($j in $jobList) {
            if ($j.State -eq 'Running' -or $j.State -eq 'NotStarted') { Stop-Job -Job $j }
        }
    }
    $results = @()
    foreach ($pair in $pairs) {
        $out = Receive-Job -Job $pair.Job
        Remove-Job -Job $pair.Job -Force
        if (-not $out) { continue }
        $f = ([string]$out).Split('|')
        if ($f.Count -lt 6) { continue }
        $code = $f[0]
        if (-not (@('200','301','302','303','307','308','403') -contains $code)) { continue }
        $secs = 99.0
        try { $secs = [double]::Parse($f[1], $Invariant) } catch {}
        $isVerified = ($f[2] -eq '1')
        $rootClean = ($f[4] -eq '1')
        $rootChal = ($f[5] -eq '1')
        # Score: lower is better. Speed first, then reliability bonuses.
        $score = $secs
        if (-not $isVerified) { $score += 1.5 }
        if ($code -ne '200') { $score += 1.0 }
        if ($rootClean) { $score -= 2.0 }
        elseif ($rootChal) { $score += 4.0 }
        else { $score += 1.0 }
        $results += New-Object PSObject -Property @{
            Proto         = $pair.C.Proto
            Addr          = $pair.C.Addr
            Url           = ($pair.C.Proto + '://' + $pair.C.Addr)
            Code          = $code
            TimeSec       = $secs
            Verified      = $isVerified
            RootCode      = $f[3]
            RootClean     = $rootClean
            RootChallenge = $rootChal
            Score         = $score
            TcpMs         = $pair.C.TcpMs
        }
    }
    return @($results | Sort-Object Score)
}

function Stop-TestBrowser($profileFragment) {
    try {
        Get-WmiObject Win32_Process | Where-Object {
            @('chrome.exe','msedge.exe','brave.exe','firefox.exe','opera.exe','vivaldi.exe') -contains $_.Name -and $_.CommandLine -like "*$profileFragment*"
        } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
    } catch {}
}

# --- Stage 3 (the decisive one): open arena.ai with the user's REAL Chrome
# --- in headless mode through this proxy, let Cloudflare's automatic check
# --- and the site's JS actually run, then inspect the rendered DOM.
# --- True only if the real Arena app rendered (not a challenge page).
function Test-BrowserCandidate($r) {
    if (-not $Browser -or -not (Test-Path $Browser)) {
        Info '    (browser test skipped: browser path not available)' 'DarkYellow'
        return $false
    }
    $id = [Guid]::NewGuid().ToString('N').Substring(0, 8)
    $tp = Join-Path $WorkDir ('TestProfile_' + $id)
    $domFile = Join-Path $WorkDir ('dom_' + $id + '.html')
    $errFile = Join-Path $WorkDir ('dom_' + $id + '.err')
    New-Item -ItemType Directory -Path $tp -Force | Out-Null
    $pass = $false
    $reason = 'no output'
    try {
        $argsStr = '--headless --disable-gpu --no-first-run --disable-quic --hide-scrollbars --mute-audio --window-size=1280,900 --user-data-dir="' + $tp + '" --proxy-server="' + $r.Url + '" --virtual-time-budget=20000 --timeout=25000 --dump-dom "https://arena.ai/"'
        $proc = Start-Process -FilePath $Browser -ArgumentList $argsStr -PassThru -NoNewWindow -RedirectStandardOutput $domFile -RedirectStandardError $errFile
        $finished = $false
        try { $finished = $proc.WaitForExit(45000) } catch {}
        if (-not $finished) {
            $reason = 'timeout (proxy too slow / stuck)'
            Stop-TestBrowser $tp
        } else {
            Start-Sleep -Milliseconds 400
            if (Test-Path $domFile) {
                try { Copy-Item $domFile (Join-Path $WorkDir 'last_browser_test_dom.html') -Force } catch {}
                $dom = [IO.File]::ReadAllText($domFile)
                if ($dom) {
                    if ($dom -match '<title>\s*Just a moment') { $reason = 'Cloudflare challenge page' }
                    elseif ($dom -match 'Attention Required') { $reason = 'Cloudflare block page' }
                    elseif ($dom -match 'ERR_PROXY|ERR_TUNNEL|ERR_SOCKS|ERR_TIMED_OUT|ERR_CONNECTION') { $reason = 'browser connection error through proxy' }
                    elseif ($dom.Length -gt 3000 -and ($dom -match '<title>Arena AI' -or $dom -match 'Experience\s+the frontier' -or $dom -match 'LLM Leaderboard' -or $dom -match 'New Chat')) {
                        $pass = $true; $reason = 'real Arena page rendered'
                    } else { $reason = 'page loaded but Arena app did not render' }
                }
            }
        }
    } catch { $reason = 'browser test crashed' }
    Stop-TestBrowser $tp
    Start-Sleep -Milliseconds 300
    try { Remove-Item $tp -Recurse -Force -ErrorAction SilentlyContinue } catch {}
    try { Remove-Item $domFile, $errFile -Force -ErrorAction SilentlyContinue } catch {}
    if ($pass) { Info ("    [PASS] " + $r.Url + " -> " + $reason) 'Green' }
    else { Write-Host ("    [fail] " + $r.Url + " -> " + $reason) -ForegroundColor DarkYellow }
    return $pass
}

# Try to pick a verified proxy from a pool.
# Order of confidence:
#  1) BROWSER_VERIFIED - real Chrome actually rendered arena.ai
#  2) ROOT_VERIFIED    - arena's real home-page HTML arrived through it.
#     Headless Chrome is treated MORE harshly by Cloudflare than a normal
#     visible Chrome, so a headless failure does NOT disqualify a proxy
#     that already delivered the real page. The launcher then asks the
#     user "did it open?" and can jump to the next candidate in one key.
function Select-Verified {
    param([array]$Pool)
    $sorted = @($Pool | Sort-Object Score)
    $canBrowserTest = ($Browser -and (Test-Path $Browser))

    $rootCandidate = @($sorted | Where-Object { $_.RootClean } | Select-Object -First 1)
    if ($rootCandidate.Count -gt 0) {
        $r = $rootCandidate[0]
        if ($canBrowserTest -and -not $script:BrowserFailed.ContainsKey($r.Url) -and $script:BrowserTestsDone -lt $script:BrowserTestCap) {
            $script:BrowserTestsDone++
            Info ("[*] Real-Chrome test " + $script:BrowserTestsDone + "/" + $script:BrowserTestCap + ": " + $r.Url + " (up to ~30s)...")
            $ok = Test-BrowserCandidate $r
            if ($ok) { return New-Object PSObject -Property @{ Pick = $r; Grade = 'BROWSER_VERIFIED' } }
            $script:BrowserFailed[$r.Url] = $true
            Info '    Headless test failed, but this proxy DID deliver the real arena page - a visible Chrome may still pass. Using it.' 'Yellow'
        }
        return New-Object PSObject -Property @{ Pick = $r; Grade = 'ROOT_VERIFIED' }
    }

    # No clean-page candidate: a real-Chrome pass is the only strong proof
    foreach ($r in $sorted) {
        if (-not $canBrowserTest) { break }
        if ($script:BrowserTestsDone -ge $script:BrowserTestCap) { break }
        if ($script:BrowserFailed.ContainsKey($r.Url)) { continue }
        $script:BrowserTestsDone++
        Info ("[*] Real-Chrome test " + $script:BrowserTestsDone + "/" + $script:BrowserTestCap + ": " + $r.Url + " (up to ~30s)...")
        $ok = Test-BrowserCandidate $r
        if ($ok) { return New-Object PSObject -Property @{ Pick = $r; Grade = 'BROWSER_VERIFIED' } }
        $script:BrowserFailed[$r.Url] = $true
    }
    return $null
}

function Finish-With {
    param($Pick, [array]$Pool, [string]$Grade)
    $sorted = @($Pool | Sort-Object Score)
    Write-Host ''
    Info '=== Candidate proxies (best first) ===' 'Green'
    $n = 0
    foreach ($r in $sorted) {
        $n++
        if ($n -gt 5) { break }
        if ($r.RootClean) { $rs = 'real-page OK' }
        elseif ($r.RootChallenge) { $rs = 'Cloudflare challenge' }
        else { $rs = 'page unknown' }
        Write-Host ("  {0}  {1}s  arena-page: {2} (HTTP {3})" -f $r.Url, $r.TimeSec.ToString('0.00', $Invariant), $rs, $r.RootCode)
    }
    if ($Grade -eq 'BROWSER_VERIFIED') { $gtxt = 'PASSED the real-Chrome arena.ai test' }
    elseif ($Grade -eq 'ROOT_VERIFIED') { $gtxt = 'arena.ai real home-page HTML received through it' }
    else { $gtxt = 'BEST EFFORT only (not fully verified - see note in launcher)' }
    Info ("[*] Selected: " + $Pick.Url) 'Green'
    Info ("[*] Verification: " + $gtxt) 'Green'

    $newLines = @($Pick.Url) + @($sorted | ForEach-Object { $_.Url })
    $oldLines = @()
    if (Test-Path $CacheFile) { $oldLines = @(Get-Content $CacheFile | Where-Object { $_ -match '^\s*(http|socks5)://' } | ForEach-Object { $_.Trim() }) }
    $merged = @(@($newLines + $oldLines) | Select-Object -Unique | Select-Object -First 15)
    $dir1 = Split-Path $CacheFile -Parent
    if ($dir1 -and -not (Test-Path $dir1)) { New-Item -ItemType Directory -Path $dir1 -Force | Out-Null }
    Set-Content -Path $CacheFile -Value $merged -Encoding ASCII
    Set-Content -Path $ResultFile -Value $Pick.Url -Encoding ASCII
    Set-Content -Path (Join-Path $dir1 'grade.txt') -Value $Grade -Encoding ASCII
    # Ordered candidate list for the launcher: if the visible Chrome gets
    # stuck on Cloudflare, the user presses N and the next candidate loads.
    $candGroups = @()
    $candGroups += @($sorted | Where-Object { $_.Url -eq $Pick.Url })
    $candGroups += @($sorted | Where-Object { $_.Url -ne $Pick.Url -and $_.RootClean })
    $candGroups += @($sorted | Where-Object { $_.Url -ne $Pick.Url -and -not $_.RootClean -and -not $_.RootChallenge })
    $candGroups += @($sorted | Where-Object { $_.Url -ne $Pick.Url -and $_.RootChallenge })
    $candUrls = @(@($candGroups | ForEach-Object { $_.Url }) | Select-Object -Unique | Select-Object -First 8)
    Set-Content -Path (Join-Path $dir1 'candidates.txt') -Value $candUrls -Encoding ASCII
    Info ("[*] " + $candUrls.Count + " candidate(s) ready - if the site does not open, the launcher can try the next one instantly.")
    # v1 failover files are no longer used (IP must stay stable for Cloudflare)
    try { Remove-Item (Join-Path $dir1 'proxy.pac'), (Join-Path $dir1 'proxy_pac_url.txt') -Force -ErrorAction SilentlyContinue } catch {}
    exit 0
}


# ---------------- TOP-100 list mode helpers ----------------
function Fit-Text($Text, $Width) {
    $str = [string]$Text
    if ($str.Length -gt $Width) { return $str.Substring(0, $Width) }
    return $str.PadRight($Width)
}

# Country lookup for up to 100 IPs in ONE request (ip-api batch, plain HTTP
# so it also works on Windows 7). Returns IP -> {Country, Code}.
function Get-CountryMap {
    param([array]$Ips)
    $map = @{}
    $unique = @($Ips | Select-Object -Unique)
    if ($unique.Count -eq 0) { return $map }
    $quoted = @($unique | ForEach-Object { '"' + $_ + '"' })
    $jsonReq = '[' + ($quoted -join ',') + ']'
    $apiUrl = 'http://ip-api.com/batch?fields=query,country,countryCode'
    $json = ''
    try {
        $reqFile = Join-Path $WorkDir 'geo_request.json'
        Set-Content -Path $reqFile -Value $jsonReq -Encoding ASCII
        $resp = & $CurlExe -s --max-time 20 -H "Content-Type: application/json" --data-binary "@$reqFile" $apiUrl 2>$null
        if ($resp) { $json = ($resp -join "`n") }
    } catch {}
    if (-not $json) {
        try {
            $wc = New-Object System.Net.WebClient
            try {
                $wc.Headers.Add('Content-Type', 'application/json')
                $json = $wc.UploadString($apiUrl, 'POST', $jsonReq)
            } finally { $wc.Dispose() }
        } catch {}
    }
    if (-not $json) { return $map }
    foreach ($m in [regex]::Matches($json, '\{[^{}]*\}')) {
        $obj = $m.Value
        $qm = [regex]::Match($obj, '"query"\s*:\s*"([^"]*)"')
        if (-not $qm.Success) { continue }
        $cm = [regex]::Match($obj, '"country"\s*:\s*"([^"]*)"')
        $km = [regex]::Match($obj, '"countryCode"\s*:\s*"([^"]*)"')
        $cname = 'Unknown'; $ccode = ''
        if ($cm.Success) { $cname = $cm.Groups[1].Value }
        if ($km.Success) { $ccode = $km.Groups[1].Value }
        $map[$qm.Groups[1].Value] = (New-Object PSObject -Property @{ Country = $cname; Code = $ccode })
    }
    return $map
}

function Format-TopLine {
    param($Item, [int]$Number)
    $ct = [string]$Item.Country
    if (-not $ct) { $ct = 'Unknown' }
    if ($Item.CountryCode) { $ct = $ct + ' (' + $Item.CountryCode + ')' }
    $pingTxt = ([string]$Item.TcpMs) + ' ms'
    return ("{0,3}. {1} {2} {3} {4}" -f $Number, (Fit-Text $pingTxt 9), (Fit-Text $ct 24), (Fit-Text $Item.Url 30), $Item.Status)
}

function Pick-FromTopList {
    param([array]$Items, [int]$DefaultNumber)
    $pageSize = 20
    $page = [int][Math]::Floor(($DefaultNumber - 1) / $pageSize)
    while ($true) {
        $pages = [int][Math]::Ceiling($Items.Count / $pageSize)
        if ($pages -lt 1) { $pages = 1 }
        if ($page -ge $pages) { $page = 0 }
        if ($page -lt 0) { $page = $pages - 1 }
        Write-Host ''
        Info ("==================== TOP " + $Items.Count + " BY PING - page " + ($page + 1) + "/" + $pages + " ====================") 'White'
        Write-Host '  CYAN  = my best suggestion for you' -ForegroundColor Cyan
        Write-Host '  GREEN = suggested (arena checked OK)' -ForegroundColor Green
        Write-Host '  YELLOW = maybe (HTTPS OK, page not confirmed)' -ForegroundColor Yellow
        Write-Host '  GRAY  = no HTTPS answer / Cloudflare challenge' -ForegroundColor Gray
        Write-Host ("{0,3}  {1} {2} {3} {4}" -f 'No.', (Fit-Text 'PING' 9), (Fit-Text 'COUNTRY' 24), (Fit-Text 'PROXY' 30), 'STATUS') -ForegroundColor White
        $start = $page * $pageSize
        $end = [Math]::Min($start + $pageSize - 1, $Items.Count - 1)
        for ($i = $start; $i -le $end; $i++) {
            $it = $Items[$i]
            $num = $i + 1
            $line = Format-TopLine $it $num
            if ($num -eq $DefaultNumber) { $line = $line + '   <== BEST' }
            $color = 'Gray'
            if ($it.Tier -eq 1) { $color = 'Yellow' }
            if ($it.IsSuggested) { $color = 'Green' }
            if ($num -eq $DefaultNumber) { $color = 'Cyan' }
            Write-Host $line -ForegroundColor $color
        }
        Write-Host '------------------------------------------------------------'
        Write-Host ("Type a number (1-" + $Items.Count + ") to connect with that proxy.")
        Write-Host ("Just Enter = use my best suggestion (#" + $DefaultNumber + ")    N = next page    P = previous page    A = show ALL")
        $choice = Read-Host 'Your choice'
        $choice = ([string]$choice).Trim()
        if ($choice.Length -eq 0) { return $Items[$DefaultNumber - 1] }
        $low = $choice.ToLower()
        if ($low -eq 'n' -or $low -eq '+') { $page++; continue }
        if ($low -eq 'p' -or $low -eq '-') { $page--; continue }
        if ($low -eq 'a' -or $low -eq 'all') { $pageSize = 100; $page = 0; continue }
        if ($choice -match '^[0-9]+$') {
            $n = [int]$choice
            if ($n -ge 1 -and $n -le $Items.Count) { return $Items[$n - 1] }
        }
        Info 'Invalid choice - try again.' 'Yellow'
    }
}

function Run-Top100 {
    param([array]$Sources)
    Info '[*] TOP-100 mode: collecting proxies and measuring ping...' 'White'
    $seen = @{}
    $aliveAll = @()
    $srcNo = 0
    foreach ($src in $Sources) {
        $srcNo++
        Info ("[*] Downloading fresh " + $src.Proto.ToUpper() + " list...")
        Write-Host ("    " + $src.Url)
        $txt = Download-List $src.Url
        if (-not $txt) { Info '    (download failed, skipping)' 'DarkYellow'; continue }
        $allList = New-Object System.Collections.ArrayList
        foreach ($pp in @(Parse-Proxies $txt $src.Proto)) {
            $key = $pp.Proto + '://' + $pp.Addr
            if (-not $seen.ContainsKey($key)) { $seen[$key] = $true; [void]$allList.Add($pp) }
        }
        $all = @($allList.ToArray())
        if ($all.Count -eq 0) { Info '    (no new proxies in this list)' 'DarkYellow'; continue }
        Info ("    Got " + $all.Count + " candidates.")
        $all = @(Sample-Shuffle $all 1600)
        for ($start = 0; $start -lt $all.Count; $start += 350) {
            $end = [Math]::Min($start + 349, $all.Count - 1)
            $chunk = @($all[$start..$end])
            Write-Host ("[*] Ping scan: " + ($start + 1) + "-" + ($end + 1) + " of " + $all.Count + "...")
            $aliveAll += @(Tcp-Filter $chunk)
        }
        Write-Host ("    Reachable so far: " + $aliveAll.Count)
        if ($srcNo -ge 3 -and $aliveAll.Count -ge 250) { break }
        if ($aliveAll.Count -ge 600) { break }
    }
    if ($aliveAll.Count -eq 0) {
        Write-Host ''
        Info '[X] No reachable proxy found this time.' 'Red'
        exit 1
    }

    $top = @($aliveAll | Sort-Object TcpMs | Select-Object -First 100)
    Info ("[*] Testing the TOP " + $top.Count + " (lowest ping) against arena.ai...") 'White'
    $resultsByUrl = @{}
    for ($start = 0; $start -lt $top.Count; $start += 12) {
        $end = [Math]::Min($start + 11, $top.Count - 1)
        $chunk = @($top[$start..$end])
        Write-Host ("[*] Arena test: " + ($start + 1) + "-" + ($end + 1) + " of " + $top.Count + "...")
        foreach ($r in @(Test-Batch $chunk)) { $resultsByUrl[$r.Url] = $r }
    }

    Info '[*] Looking up countries...'
    $ips = @($top | ForEach-Object { $_.Addr.Split(':')[0] })
    $geo = Get-CountryMap $ips

    $display = @()
    foreach ($pingItem in $top) {
        $url = $pingItem.Proto + '://' + $pingItem.Addr
        $ip = $pingItem.Addr.Split(':')[0]
        $country = 'Unknown'; $ccode = ''
        if ($geo.ContainsKey($ip)) { $country = $geo[$ip].Country; $ccode = $geo[$ip].Code }
        $r = $null
        if ($resultsByUrl.ContainsKey($url)) { $r = $resultsByUrl[$url] }
        $code = '000'; $secs = ($pingItem.TcpMs / 1000.0); $ver = $false
        $rootCode = '000'; $rootClean = $false; $rootChal = $false; $score = 90 + $secs
        $tier = 0; $suggested = $false; $status = 'No HTTPS answer'
        if ($r) {
            $code = $r.Code; $secs = $r.TimeSec; $ver = $r.Verified
            $rootCode = $r.RootCode; $rootClean = $r.RootClean; $rootChal = $r.RootChallenge; $score = $r.Score
            if ($rootClean) { $tier = 3; $suggested = $true; $status = 'SUGGESTED - real arena page OK' }
            elseif ($ver -and $code -eq '200' -and -not $rootChal) { $tier = 2; $suggested = $true; $status = 'SUGGESTED - verified HTTPS' }
            elseif (-not $rootChal) { $tier = 1; $status = 'HTTPS OK - page not confirmed' }
            else { $tier = 0; $status = 'Cloudflare challenge' }
        }
        $display += (New-Object PSObject -Property @{
            Proto = $pingItem.Proto; Addr = $pingItem.Addr; Url = $url; TcpMs = $pingItem.TcpMs
            Code = $code; TimeSec = $secs; Verified = $ver; RootCode = $rootCode
            RootClean = $rootClean; RootChallenge = $rootChal; Score = $score
            Country = $country; CountryCode = $ccode; Tier = $tier
            IsSuggested = $suggested; Status = $status
        })
    }

    # My suggestion: best score among the strongest tier available
    $defaultItem = $null
    foreach ($wantTier in @(3, 2, 1, 0)) {
        $cand = @($display | Where-Object { $_.Tier -eq $wantTier } | Sort-Object Score | Select-Object -First 1)
        if ($cand.Count -gt 0) { $defaultItem = $cand[0]; break }
    }
    if (-not $defaultItem) { $defaultItem = $display[0] }
    $defaultNumber = 1
    for ($i = 0; $i -lt $display.Count; $i++) {
        if ($display[$i].Url -eq $defaultItem.Url) { $defaultNumber = $i + 1; break }
    }

    # Save the same list as a text file next to the other files
    try {
        $lines = @()
        $lines += ("TOP " + $display.Count + " proxies by ping - " + (Get-Date))
        $lines += ("No.  " + (Fit-Text 'PING' 9) + " " + (Fit-Text 'COUNTRY' 24) + " " + (Fit-Text 'PROXY' 30) + " STATUS")
        for ($i = 0; $i -lt $display.Count; $i++) { $lines += (Format-TopLine $display[$i] ($i + 1)) }
        Set-Content -Path (Join-Path $WorkDir 'top100.txt') -Value $lines -Encoding UTF8
    } catch {}

    $pick = Pick-FromTopList $display $defaultNumber
    $pickNumber = 0
    for ($i = 0; $i -lt $display.Count; $i++) {
        if ($display[$i].Url -eq $pick.Url) { $pickNumber = $i + 1; break }
    }
    Info ("[*] You selected #" + $pickNumber + ": " + $pick.Url + "  (" + $pick.Country + ", ping " + $pick.TcpMs + " ms)") 'Green'
    $script:FallbackPool = @($display | Where-Object { $_.Tier -gt 0 })

    $grade = 'FALLBACK'
    if ($pick.RootClean) { $grade = 'ROOT_VERIFIED' }
    if ($pick.Tier -ge 1 -and $Browser -and (Test-Path $Browser)) {
        $script:BrowserTestsDone++
        Info ("[*] One last real-browser check of your pick (up to ~30s)...")
        $okBrowser = Test-BrowserCandidate $pick
        if ($okBrowser) { $grade = 'BROWSER_VERIFIED' }
    }
    Finish-With $pick $display $grade
}


# ---------------- Main ----------------
Info ("[*] Target: " + $Target + "   (v3.2: Windows 7+ / TOP-100 by ping / strict page test)")

# Fresh proxy-list sources, best-quality first (republished roughly every hour)
$sources = @(
    @{ Proto = 'socks5'; Url = 'https://raw.githubusercontent.com/monosans/proxy-list/main/proxies/socks5.txt' },
    @{ Proto = 'http';   Url = 'https://raw.githubusercontent.com/monosans/proxy-list/main/proxies/http.txt' },
    @{ Proto = 'http';   Url = 'https://api.proxyscrape.com/v2/?request=displayproxies&protocol=http&timeout=5000&country=all&ssl=all&anonymity=all' },
    @{ Proto = 'socks5'; Url = 'https://api.proxyscrape.com/v2/?request=displayproxies&protocol=socks5&timeout=5000&country=all&ssl=all&anonymity=all' },
    @{ Proto = 'socks5'; Url = 'https://raw.githubusercontent.com/TheSpeedX/SOCKS-List/master/socks5.txt' },
    @{ Proto = 'http';   Url = 'https://raw.githubusercontent.com/TheSpeedX/SOCKS-List/master/http.txt' },
    @{ Proto = 'http';   Url = 'https://raw.githubusercontent.com/proxifly/free-proxy-list/main/proxies/protocols/http/data.txt' },
    @{ Proto = 'socks5'; Url = 'https://cdn.jsdelivr.net/gh/monosans/proxy-list@main/proxies/socks5.txt' },
    @{ Proto = 'http';   Url = 'https://cdn.jsdelivr.net/gh/monosans/proxy-list@main/proxies/http.txt' },
    @{ Proto = 'socks5'; Url = 'https://raw.githubusercontent.com/hookzof/socks5_list/master/proxy.txt' },
    @{ Proto = 'socks5'; Url = 'https://raw.githubusercontent.com/proxifly/free-proxy-list/main/proxies/protocols/socks5/data.txt' }
)


# TOP-100 mode: build the ping-sorted country list and let the user pick
if ($Mode -eq 'top100') { Run-Top100 $sources }

# 1) Fast mode: re-test previously working proxies first - strictly this time
if ($Mode -eq 'fast' -and (Test-Path $CacheFile)) {
    $cached = @(Get-Content $CacheFile | Where-Object { $_ -match '(http|socks5)://(\d{1,3}(?:\.\d{1,3}){3}):(\d{2,5})' } | Select-Object -First 12)
    if ($cached.Count -gt 0) {
        Info ("[*] Testing " + $cached.Count + " last working proxies first...")
        $cands = @()
        foreach ($line in $cached) {
            $mm = [regex]::Match($line, '(http|socks5)://(\d{1,3}(?:\.\d{1,3}){3}):(\d{2,5})')
            $cands += New-Object PSObject -Property @{ Proto = $mm.Groups[1].Value; Addr = ($mm.Groups[2].Value + ':' + $mm.Groups[3].Value) }
        }
        $res = @(Test-Batch $cands)
        if ($res.Count -gt 0) {
            $script:FallbackPool += $res
            $sel = Select-Verified $res
            if ($sel) { Finish-With $sel.Pick $res $sel.Grade }
            Info '[!] Saved proxies are reachable but did NOT pass the strict arena page test.' 'Yellow'
        }
        Info '[*] Searching fresh lists...' 'Yellow'
    }
}

$seen = @{}
foreach ($src in $sources) {
    Info ("[*] Downloading fresh " + $src.Proto.ToUpper() + " list...")
    Write-Host ("    " + $src.Url)
    $txt = Download-List $src.Url
    if (-not $txt) { Info '    (download failed, skipping)' 'DarkYellow'; continue }

    $allList = New-Object System.Collections.ArrayList
    foreach ($p in @(Parse-Proxies $txt $src.Proto)) {
        $key = $p.Proto + '://' + $p.Addr
        if (-not $seen.ContainsKey($key)) { $seen[$key] = $true; [void]$allList.Add($p) }
    }
    $all = @($allList.ToArray())
    if ($all.Count -eq 0) { Info '    (no new proxies in this list)' 'DarkYellow'; continue }
    Info ("    Got " + $all.Count + " candidates.")

    $all = @(Sample-Shuffle $all 1600)

    # Ping-scan the whole list first, then HTTPS-test the globally fastest
    $allAlive = @()
    for ($start = 0; $start -lt $all.Count; $start += 350) {
        $end = [Math]::Min($start + 349, $all.Count - 1)
        $chunk = @($all[$start..$end])
        Write-Host ("[*] Quick ping scan: " + ($start + 1) + "-" + ($end + 1) + " of " + $all.Count + "...")
        $allAlive += @(Tcp-Filter $chunk)
    }
    $allAlive = @($allAlive | Sort-Object TcpMs)
    Write-Host ("    Reachable: " + $allAlive.Count + " proxies (sorted by ping, fastest first)")
    if ($allAlive.Count -eq 0) { continue }

    $sourcePool = @()
    $maxTest = [Math]::Min($allAlive.Count, 96)
    for ($b = 0; $b -lt $maxTest; $b += 12) {
        $shortlist = @($allAlive | Select-Object -Skip $b -First 12)
        Info ("[*] HTTPS + real-page test: fastest batch " + ($b + 1) + "-" + ($b + $shortlist.Count) + "...")
        $res = @(Test-Batch $shortlist)
        if ($res.Count -eq 0) {
            Info '    None passed the basic HTTPS test, trying the next fastest batch...' 'DarkYellow'
            continue
        }
        $sourcePool += $res
        $script:FallbackPool += $res
        $sel = Select-Verified $sourcePool
        if ($sel) { Finish-With $sel.Pick $sourcePool $sel.Grade }
        Info '    Reachable, but none passed the STRICT arena page test yet. Keep searching...' 'DarkYellow'
    }
}

# 3) Nothing fully verified anywhere: launch the best reachable candidate.
#    A real (visible) Chrome can still pass an interactive Cloudflare check
#    that headless testing cannot, so this is better than giving up.
if ($script:FallbackPool.Count -gt 0) {
    $unique = @()
    $seenU = @{}
    foreach ($r in @($script:FallbackPool | Sort-Object Score)) {
        if (-not $seenU.ContainsKey($r.Url)) { $seenU[$r.Url] = $true; $unique += $r }
    }
    Write-Host ''
    Info '[!] WARNING: no proxy passed the FULL strict test this time.' 'Yellow'
    Info '[!] Launching the best reachable one anyway - if Cloudflare shows a' 'Yellow'
    Info '[!] checkbox, tick it and WAIT. If it loops forever, answer N in' 'Yellow'
    Info '[!] the launcher and it will try the next candidate proxy.' 'Yellow'
    Finish-With $unique[0] $unique 'FALLBACK'
}

Write-Host ''
Info '[X] No working proxy found in any list this time.' 'Red'
exit 1
