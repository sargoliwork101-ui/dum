@echo off
setlocal EnableExtensions EnableDelayedExpansion
title Arena.ai - Auto Proxy v6.5 (Quick Connect + Deep Scan + Location Changer)

rem ---------------- Colors: ANSI on Windows 10/11, plain text on older Windows ----------------
set "ESC="
set /a WINMAJ=0
for /f "tokens=4 delims=. " %%i in ('ver') do set /a WINMAJ=%%i 2>nul
if %WINMAJ% GEQ 10 for /f %%E in ('echo prompt $E^| cmd') do set "ESC=%%E"
set "K0=" & set "KR=" & set "KG=" & set "KY=" & set "KB=" & set "KM=" & set "KC=" & set "KW=" & set "KD="
if defined ESC (
    set "K0=%ESC%[0m"
    set "KR=%ESC%[91m"
    set "KG=%ESC%[92m"
    set "KY=%ESC%[93m"
    set "KB=%ESC%[94m"
    set "KM=%ESC%[95m"
    set "KC=%ESC%[96m"
    set "KW=%ESC%[97m"
    set "KD=%ESC%[90m"
    color 07
) else (
    color 0B
)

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
rem  - NEW v4.0 LOCATION CHANGER (free, nothing to install):
rem      * pick a country -> only proxies located there are used
rem      * browser GPS location + time zone are set to the proxy exit
rem        location (Chromium browsers: GPS + time zone, Firefox: GPS)
rem  - Working proxies are saved next to this file (with ping, no duplicates,
rem      best ping first); the saved list can be re-tested and cleaned
rem  - NEW v6.5: fresher validated proxy lists are tested FIRST (ProxyScrape, VPSLab,
rem      Proxifly, IPLocate); mixed-protocol lists are read correctly; lists fall back to
rem      jsDelivr mirrors if raw.githubusercontent.com is slow/blocked; a chosen country
rem      loads its own ready-made lists first
rem  - v6.4: a proxy counts as OK only if the FILTERED test site (YouTube) really
rem      opens through it - Google reachability alone is no proof any more;
rem      warns when the site opens WITHOUT a proxy (VPN on) - then tests prove nothing
rem  - v6.3: connection info panel (location, provider, ping, download speed,
rem      video quality estimate) for every proxy before the browser opens;
rem      stricter proof that a proxy really carries HTTPS traffic;
rem      proxies located in Iran / China / North Korea are skipped (sites are
rem      filtered there too) - switch in the location menu
rem  - v6.2: the site that is TESTED is also the site that is OPENED
rem      (YouTube / Arena / both tabs - key T), real-browser verification of the
rem      best proxies, key D after a launch = diagnose why a page does not open,
rem      location changer is OFF by default
rem  - v6.1: press S (or Q / Esc) during DEEP SCAN to stop and use what was found
rem  - v6.0: DEEP SCAN checks EVERYTHING (no limits, saves as it goes);
rem      proxies are tested on YouTube (switch to Arena with the [T] key)
rem  - v5.0: QUICK CONNECT (saved proxies first, automatic fallback),
rem      DEEP SCAN (300+ proxies tested and sorted into categories),
rem      one-key colored menu
rem  - NEW v4.0 speed: proxy lists download in parallel and proxies are
rem      tested 30 at a time (no more slow one-process-per-proxy jobs)
rem
rem  SAFETY: Free proxies are NOT private. Use this window ONLY for arena.ai.
rem  Never enter banking / important passwords through a free proxy, and if
rem  Chrome ever shows a certificate warning, close the window immediately
rem  and choose another proxy.
rem ============================================================================

set "TARGET_URL=https://arena.ai/"
set "PS_EXE=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if not exist "%PS_EXE%" set "PS_EXE=powershell.exe"
set "WORKDIR=%LOCALAPPDATA%\ArenaProxyChrome"
set "PROFILE=%WORKDIR%\ChromeProfileV2"
set "CACHE=%WORKDIR%\last_good.txt"
set "RESULT=%WORKDIR%\best_proxy.txt"
set "PS1FILE=%WORKDIR%\finder.ps1"
set "LOCSTATUS=%WORKDIR%\loc_status.txt"
set "SETFILE=%WORKDIR%\settings.txt"
if not exist "%WORKDIR%" mkdir "%WORKDIR%" >nul 2>&1
if not exist "%PROFILE%" mkdir "%PROFILE%" >nul 2>&1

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
if "%BCOUNT%"=="0" (
    echo.
    echo %KR%[ERROR]%K0% No supported browser was found on this PC.
    echo Please install Google Chrome, Edge, Brave or Firefox first.
    echo Chrome: https://www.google.com/chrome/
    echo.
    pause
    exit /b 1
)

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
    echo %KC%[*]%K0% A curl.exe was found but it does not run - looking for another copy...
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
echo %KC%[*]%K0% curl.exe was not found - this is normal on Windows 7/8.
echo %KC%[*]%K0% Downloading the official portable curl from curl.se (one time)...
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
"%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -Command "try{[Net.ServicePointManager]::SecurityProtocol=3072}catch{}; $w=New-Object Net.WebClient; $w.Headers.Add('User-Agent','Mozilla/5.0'); $w.DownloadFile($env:CURL_URL,$env:CURL_ZIP)" >nul 2>&1
set "ZIP_OK="
if exist "%CURL_ZIP%" for %%F in ("%CURL_ZIP%") do if %%~zF GTR 1000000 set "ZIP_OK=1"
if defined ZIP_OK goto CURL_VERIFY
bitsadmin /transfer ArenaCurlDownload /priority foreground "%CURL_URL%" "%CURL_ZIP%" >nul 2>&1
set "ZIP_OK="
if exist "%CURL_ZIP%" for %%F in ("%CURL_ZIP%") do if %%~zF GTR 1000000 set "ZIP_OK=1"
if not defined ZIP_OK goto CURL_FAILED

:CURL_VERIFY
"%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -Command "$sha=New-Object System.Security.Cryptography.SHA256Managed; $bytes=[IO.File]::ReadAllBytes($env:CURL_ZIP); $h=[BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-','').ToLower(); if($h -ne $env:CURL_SHA256){exit 2}" >nul 2>&1
if errorlevel 1 goto CURL_FAILED
echo %KC%[*]%K0% Download verified. Extracting...
"%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -Command "$sh=New-Object -ComObject Shell.Application; $zip=$sh.NameSpace($env:CURL_ZIP); $dst=$sh.NameSpace($env:CURLDIR); if($zip -and $dst){$dst.CopyHere($zip.Items(),16)}" >nul 2>&1
set /a CURL_WAIT=0
:CURL_FIND
for /r "%CURLDIR%" %%F in (curl.exe) do if not defined CURL_EXE if exist "%%F" set "CURL_EXE=%%F"
if defined CURL_EXE goto CURL_TEST
set /a CURL_WAIT+=1
if %CURL_WAIT% GEQ 30 goto CURL_FAILED
timeout /t 1 /nobreak >nul
goto CURL_FIND

:CURL_FAILED
echo.
echo %KR%[ERROR]%K0% Could not download a working curl automatically.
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

set /a CURL_TEST_WAIT=0
:CURL_TEST
"%CURL_EXE%" --version >nul 2>&1
if not errorlevel 1 goto CURL_TEST_OK
set /a CURL_TEST_WAIT+=1
if %CURL_TEST_WAIT% GEQ 30 goto CURL_FAILED
timeout /t 1 /nobreak >nul
goto CURL_TEST
:CURL_TEST_OK
echo %KC%[*]%K0% Portable curl is ready: %CURL_EXE%

:CURL_READY

rem ---------------- Saved settings (location changer) ----------------
set "LOCSPOOF=0"
set "LOCSCOPE=BROWSER"
set "TESTSITE=YOUTUBE"
set "EXCL=ON"
set "WANTCC="
set "WSCAP="
if exist "%SETFILE%" for /f "usebackq tokens=1,* delims==" %%A in ("%SETFILE%") do (
    if /i "%%A"=="LOCSPOOF" set "LOCSPOOF=%%B"
    if /i "%%A"=="LOCSCOPE" set "LOCSCOPE=%%B"
    if /i "%%A"=="TESTSITE" set "TESTSITE=%%B"
    if /i "%%A"=="EXCL" set "EXCL=%%B"
    if /i "%%A"=="WANTCC" if /i not "%%B"=="ANY" set "WANTCC=%%B"
)

call :SETSITE

rem ---------------- Extract the embedded PowerShell engine (once) ----------------
rem ---------------- Saved proxy list (next to this file, or in the work folder) ----------------
set "SAVEFILE=%~dp0Arena-Saved-Proxies.txt"
type nul >> "%SAVEFILE%" 2>nul
if errorlevel 1 set "SAVEFILE=%WORKDIR%\Arena-Saved-Proxies.txt"

set "ARENA_SELF=%~f0"
call :EXTRACT_PS
if errorlevel 1 goto PS1_FAILED
if exist "%WORKDIR%\win_original.txt" "%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -File "%PS1FILE%" -Mode winrestore -WorkDir "%WORKDIR%"

:MENU
cls
set "LOCTXT=OFF"
if "%LOCSPOOF%"=="1" set "LOCTXT=ON"
set "CCTXT=ANY"
if defined WANTCC set "CCTXT=%WANTCC%"
set "SCTXT=BROWSER"
if /i "%LOCSCOPE%"=="WINDOWS" set "SCTXT=WINDOWS"
set "SAVEDN=0"
for /f %%C in ('findstr /r /c:"^http" /c:"^socks5" "%SAVEFILE%" 2^>nul ^| find /c /v ""') do set "SAVEDN=%%C"
echo %KW%============================================================%K0%
echo %KC%      A R E N A . A I     A U T O - P R O X Y     v5.0%K0%
echo %KW%============================================================%K0%
echo  %KD%Browsers found:%K0% %KW%%BCOUNT%%K0%     %KD%Saved proxies:%K0% %KY%%SAVEDN%%K0%
echo  %KD%Site ^(tested AND opened^):%K0% %KY%%TSTXT%%K0%
echo  %KD%Location:%K0% match %KY%%LOCTXT%%K0%  scope %KY%%SCTXT%%K0%  country %KY%%CCTXT%%K0%
echo %KD%------------------------------------------------------------%K0%
echo  %KG%CONNECT NOW%K0%
echo   %KY%[1]%K0% %KW%QUICK CONNECT%K0%  best saved proxy in seconds
echo        %KD%no saved one works? it searches fresh by itself%K0%
echo   %KY%[2]%K0% %KW%INSTANT%K0%        reopen the last proxy ^(still shows its connection info^)
echo.
echo  %KG%FIND PROXIES%K0%
echo   %KY%[3]%K0% %KW%SCAN%K0%       top 100 by ping, colored list, you pick
echo   %KY%[4]%K0% %KW%DEEP SCAN%K0%  EVERY proxy checked, sorted into categories
        %KD%very thorough - can take a long time, press S to stop any time%K0%
echo   %KY%[5]%K0% %KW%AUTO PICK%K0%  the script picks a good one for you
echo.
echo  %KG%SAVED LIST%K0%
echo   %KY%[6]%K0% %KW%TEST SAVED%K0% re-test saved proxies, delete the dead ones
echo.
echo  %KG%SETTINGS%K0%
echo   %KY%[L]%K0% %KW%LOCATION%K0%   country filter + browser location / time zone
echo   %KY%[T]%K0% %KW%SITE%K0%       %KY%%TSTXT%%K0%  %KD%^(press T: YouTube / Arena / both^)%K0%
echo   %KY%[Q]%K0% %KW%QUIT%K0%
echo %KD%------------------------------------------------------------%K0%
choice /c 123456LTQ /n /m "Press a key: "
if errorlevel 9 exit /b 0
if errorlevel 8 goto M_SITE
if errorlevel 7 goto LOCMENU
if errorlevel 6 goto M_SAVED
if errorlevel 5 goto M_AUTO
if errorlevel 4 goto M_DEEP
if errorlevel 3 goto M_SCAN
if errorlevel 2 goto INSTANT
set "MODE=quick"
goto SEARCH

:M_SCAN
set "MODE=top100"
goto SEARCH

:M_DEEP
set "MODE=deep"
goto SEARCH

:M_AUTO
set "MODE=fast"
goto SEARCH

:M_SAVED
set "MODE=saved"
goto SEARCH

:M_SITE
if /i "%TESTSITE%"=="YOUTUBE" (set "TESTSITE=ARENA") else if /i "%TESTSITE%"=="ARENA" (set "TESTSITE=BOTH") else (set "TESTSITE=YOUTUBE")
call :SETSITE
call :SAVESET
goto MENU

:INSTANT
if not exist "%CACHE%" (
    echo.
    echo %KC%[*]%K0% No saved proxy yet. Building the TOP 100 list first...
    set "MODE=top100"
    goto SEARCH
)
set "PROXY="
for /f "usebackq delims=" %%L in ("%CACHE%") do if not defined PROXY set "PROXY=%%L"
if not defined PROXY (
    echo.
    echo %KC%[*]%K0% Saved proxy file is empty. Building the TOP 100 list...
    set "MODE=top100"
    goto SEARCH
)
echo.
echo %KC%[*]%K0% Using last saved proxy (not tested): %PROXY%
set "GRADE=UNTESTED"
set "IDX=0"
goto LAUNCH

:SEARCH
echo.
if defined WANTCC echo %KC%[*]%K0% Location filter: only proxies located in %WANTCC% are used.
if not exist "%PS1FILE%" goto PS1_FAILED
if exist "%RESULT%" del "%RESULT%" >nul 2>&1
if /i "%MODE%"=="quick" (
    echo %KC%[*]%K0% QUICK CONNECT: testing your best saved proxies at the same time...
    echo     Usually 5 to 40 seconds.
)
if /i "%MODE%"=="saved" echo %KC%[*]%K0% Testing your saved proxies, best ping first...
if /i "%MODE%"=="deep" (
    echo [*] DEEP SCAN - no limits: reads every list COMPLETELY, pings EVERY proxy,
    echo     then tests ALL reachable ones on %TSTXT%. This can take 20 to 60+ minutes.
    echo     Working proxies are saved to your list while it runs, so nothing is
    echo     lost if you stop it. Do not close this window.
    echo     %KY%Press S at any time%K0% to stop and use what was found so far.
)
if /i "%MODE%"=="top100" (
    echo %KC%[*]%K0% SCAN: downloads all lists at once, measures the ping of hundreds of
    echo     proxies and tests the best 100 in parallel. About 1 to 4 minutes.
)
if /i "%MODE%"=="fast" (
    echo %KC%[*]%K0% AUTO PICK: re-tests the last working proxies, then searches fresh.
)
if /i "%MODE%"=="full" (
    echo %KC%[*]%K0% AUTO PICK ^(fresh^): searching fresh proxies.
)
echo.
"%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -File "%PS1FILE%" -Mode "%MODE%" -ResultFile "%RESULT%" -CacheFile "%CACHE%" -Target "%TARGET_URL%" -Browser "%TESTBROWSER%" -WorkDir "%WORKDIR%" -CurlPath "%CURL_EXE%" -WantCountry "%WANTCC%" -SaveFile "%SAVEFILE%" -TestSite "%TESTSITE%" -Exclude "%EXCLIST%"
if /i "%MODE%"=="quick" if errorlevel 1 (
    echo.
    echo %KY%[Quick]%K0% No saved proxy worked - running a fresh automatic search...
    set "MODE=fast"
    goto SEARCH
)
if errorlevel 3 goto NOSAVED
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
echo  Which browser / app should open %TSTXT%?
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
if "%GRADE%"=="BROWSER_VERIFIED" echo  Verification: PASSED - your browser really loaded the page
if "%GRADE%"=="BROWSER_VERIFIED" echo  through this proxy during the test. This is the best result.
if "%GRADE%"=="ROOT_VERIFIED" echo  Verification: STRONG - the real home page was received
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
    call :KILLARENA
    timeout /t 2 /nobreak >nul
)
rem Single stable proxy on purpose: Cloudflare ties its clearance to your
rem exit IP, so switching proxy mid-session (v1 behavior) caused endless
rem "Just a moment" loops. One stable proxy per launch.

:START_BROWSER
rem ---- connection info + "dead on arrival" check for every proxy ----
set "INFOLINE="
if exist "%WORKDIR%\proxy_info.txt" del "%WORKDIR%\proxy_info.txt" >nul 2>&1
"%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -File "%PS1FILE%" -Mode info -Proxy "%PROXY%" -WorkDir "%WORKDIR%" -CurlPath "%CURL_EXE%" -Exclude "%EXCLIST%"
set "INFORC=%errorlevel%"
if exist "%WORKDIR%\proxy_info.txt" for /f "usebackq delims=" %%L in ("%WORKDIR%\proxy_info.txt") do set "INFOLINE=%%L"
if "%INFORC%"=="0" goto START_BROWSER_GO
echo.
echo %KR%[X]%K0% This proxy failed the connection check ^(see above^).
echo     %KY%N%K0% = try the NEXT proxy now    %KY%O%K0% = open the browser anyway    %KD%Q%K0% = quit
choice /c NOQ /n /m "Your choice [N/O/Q]: "
if errorlevel 3 exit /b 0
if errorlevel 2 goto START_BROWSER_GO
goto NEXTPROXY

:START_BROWSER_GO
if /i "%BTYPE%"=="firefox" goto START_FIREFOX
set "DBGARG="
set "LOCON="
if "%LOCSPOOF%"=="1" call :LOC_CHECK
if defined LOCON set "DBGARG=--remote-debugging-port=0"
if exist "%PROFILE%\DevToolsActivePort" del "%PROFILE%\DevToolsActivePort" >nul 2>&1
if exist "%LOCSTATUS%" del "%LOCSTATUS%" >nul 2>&1
start "" "%BROWSER%" --proxy-server="%PROXY%" --user-data-dir="%PROFILE%" --no-first-run --disable-quic --force-webrtc-ip-handling-policy=disable_non_proxied_udp %DBGARG% --new-window %OPENARGS%
if defined LOCON call :LOC_START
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
if "%LOCSPOOF%"=="1" (
    if exist "%LOCSTATUS%" del "%LOCSTATUS%" >nul 2>&1
    echo %KC%[*]%K0% Location changer: reading the proxy location...
    "%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -File "%PS1FILE%" -Mode ffgeo -Proxy "%PROXY%" -ProfileDir "%PROFILE%" -WorkDir "%WORKDIR%" -CurlPath "%CURL_EXE%" -ResultFile "%LOCSTATUS%"
    call :LOC_SHOW
    if /i "%LOCSCOPE%"=="WINDOWS" (
        start "" /min "%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%PS1FILE%" -Mode winwatch -Proxy "%PROXY%" -WorkDir "%WORKDIR%" -CurlPath "%CURL_EXE%"
        echo %KM%[Location]%K0% Windows time zone / region will follow the proxy and be restored when Firefox closes.
        echo %KM%[Location]%K0% The time zone needs Run as administrator; the region does not.
    )
)
start "" "%BROWSER%" -profile "%PROFILE%" -no-remote %FFARGS%

:STARTED_ASK
set /a SHOWNUM=%IDX%+1
echo.
echo ============================================================
echo  NOW CHECK THE %KY%%BROWSERNAME%%K0% WINDOW  ^(candidate %SHOWNUM%: %KC%%PROXY%%K0%^)
if defined INFOLINE echo  %KD%Connection:%K0% %KW%%INFOLINE%%K0%
echo ============================================================
echo  Give it up to 30 seconds. If Cloudflare shows a checkbox, tick it
echo  and wait. Did the page OPEN?
echo    %KG%Y%K0% = YES, it works ^(this proxy is remembered first^)
echo    %KR%N%K0% = NO / stuck on Cloudflare - try the NEXT proxy now
echo    %KM%D%K0% = DIAGNOSE this proxy ^(shows exactly which step fails^)
echo    %KD%Q%K0% = Quit this black window, keep %BROWSERNAME% as it is
choice /c YNQD /n /m "Your answer [Y/N/Q/D]: "
if errorlevel 4 goto DIAG_NOW
if errorlevel 3 exit /b 0
if errorlevel 2 goto NEXTPROXY
rem User confirmed it works: remember THIS proxy at the top of the cache
"%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -Command "$p=$env:PROXY; $rest=@(); if(Test-Path $env:CACHE){$rest=@(Get-Content $env:CACHE | Where-Object { $_ -and $_ -ne $p })}; Set-Content -Path $env:CACHE -Value (@($p)+$rest) -Encoding ASCII; Set-Content -Path $env:RESULT -Value $p -Encoding ASCII"
echo.
echo %KG%[Saved]%K0% Great - this working proxy is now remembered for next time.
echo  - This %BROWSERNAME% window has its OWN profile: your arena.ai login
echo    in it is saved for the next runs.
echo  - Closing that %BROWSERNAME% window = proxy OFF. Nothing else changed.
echo.
timeout /t 6 /nobreak >nul
exit /b 0

:DIAG_NOW
echo.
"%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -File "%PS1FILE%" -Mode diag -Proxy "%PROXY%" -Browser "%TESTBROWSER%" -WorkDir "%WORKDIR%" -CurlPath "%CURL_EXE%" -TestSite "%TESTSITE%"
echo.
pause
goto STARTED_ASK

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
echo %KC%[*]%K0% Closing the Arena %BROWSERNAME% window, trying next: %PROXY%
call :KILLARENA
timeout /t 2 /nobreak >nul
goto START_BROWSER

:CANDIDATES_DONE
echo.
echo ============================================================
echo  [*] No more ready candidates in this list.
echo  %KY%R%K0% = build a fresh TOP 100 list
echo  %KD%X%K0% = exit for now ^(the free lists refresh about every hour^)
echo ============================================================
choice /c RX /n /m "Your choice [R/X]: "
if errorlevel 2 exit /b 0
set "MODE=top100"
set "IDX=0"
call :KILLARENA
timeout /t 2 /nobreak >nul
goto SEARCH

:SETSITE
rem The site that is TESTED is the site that is OPENED (YouTube / Arena / both tabs)
set "EXCLIST="
if /i "%EXCL%"=="ON" set "EXCLIST=IR,CN,KP"
set "TSTXT=YouTube"
set "TARGET_URL=https://www.youtube.com/"
set OPENARGS="https://www.youtube.com/"
set FFARGS=-new-window "https://www.youtube.com/"
if /i "%TESTSITE%"=="ARENA" (
    set "TSTXT=Arena"
    set "TARGET_URL=https://arena.ai/"
    set OPENARGS="https://arena.ai/"
    set FFARGS=-new-window "https://arena.ai/"
)
if /i "%TESTSITE%"=="BOTH" (
    set "TSTXT=YouTube + Arena"
    set OPENARGS="https://www.youtube.com/" "https://arena.ai/"
    set FFARGS=-new-window "https://www.youtube.com/" -new-tab "https://arena.ai/"
)
exit /b 0

:KILLARENA
"%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -Command "Get-WmiObject Win32_Process | Where-Object { @('chrome.exe','msedge.exe','brave.exe','firefox.exe','opera.exe','vivaldi.exe') -contains $_.Name -and $_.CommandLine -like '*ArenaProxyChrome*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }" >nul 2>&1
exit /b 0

:EXTRACT_PS
rem Writes everything after the marker line of this file into finder.ps1
set "PS1NEW=%PS1FILE%.new"
if exist "%PS1NEW%" del "%PS1NEW%" >nul 2>&1
"%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -Command "$m='#'*3+'PSCODE'+'#'*3; $t=[IO.File]::ReadAllText($env:ARENA_SELF); $i=$t.IndexOf($m); if($i -ge 0){[IO.File]::WriteAllText($env:PS1NEW,$t.Substring($i+$m.Length))}"
if not exist "%PS1NEW%" exit /b 1
findstr /C:"function Run-Top100" "%PS1NEW%" >nul 2>&1
if errorlevel 1 exit /b 1
move /y "%PS1NEW%" "%PS1FILE%" >nul 2>&1
if not exist "%PS1FILE%" exit /b 1
exit /b 0

:LOC_CHECK
rem The browser location changer talks to the browser over a local
rem WebSocket, which needs PowerShell 3+ with .NET 4.5 (Win 8/10/11,
rem or Windows 7 with WMF 5.1). Checked once per run.
if not defined WSCAP (
    "%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -Command "try{$null=New-Object System.Net.WebSockets.ClientWebSocket}catch{exit 1}" >nul 2>&1
    if errorlevel 1 (set "WSCAP=0") else (set "WSCAP=1")
)
if "%WSCAP%"=="1" set "LOCON=1"
if "%WSCAP%"=="0" echo %KM%[Location]%K0% Skipped: this needs PowerShell 5+ ^(on Windows 7 install WMF 5.1^).
exit /b 0

:LOC_START
echo %KC%[*]%K0% Location changer: matching browser location / time zone to the proxy...
start "" /min "%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%PS1FILE%" -Mode loc -Scope "%LOCSCOPE%" -Proxy "%PROXY%" -ProfileDir "%PROFILE%" -WorkDir "%WORKDIR%" -CurlPath "%CURL_EXE%" -ResultFile "%LOCSTATUS%"
set /a LW=0
:LOC_WAITLOOP
if exist "%LOCSTATUS%" goto LOC_WAITDONE
set /a LW+=1
if %LW% GEQ 24 goto LOC_WAITDONE
timeout /t 1 /nobreak >nul
goto LOC_WAITLOOP
:LOC_WAITDONE
call :LOC_SHOW
exit /b 0

:LOC_SHOW
set "LOCRES="
if exist "%LOCSTATUS%" for /f "usebackq delims=" %%L in ("%LOCSTATUS%") do if not defined LOCRES set "LOCRES=%%L"
if not defined LOCRES (
    echo %KM%[Location]%K0% Could not confirm the change yet - the browser still works normally.
    exit /b 0
)
for /f "tokens=1-7 delims=|" %%a in ("%LOCRES%") do (
    if /i "%%a"=="OK" (
        echo %KM%[Location]%K0% Browser location now matches the proxy: %%c, %%b  ^(time zone %%d^)
        if not "%%g"=="-" echo %KM%[Location]%K0% %%g
    ) else (
        echo %KM%[Location]%K0% Not applied: %%b
    )
)
exit /b 0

:SAVESET
set "SAVECC=ANY"
if defined WANTCC set "SAVECC=%WANTCC%"
> "%SETFILE%" echo LOCSPOOF=%LOCSPOOF%
>> "%SETFILE%" echo LOCSCOPE=%LOCSCOPE%
>> "%SETFILE%" echo TESTSITE=%TESTSITE%
>> "%SETFILE%" echo EXCL=%EXCL%
>> "%SETFILE%" echo WANTCC=%SAVECC%
exit /b 0

:LOCMENU
cls
set "LOCTXT=OFF"
if "%LOCSPOOF%"=="1" set "LOCTXT=ON"
set "CCTXT=ANY"
if defined WANTCC set "CCTXT=%WANTCC%"
set "SCTXT=BROWSER ONLY"
if /i "%LOCSCOPE%"=="WINDOWS" set "SCTXT=WHOLE WINDOWS"
set "EXTXT=ON"
if /i not "%EXCL%"=="ON" set "EXTXT=OFF"
echo %KW%============================================================%K0%
echo %KM%   LOCATION CHANGER%K0%  %KD%^(free - no account, nothing to install^)%K0%
echo %KW%============================================================%K0%
echo  %KG%1)%K0% Country filter: only proxies located in the country you
echo     pick are listed and used, so websites see you there.
echo  %KG%2)%K0% Browser location match: GPS + time zone follow the proxy
echo     ^(Chromium browsers: GPS + time zone, Firefox: GPS only^).
echo %KD%------------------------------------------------------------%K0%
echo  Now:  match %KY%%LOCTXT%%K0%    scope %KY%%SCTXT%%K0%    country %KY%%CCTXT%%K0%
echo %KD%------------------------------------------------------------%K0%
echo   %KY%[1]%K0% Location match  ON / OFF
echo   %KY%[2]%K0% Scope: BROWSER ONLY  or  WHOLE WINDOWS
echo   %KY%[3]%K0% Choose a country from a list
echo   %KY%[4]%K0% Type a 2-letter country code
echo   %KY%[5]%K0% ANY country ^(no filter^)
echo   %KY%[6]%K0% Skip proxies in Iran / China / N.Korea: %KY%%EXTXT%%K0%
echo        %KD%^(YouTube and Arena are filtered there too, so they cannot help^)%K0%
echo   %KY%[7]%K0% Back to the main menu
choice /c 1234567 /n /m "Press a key: "
if errorlevel 7 goto MENU
if errorlevel 6 goto LOC_EXCL
if errorlevel 5 goto LOC_ANY
if errorlevel 4 goto LOC_TYPE
if errorlevel 3 goto LOC_PICK
if errorlevel 2 goto LOC_SCOPE
if "%LOCSPOOF%"=="1" (set "LOCSPOOF=0") else (set "LOCSPOOF=1")
call :SAVESET
goto LOCMENU

:LOC_EXCL
if /i "%EXCL%"=="ON" (set "EXCL=OFF") else (set "EXCL=ON")
call :SETSITE
call :SAVESET
goto LOCMENU

:LOC_ANY
set "WANTCC="
call :SAVESET
goto LOCMENU

:LOC_SCOPE
cls
echo %KW%============================================================%K0%
echo %KM%   LOCATION SCOPE%K0% - what should follow the proxy location?
echo %KW%============================================================%K0%
echo  %KY%[1]%K0% %KW%BROWSER ONLY%K0%  %KG%^(default, safest^)%K0%
echo      Only the browser window opened by this file changes.
echo      Your Windows clock and settings are never touched.
echo.
echo  %KY%[2]%K0% %KW%WHOLE WINDOWS%K0%
echo      Also sets the Windows TIME ZONE and home REGION to the
echo      proxy country, for every program on this PC. Your original
echo      settings are saved and restored when the browser closes
echo      ^(or the next time you start this file if it was killed^).
echo      %KY%-%K0% The time zone needs: right-click this file, Run as
echo        administrator. Without it only the region changes.
echo      %KY%-%K0% Windows has no free way to fake GPS coordinates for
echo        other programs. The browser still gets fake GPS.
echo      %KY%-%K0% Other programs do NOT use the proxy unless you set it.
echo      %KY%-%K0% Your clock shows the other time zone while it is on.
echo %KD%------------------------------------------------------------%K0%
choice /c 12C /n /m "Press 1, 2, or C to cancel: "
if errorlevel 3 goto LOCMENU
if errorlevel 2 goto LOC_SCOPE_WIN
set "LOCSCOPE=BROWSER"
call :SAVESET
goto LOCMENU

:LOC_SCOPE_WIN
choice /c YN /n /m "Confirm WHOLE WINDOWS mode? [Y/N]: "
if errorlevel 2 goto LOCMENU
set "LOCSCOPE=WINDOWS"
call :SAVESET
goto LOCMENU

:LOC_PICK
cls
echo  %KM%Choose a country%K0% (only its proxies will be used):
echo.
echo   [1] United States (US)     [9]  Turkey (TR)
echo   [2] Germany (DE)           [10] United Arab Emirates (AE)
echo   [3] Netherlands (NL)       [11] Finland (FI)
echo   [4] United Kingdom (GB)    [12] Sweden (SE)
echo   [5] France (FR)            [13] Poland (PL)
echo   [6] Canada (CA)            [14] Switzerland (CH)
echo   [7] Japan (JP)             [15] India (IN)
echo   [8] Singapore (SG)         [16] Brazil (BR)
echo.
set "PSEL="
set /p "PSEL=Number (Enter = cancel): "
if not defined PSEL goto LOCMENU
set /a PN=0
for %%C in (US DE NL GB FR CA JP SG TR AE FI SE PL CH IN BR) do (
    set /a PN+=1
    if "!PSEL!"=="!PN!" set "WANTCC=%%C"
)
call :SAVESET
goto LOCMENU

:LOC_TYPE
set "CCIN="
set /p "CCIN=Type the 2-letter country code (US, DE, JP ...): "
if not defined CCIN goto LOCMENU
echo !CCIN!| findstr /r /x /i "[a-z][a-z]" >nul
if errorlevel 1 (
    echo That is not a 2-letter code.
    timeout /t 2 /nobreak >nul
    goto LOCMENU
)
for %%L in (A B C D E F G H I J K L M N O P Q R S T U V W X Y Z) do set "CCIN=!CCIN:%%L=%%L!"
set "WANTCC=!CCIN!"
call :SAVESET
goto LOCMENU

:PS1_FAILED
echo %KR%[ERROR]%K0% Could not prepare finder.ps1 in "%WORKDIR%"
pause
exit /b 1

:NOSAVED
echo.
echo ============================================================
echo  [*] There are no saved proxies to test yet
echo      ^(or none for the country you selected^).
echo      Run a search first - working proxies are saved
echo      automatically to:
echo      %SAVEFILE%
echo ============================================================
pause
goto MENU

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
choice /c RX /n /m "Your choice [R = fresh TOP 100 scan, X = exit]: "
if errorlevel 2 exit /b 1
set "MODE=top100"
goto SEARCH

goto :EOF
###PSCODE###
param(
    [string]$Mode = 'fast',
    [string]$ResultFile = '',
    [string]$CacheFile = '',
    [string]$Target = 'https://arena.ai/',
    [string]$Browser = '',
    [string]$WorkDir = '',
    [string]$CurlPath = '',
    [string]$WantCountry = '',
    [string]$Proxy = '',
    [string]$ProfileDir = '',
    [string]$Scope = 'BROWSER',
    [string]$SaveFile = '',
    [string]$TestSite = 'YOUTUBE',
    [string]$Exclude = ''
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
$WantCountry = ([string]$WantCountry).Trim().ToUpper()
$Scope = ([string]$Scope).Trim().ToUpper()
$ExcludeList = @(([string]$Exclude -split "[,; ]+") | Where-Object { $_ } | ForEach-Object { $_.Trim().ToUpper() })
if ($WorkDir -and -not (Test-Path $WorkDir)) { New-Item -ItemType Directory -Path $WorkDir -Force | Out-Null }

# The SITE that proxies are tested on (and that the launcher opens): YOUTUBE,
# ARENA or BOTH (a proxy must pass both). $Sites holds one or two descriptors.
function New-Site($name, $dom, $root, $titleRx, $chalRx) {
    return (New-Object PSObject -Property @{ Name = $name; Dom = $dom; Root = $root; TitleRx = $titleRx; ChalRx = $chalRx })
}
$SiteYT = New-Site 'YouTube' 'youtube.com' 'https://www.youtube.com/' '<title>[^<]*YouTube' 'google\.com/sorry|/sorry/index|unusual traffic'
$SiteAR = New-Site 'Arena' 'arena.ai' 'https://arena.ai/' '<title>Arena AI' '<title>\s*Just a moment|Attention Required'
$TestSite = ([string]$TestSite).Trim().ToUpper()
if ($TestSite -eq 'ARENA') { $Sites = @($SiteAR); $TestUrl = 'https://arena.ai/favicon.ico'; $StageOk = @('200') }
elseif ($TestSite -eq 'BOTH') { $Sites = @($SiteYT, $SiteAR); $TestUrl = 'https://www.youtube.com/generate_204'; $StageOk = @('204') }
else { $TestSite = 'YOUTUBE'; $Sites = @($SiteYT); $TestUrl = 'https://www.youtube.com/generate_204'; $StageOk = @('204') }
$SiteName = (@($Sites | ForEach-Object { $_.Name }) -join ' + ')
$SiteHost = (@($Sites | ForEach-Object { $_.Dom }) -join ' + ')
$TestRoot = $Sites[0].Root; $TitleRx = $Sites[0].TitleRx; $ChalRx = $Sites[0].ChalRx
$Root2 = ''; $TitleRx2 = ''; $ChalRx2 = ''
if ($Sites.Count -gt 1) { $Root2 = $Sites[1].Root; $TitleRx2 = $Sites[1].TitleRx; $ChalRx2 = $Sites[1].ChalRx }

$script:BrowserTestsDone = 0
$script:BrowserTestCap = 8
$script:BrowserFailed = @{}
$script:FallbackPool = @()

function Info($msg, $color) {
    if (-not $color) {
        $color = 'Cyan'
        if ($msg -match '^\s*\[X\]') { $color = 'Red' }
        elseif ($msg -match '^\s*\[!\]') { $color = 'Yellow' }
        elseif ($msg -match '^\s+') { $color = 'Gray' }
    }
    Write-Host $msg -ForegroundColor $color
}

function Parse-Proxies($text, $proto, $maxKeep = 3000) {
    $list = New-Object System.Collections.ArrayList
    if (-not $text) { return @() }
    # Accepts "ip:port" and "scheme://ip:port". A scheme in the line wins over the list's
    # default (mixed lists); socks4 and other schemes (vless://, ss:// ...) are skipped.
    $ms = [regex]::Matches([string]$text, '(?<![A-Za-z0-9@.])(?:(?<s>[A-Za-z0-9]+)://)?(?<ip>\d{1,3}(?:\.\d{1,3}){3}):(?<port>\d{2,5})')
    $pick = @($ms)
    if ($maxKeep -gt 0 -and $pick.Count -gt $maxKeep) {
        # very big list: take a random sample first (building 100k objects is slow)
        $rnd = New-Object System.Random
        $chosen = @{}
        while ($chosen.Count -lt $maxKeep) { $chosen[$rnd.Next(0, $pick.Count)] = $true }
        $sample = New-Object System.Collections.ArrayList
        foreach ($k in $chosen.Keys) { [void]$sample.Add($pick[[int]$k]) }
        $pick = $sample.ToArray()
    }
    foreach ($m in $pick) {
        $port = [int]$m.Groups['port'].Value
        if ($port -lt 1 -or $port -gt 65535) { continue }
        $p = $proto
        $sch = $m.Groups['s'].Value.ToLower()
        if ($sch) {
            if ($sch -eq 'socks5' -or $sch -eq 'socks5h') { $p = 'socks5' }
            elseif ($sch -eq 'http' -or $sch -eq 'https') { $p = 'http' }
            else { continue }
        }
        if ($p -eq 'auto') { $p = 'http' }
        [void]$list.Add((New-Object PSObject -Property @{ Proto = $p; Addr = ($m.Groups['ip'].Value + ':' + $m.Groups['port'].Value) }))
    }
    return $list.ToArray()
}

# raw.githubusercontent.com is sometimes slow or blocked: the same file is available via jsDelivr
function Get-MirrorUrls($url) {
    $r = @()
    if ($url -match '^https://raw\.githubusercontent\.com/([^/]+)/([^/]+)/(?:refs/heads/)?([^/]+)/(.+)$') {
        $o = $matches[1]; $rp = $matches[2]; $br = $matches[3]; $pth = $matches[4]
        foreach ($hn in @('cdn', 'fastly', 'gcore')) { $r += ('https://' + $hn + '.jsdelivr.net/gh/' + $o + '/' + $rp + '@' + $br + '/' + $pth) }
    }
    return $r
}

function Download-List($url) {
    if ($script:PrefetchOk) {
        if ($script:ListCache.ContainsKey($url)) { return $script:ListCache[$url] }
        return ''
    }
    try {
        $txt = & $CurlExe -sfL --max-time 20 -A $UA $url 2>$null
        if ($txt) { return ($txt -join "`n") }
    } catch {}
    foreach ($mu in @(Get-MirrorUrls $url)) {
        try {
            $txt = & $CurlExe -sfL --max-time 25 -A $UA $mu 2>$null
            if ($txt) { return ($txt -join "`n") }
        } catch {}
    }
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
# ---------------- STOP key for the long deep scan ----------------
# Press S (or Q / Esc) while it runs. It ends the CURRENT phase and the script
# continues with what it has: stopping the scan -> test what was found,
# stopping the test -> show the results found so far.
# (Creating a file named stop.flag in the work folder does the same.)
$script:StopEnabled = $false
$script:StopRequested = $false
$script:LastStopCheck = 0
function Test-StopKey {
    if (-not $script:StopEnabled) { return $false }
    $now = [Environment]::TickCount
    if (($now - $script:LastStopCheck) -ge 0 -and ($now - $script:LastStopCheck) -lt 150) { return $false }
    $script:LastStopCheck = $now
    $hit = $false
    try {
        $flag = Join-Path $WorkDir 'stop.flag'
        if (Test-Path $flag) { Remove-Item $flag -Force -ErrorAction SilentlyContinue; $hit = $true }
    } catch {}
    try {
        while ([Console]::KeyAvailable) {
            $k = [Console]::ReadKey($true)
            if ($k.Key -eq [ConsoleKey]::S -or $k.Key -eq [ConsoleKey]::Q -or $k.Key -eq [ConsoleKey]::Escape) { $hit = $true }
        }
    } catch {}
    if ($hit) { $script:StopRequested = $true }
    return $hit
}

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
        if (Test-StopKey) { break }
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
    param([array]$Candidates, [int]$Threads = 24, [int]$MaxSeconds = 70, [bool]$ShowProgress = $false)
    $candList = @($Candidates)
    $script:LastBatchDone = @{}
    if ($candList.Count -eq 0) { return @() }
    # Runs inside a runspace-pool thread (much lighter and faster than one
    # PowerShell process per proxy, so many proxies can be tested at once).
    $ctl = [hashtable]::Synchronized(@{ Stop = $false })
    $testScript = {
        param($curl, $px, $fav, $root, $ua, $titleRx, $chalRx, $ctl, $root2, $titleRx2, $chalRx2)
        if ($ctl.Stop) { return 'SKIP' }
        function Check-Root($rootUrl, $tRx, $cRx) {
            $c = '000'; $clean = '0'; $chal = '0'
            try {
                $raw = & $curl -sL --range 0-65535 --connect-timeout 4 --max-time 12 -x $px -A $ua -w "`n__CODE__:%{http_code}|%{url_effective}" $rootUrl 2>$null
                $body = ($raw -join "`n")
                $mm = [regex]::Match($body, '__CODE__:(\d{3})')
                if ($mm.Success) { $c = $mm.Groups[1].Value }
                # block / challenge pages are judged on the start of the page + the final URL only
                $head = $body
                if ($head.Length -gt 4000) { $head = $head.Substring(0, 4000) }
                $tail = $body
                if ($tail.Length -gt 400) { $tail = $tail.Substring($tail.Length - 400) }
                if (($c -eq '200' -or $c -eq '206') -and $body -match $tRx) { $clean = '1' }
                if (($head + $tail) -match $cRx -or $c -eq '403' -or $c -eq '429') { $chal = '1' }
                if ($chal -eq '1') { $clean = '0' }
            } catch {}
            return @($c, $clean, $chal)
        }
        $o1 = & $curl -s -o NUL -w "%{http_code} %{time_total}" --connect-timeout 4 --max-time 8 -x $px -A $ua $fav 2>$null
        $parts = ("$o1" -split ' ')
        $code = $parts[0]
        $t1 = $parts[1]
        $ok204 = '0'; $rootCode = '000'; $rootClean = '0'; $rootChal = '0'
        if ($ctl.Stop) { return 'SKIP' }
        if (@('200','204','301','302','303','307','308','403') -contains $code) {
            $o2 = & $curl -s -o NUL -w "%{http_code}" --connect-timeout 4 --max-time 7 -x $px 'https://www.gstatic.com/generate_204' 2>$null
            if ("$o2" -eq '204') { $ok204 = '1' }
            $r1 = Check-Root $root $titleRx $chalRx
            $rootCode = $r1[0]; $rootClean = $r1[1]; $rootChal = $r1[2]
            if ($root2 -and $rootChal -ne '1') {
                # BOTH sites: the proxy must also deliver the second site's real page
                $r2 = Check-Root $root2 $titleRx2 $chalRx2
                if ($r2[2] -eq '1') { $rootChal = '1' }
                if ($r2[1] -ne '1') { $rootClean = '0' }
            }
            if ($rootChal -eq '1') { $rootClean = '0' }
        }
        return "$code|$t1|$ok204|$rootCode|$rootClean|$rootChal"
    }
    $nThreads = [Math]::Max(1, [Math]::Min($Threads, $candList.Count))
    $pool = [RunspaceFactory]::CreateRunspacePool(1, $nThreads)
    $pool.Open()
    $pairs = New-Object System.Collections.ArrayList
    foreach ($c in $candList) {
        if ($c.Proto -eq 'socks5') { $scheme = 'socks5h' } else { $scheme = 'http' }
        $proxyArg = $scheme + '://' + $c.Addr
        $ps = [PowerShell]::Create()
        $ps.RunspacePool = $pool
        [void]$ps.AddScript($testScript.ToString()).AddArgument($CurlExe).AddArgument($proxyArg).AddArgument($TestUrl).AddArgument($TestRoot).AddArgument($UA).AddArgument($TitleRx).AddArgument($ChalRx).AddArgument($ctl).AddArgument($Root2).AddArgument($TitleRx2).AddArgument($ChalRx2)
        $async = $ps.BeginInvoke()
        [void]$pairs.Add((New-Object PSObject -Property @{ PS = $ps; Async = $async; C = $c }))
    }
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $lastShown = 0
    while ($sw.Elapsed.TotalSeconds -lt $MaxSeconds) {
        $done = 0
        foreach ($p in $pairs) { if ($p.Async.IsCompleted) { $done++ } }
        if ($done -ge $pairs.Count) { break }
        if (Test-StopKey) {
            $ctl.Stop = $true
            $drain = [Diagnostics.Stopwatch]::StartNew()
            while ($drain.Elapsed.TotalSeconds -lt 8) {
                $left = 0
                foreach ($p in $pairs) { if (-not $p.Async.IsCompleted) { $left++ } }
                if ($left -eq 0) { break }
                Start-Sleep -Milliseconds 200
            }
            break
        }
        if ($ShowProgress -and ($sw.Elapsed.TotalSeconds - $lastShown) -ge 8) {
            $lastShown = $sw.Elapsed.TotalSeconds
            Write-Host ("    ... " + $done + " of " + $pairs.Count + " tested")
        }
        Start-Sleep -Milliseconds 250
    }
    $results = @()
    foreach ($pair in $pairs) {
        $out = $null
        if ($pair.Async.IsCompleted) {
            try { $out = @($pair.PS.EndInvoke($pair.Async)) } catch {}
            try { $pair.PS.Dispose() } catch {}
            if ($out -and $out.Count -gt 0 -and [string]$out[0] -ne 'SKIP') { $script:LastBatchDone[($pair.C.Proto + '://' + $pair.C.Addr).ToLower()] = $true }
        } else {
            try { [void]$pair.PS.BeginStop($null, $null) } catch {}
        }
        if (-not $out -or $out.Count -eq 0 -or -not $out[0]) { continue }
        $f = ([string]$out[0]).Split('|')
        if ($f.Count -lt 6) { continue }
        $code = $f[0]
        if (-not (@('200','204','301','302','303','307','308','403') -contains $code)) { continue }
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
    try { $pool.Close() } catch {}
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
function Test-SitePage([string]$dom, $site) {
    if ($site.Name -eq 'Arena') {
        return ($dom -match '<title>Arena AI' -or $dom -match 'Experience\s+the frontier' -or $dom -match 'LLM Leaderboard' -or $dom -match 'New Chat')
    }
    return ($dom -match $site.TitleRx)
}

# Judges the rendered DOM of one page. Returns @($pass, $reason)
function Judge-Dom {
    param([string]$dom, $site)
    if (-not $dom) { return @($false, 'no output') }
    if ($dom -match '<title>\s*Just a moment') { return @($false, 'Cloudflare challenge page') }
    if ($dom -match 'Attention Required') { return @($false, 'Cloudflare block page') }
    if ($dom -match 'ERR_PROXY|ERR_TUNNEL|ERR_SOCKS|ERR_TIMED_OUT|ERR_CONNECTION|ERR_NAME_NOT') { return @($false, 'browser connection error through the proxy') }
    if ($dom -match 'google\.com/sorry|unusual traffic') { return @($false, 'blocked by Google (unusual traffic page)') }
    if ($dom.Length -gt 3000 -and (Test-SitePage $dom $site)) { return @($true, ('real ' + $site.Name + ' page rendered')) }
    return @($false, ('page loaded but the ' + $site.Name + ' page did not render'))
}

# REAL-BROWSER check: opens the site in a hidden (headless) browser through each
# proxy, 4 at a time. curl can succeed where a browser fails (speed, blocking,
# dropped connections) - this is the truth test. Press S to stop it.
# Returns: url -> @{ Ok = $true/$false; Reason = text }   (only for finished proxies)
function Verify-InBrowser {
    param([array]$Items, [int]$Parallel = 4, [int]$TimeoutSec = 55)
    $verdict = @{}
    if (-not $Browser -or -not (Test-Path $Browser) -or $Items.Count -eq 0) { return $verdict }
    $queue = New-Object System.Collections.Queue
    foreach ($it in $Items) { foreach ($site in $Sites) { $queue.Enqueue((New-Object PSObject -Property @{ Item = $it; Site = $site })) } }
    $running = New-Object System.Collections.ArrayList
    $agg = @{}
    $cleanup = New-Object System.Collections.ArrayList
    $prevStop = $script:StopEnabled
    $script:StopEnabled = $true
    $script:StopRequested = $false
    $total = $queue.Count; $finishedN = 0
    $sw = [Diagnostics.Stopwatch]::StartNew(); $lastShown = 0
    while ($queue.Count -gt 0 -or $running.Count -gt 0) {
        if (Test-StopKey) {
            foreach ($j in $running) { try { $j.Proc.Kill() } catch {}; Stop-TestBrowser $j.Tp; [void]$cleanup.Add($j) }
            $running.Clear()
            Info '    Real-browser check stopped by you.' 'Yellow'
            break
        }
        while ($running.Count -lt $Parallel -and $queue.Count -gt 0) {
            $job = $queue.Dequeue()
            $id = [Guid]::NewGuid().ToString('N').Substring(0, 8)
            $tp = Join-Path $WorkDir ('TestProfile_' + $id)
            $domFile = Join-Path $WorkDir ('dom_' + $id + '.html')
            $errFile = Join-Path $WorkDir ('dom_' + $id + '.err')
            try { New-Item -ItemType Directory -Path $tp -Force | Out-Null } catch {}
            $argsStr = '--headless --disable-gpu --no-first-run --disable-quic --hide-scrollbars --mute-audio --window-size=1280,900 --user-data-dir="' + $tp + '" --proxy-server="' + $job.Item.Url + '" --virtual-time-budget=20000 --timeout=25000 --dump-dom "' + $job.Site.Root + '"'
            $proc = $null
            try { $proc = Start-Process -FilePath $Browser -ArgumentList $argsStr -PassThru -NoNewWindow -RedirectStandardOutput $domFile -RedirectStandardError $errFile } catch {}
            [void]$running.Add((New-Object PSObject -Property @{ Job = $job; Proc = $proc; Tp = $tp; Dom = $domFile; Err = $errFile; Started = (Get-Date) }))
        }
        for ($i = $running.Count - 1; $i -ge 0; $i--) {
            $j = $running[$i]
            $exited = $true
            if ($j.Proc) { try { $exited = $j.Proc.HasExited } catch { $exited = $true } }
            $timedOut = (((Get-Date) - $j.Started).TotalSeconds -gt $TimeoutSec)
            if (-not $exited -and -not $timedOut) { continue }
            $pass = $false; $reason = 'browser did not start'
            if ($j.Proc) {
                if (-not $exited) { $reason = 'timeout (proxy too slow / stuck)'; try { $j.Proc.Kill() } catch {} }
                else {
                    $dom = ''
                    try { if (Test-Path $j.Dom) { $dom = [IO.File]::ReadAllText($j.Dom) } } catch {}
                    $jr = Judge-Dom $dom $j.Job.Site
                    $pass = [bool]$jr[0]; $reason = [string]$jr[1]
                }
            }
            Stop-TestBrowser $j.Tp
            [void]$cleanup.Add($j)
            $url = $j.Job.Item.Url
            if (-not $agg.ContainsKey($url)) { $agg[$url] = New-Object PSObject -Property @{ Pass = 0; Fail = 0; Reason = '' } }
            if ($pass) { $agg[$url].Pass++ } else { $agg[$url].Fail++; $agg[$url].Reason = ($j.Job.Site.Name + ': ' + $reason) }
            if ($agg[$url].Pass + $agg[$url].Fail -ge $Sites.Count) {
                $ok = ($agg[$url].Fail -eq 0)
                $rs = $reason; if ($ok -and $Sites.Count -gt 1) { $rs = 'all pages rendered' }
                if (-not $ok) { $rs = $agg[$url].Reason }
                $verdict[$url] = @{ Ok = $ok; Reason = $rs }
            }
            $running.RemoveAt($i)
            $finishedN++
        }
        if (($sw.Elapsed.TotalSeconds - $lastShown) -ge 10) {
            $lastShown = $sw.Elapsed.TotalSeconds
            $okN = @($verdict.Values | Where-Object { $_.Ok }).Count
            Write-Host ('    ... browser checks ' + $finishedN + ' of ' + $total + ' done, ' + $okN + ' proxies opened the page') -ForegroundColor DarkGray
        }
        Start-Sleep -Milliseconds 400
    }
    Start-Sleep -Milliseconds 400
    foreach ($j in $cleanup) {
        try { Remove-Item $j.Tp -Recurse -Force -ErrorAction SilentlyContinue } catch {}
        try { Remove-Item $j.Dom, $j.Err -Force -ErrorAction SilentlyContinue } catch {}
    }
    $script:StopEnabled = $prevStop
    $script:StopRequested = $false
    return $verdict
}

function Test-BrowserCandidate($r) {
    if (-not $Browser -or -not (Test-Path $Browser)) {
        Info '    (browser test skipped: browser path not available)' 'DarkYellow'
        return $false
    }
    $v = Verify-InBrowser @($r) 1 45
    $ok = $false; $reason = 'no result'
    if ($v.ContainsKey($r.Url)) { $ok = [bool]$v[$r.Url].Ok; $reason = [string]$v[$r.Url].Reason }
    if ($ok) { Info ("    [PASS] " + $r.Url + " -> " + $reason) 'Green' }
    else { Write-Host ("    [fail] " + $r.Url + " -> " + $reason) -ForegroundColor DarkYellow }
    return $ok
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
            Info ('    Headless test failed, but this proxy DID deliver the real ' + $SiteName + ' page - a visible Chrome may still pass. Using it.') 'Yellow'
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
        Write-Host ("  {0}  {1}s  page: {2} (HTTP {3})" -f $r.Url, $r.TimeSec.ToString('0.00', $Invariant), $rs, $r.RootCode)
    }
    if ($Grade -eq 'BROWSER_VERIFIED') { $gtxt = ('PASSED the real-Chrome ' + $SiteHost + ' test') }
    elseif ($Grade -eq 'ROOT_VERIFIED') { $gtxt = ('real ' + $SiteHost + ' home-page HTML received through it') }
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
    Update-SavedFile -Good @($Pool | Where-Object { (Is-Proven $_) -and ($_.Tier -eq $null -or $_.Tier -ge 1) -and $_.BrowserOK -ne $false })
    exit 0
}


# ---------------- TOP-100 list mode helpers ----------------
function Fit-Text($Text, $Width) {
    $str = [string]$Text
    if ($str.Length -gt $Width) { return $str.Substring(0, $Width) }
    return $str.PadRight($Width)
}


# ---------------- Parallel proxy-list download (saves minutes on slow links) ----------------
$script:ListCache = @{}
$script:PrefetchOk = $false
function Prefetch-Lists($srcs, $long = $false) {
    $maxT = 25; $deadlineSec = 80
    if ($long) { $maxT = 100; $deadlineSec = 220 }
    $pool = [RunspaceFactory]::CreateRunspacePool(1, 12)
    $pool.Open()
    $sb = {
        param($curl, $url, $ua, $mt)
        $t = & $curl -sfL --max-time $mt -A $ua $url 2>$null
        if (-not $t -and $url -match '^https://raw\.githubusercontent\.com/([^/]+)/([^/]+)/(?:refs/heads/)?([^/]+)/(.+)$') {
            $o = $matches[1]; $rp = $matches[2]; $br = $matches[3]; $pth = $matches[4]
            foreach ($hn in @('cdn', 'fastly', 'gcore')) {
                $t = & $curl -sfL --max-time $mt -A $ua ('https://' + $hn + '.jsdelivr.net/gh/' + $o + '/' + $rp + '@' + $br + '/' + $pth) 2>$null
                if ($t) { break }
            }
        }
        if ($t) { return ($t -join "`n") }
        return ''
    }
    $jobs = New-Object System.Collections.ArrayList
    foreach ($s in $srcs) {
        $ps = [PowerShell]::Create()
        $ps.RunspacePool = $pool
        [void]$ps.AddScript($sb.ToString()).AddArgument($CurlExe).AddArgument($s.Url).AddArgument($UA).AddArgument($maxT)
        $async = $ps.BeginInvoke()
        [void]$jobs.Add((New-Object PSObject -Property @{ PS = $ps; Async = $async; Url = $s.Url }))
    }
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($sw.Elapsed.TotalSeconds -lt $deadlineSec) {
        $left = 0
        foreach ($j in $jobs) { if (-not $j.Async.IsCompleted) { $left++ } }
        if ($left -eq 0) { break }
        Start-Sleep -Milliseconds 200
    }
    foreach ($j in $jobs) {
        if ($j.Async.IsCompleted) {
            try {
                $o = @($j.PS.EndInvoke($j.Async))
                if ($o.Count -gt 0 -and $o[0]) { $script:ListCache[$j.Url] = [string]$o[0] }
            } catch {}
            try { $j.PS.Dispose() } catch {}
        } else {
            try { [void]$j.PS.BeginStop($null, $null) } catch {}
        }
    }
    try { $pool.Close() } catch {}
    $script:PrefetchOk = ($script:ListCache.Count -gt 0)
    Info ("    Downloaded " + $script:ListCache.Count + " of " + @($srcs).Count + " lists.")
}

# ---------------- Geo lookup (country / city / lat / lon / time zone), free ip-api.com ----------------
$script:GeoCache = @{}
$script:LastGeoCall = $null
$script:LastAdded = 0
$script:LastUpdated = 0

function Parse-GeoObject([string]$obj) {
    if (-not $obj) { return $null }
    if ($obj -match '"status"\s*:\s*"fail"') { return $null }
    $mla = [regex]::Match($obj, '"lat"\s*:\s*(-?[0-9]+(?:\.[0-9]+)?)')
    $mlo = [regex]::Match($obj, '"lon"\s*:\s*(-?[0-9]+(?:\.[0-9]+)?)')
    if (-not $mla.Success -or -not $mlo.Success) { return $null }
    $lat = [double]::Parse($mla.Groups[1].Value, $Invariant)
    $lon = [double]::Parse($mlo.Groups[1].Value, $Invariant)
    $q = ''; $cn = 'Unknown'; $cc = ''; $city = ''; $tz = ''; $isp = ''
    $m = [regex]::Match($obj, '"query"\s*:\s*"([^"]*)"');       if ($m.Success) { $q = $m.Groups[1].Value }
    $m = [regex]::Match($obj, '"country"\s*:\s*"([^"]*)"');     if ($m.Success) { $cn = $m.Groups[1].Value }
    $m = [regex]::Match($obj, '"countryCode"\s*:\s*"([^"]*)"'); if ($m.Success) { $cc = $m.Groups[1].Value }
    $m = [regex]::Match($obj, '"city"\s*:\s*"([^"]*)"');        if ($m.Success) { $city = $m.Groups[1].Value }
    $m = [regex]::Match($obj, '"timezone"\s*:\s*"([^"]*)"');    if ($m.Success) { $tz = $m.Groups[1].Value }
    $m = [regex]::Match($obj, '"isp"\s*:\s*"([^"]*)"');         if ($m.Success) { $isp = $m.Groups[1].Value }
    $off = $null
    $m = [regex]::Match($obj, '"offset"\s*:\s*(-?[0-9]+)'); if ($m.Success) { $off = [int]$m.Groups[1].Value }
    return (New-Object PSObject -Property @{ Query = $q; Country = $cn; Code = $cc; City = $city; Lat = $lat; Lon = $lon; Tz = $tz; Offset = $off; Isp = $isp })
}

# Country lookup for up to 100 IPs in ONE request (ip-api batch, plain HTTP
# so it also works on Windows 7). Returns IP -> geo object.
function Get-CountryMap {
    param([array]$Ips)
    $map = @{}
    $unique = @($Ips | Select-Object -Unique)
    if ($unique.Count -eq 0) { return $map }
    $quoted = @($unique | ForEach-Object { '"' + $_ + '"' })
    $jsonReq = '[' + ($quoted -join ',') + ']'
    $apiUrl = 'http://ip-api.com/batch?fields=status,query,country,countryCode,city,lat,lon,timezone'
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
        $g = Parse-GeoObject $m.Value
        if ($g -and $g.Query) { $map[$g.Query] = $g }
    }
    return $map
}

# Fills $script:GeoCache for the given IPs (100 per request; ip-api free
# limit is 15 batch requests per minute, so we pause between requests).
function Ensure-Geo {
    param([array]$Ips)
    $need = @($Ips | Select-Object -Unique | Where-Object { -not $script:GeoCache.ContainsKey($_) })
    if ($need.Count -eq 0) { return }
    $first = $true
    for ($i = 0; $i -lt $need.Count; $i += 100) {
        if ($script:LastGeoCall) {
            $wait = 4 - ([DateTime]::UtcNow - $script:LastGeoCall).TotalSeconds
            if ($wait -gt 0) { Start-Sleep -Milliseconds ([int]($wait * 1000)) }
        }
        $script:LastGeoCall = [DateTime]::UtcNow
        $part = @($need | Select-Object -Skip $i -First 100)
        $m = Get-CountryMap $part
        if ($m.Count -eq 0) { Start-Sleep -Seconds 20; $m = Get-CountryMap $part }   # rate limit: wait and retry once
        foreach ($k in @($m.Keys)) { $script:GeoCache[$k] = $m[$k] }
    }
}

# A proxy counts as WORKING only with proof from the TEST SITE itself (YouTube is
# filtered in Iran, so "Google answered" proves nothing): its real page came back
# through the proxy, and it is not blocked.
function Is-Proven($r) {
    if (-not $r -or $r.RootChallenge) { return $false }
    if ($r.RootClean) { return $true }
    # several test sites: only a real page on ALL of them counts
    if ($Sites.Count -gt 1) { return $false }
    # one site: the site's own quick URL must have answered (YouTube: 204) and its page must have come back
    return (($StageOk -contains [string]$r.Code) -and ($r.RootCode -eq '200' -or $r.RootCode -eq '206'))
}

# Keeps only proxies located in the wanted country ($WantCountry) and drops the
# EXCLUDED countries ($ExcludeList, default IR/CN/KP: the sites are filtered there).
function Filter-ByCountry {
    param([array]$Alive, [bool]$NoCap = $false)
    if (-not $WantCountry -and $ExcludeList.Count -eq 0) { return @($Alive) }
    $cap = @($Alive | Sort-Object TcpMs)
    if ($WantCountry -and -not $NoCap) { $cap = @($cap | Select-Object -First 300) }
    if ($cap.Count -eq 0) { return @() }
    Ensure-Geo @($cap | ForEach-Object { $_.Addr.Split(':')[0] })
    $keep = @()
    foreach ($a in $cap) {
        $g = $script:GeoCache[$a.Addr.Split(':')[0]]
        if ($WantCountry) {
            if ($g -and $g.Code -eq $WantCountry) { $keep += $a }
        } else {
            if ($g -and ($ExcludeList -contains $g.Code)) { continue }
            $keep += $a
        }
    }
    return $keep
}

# Real EXIT location of a proxy: ask ip-api THROUGH the proxy (it answers
# about the IP it sees). Falls back to looking up the proxy's own IP.
function Get-ExitGeo {
    param([string]$ProxyUrl)
    if (-not $ProxyUrl) { return $null }
    $fields = 'status,query,country,countryCode,city,lat,lon,timezone,offset,isp'
    $px = $ProxyUrl -replace '^socks5://', 'socks5h://'
    try {
        $raw = & $CurlExe -s --connect-timeout 5 --max-time 9 -x $px ('http://ip-api.com/json/?fields=' + $fields) 2>$null
        if ($raw) {
            $g = Parse-GeoObject (($raw) -join "`n")
            if ($g) { return $g }
        }
    } catch {}
    $ipm = [regex]::Match($ProxyUrl, '(\d{1,3}(?:\.\d{1,3}){3})')
    if ($ipm.Success) {
        try {
            $raw = & $CurlExe -s --max-time 10 ('http://ip-api.com/json/' + $ipm.Value + '?fields=' + $fields) 2>$null
            if ($raw) {
                $g = Parse-GeoObject (($raw) -join "`n")
                if ($g) { return $g }
            }
        } catch {}
    }
    return $null
}

function Format-TopLine {
    param($Item, [int]$Number)
    $ct = [string]$Item.Country
    if (-not $ct) { $ct = 'Unknown' }
    if ($Item.CountryCode) { $ct = $ct + ' (' + $Item.CountryCode + ')' }
    $pingTxt = ([string]$Item.TcpMs) + ' ms'
    return ("{0,3}. {1} {2} {3} {4} {5}" -f $Number, (Fit-Text $Item.Cat 9), (Fit-Text $pingTxt 8), (Fit-Text $ct 22), (Fit-Text $Item.Url 30), $Item.Status)
}

# With ~1500 connections in flight the first ping is inflated, so the working
# candidates are pinged again a few at a time (accurate numbers, correct order).
function Refine-Ping {
    param([array]$Items)
    if ($Items.Count -eq 0) { return @() }
    Info ('[*] Measuring accurate ping of ' + $Items.Count + ' reachable proxies...') 'White'
    $fresh = @{}
    $size = 120
    $n = [int][Math]::Ceiling($Items.Count / $size)
    for ($i = 0; $i -lt $n; $i++) {
        $a = $i * $size
        $b = [Math]::Min($a + $size - 1, $Items.Count - 1)
        foreach ($x in @(Tcp-Filter @($Items[$a..$b]) 3000)) { $fresh[($x.Proto + '://' + $x.Addr)] = $x.TcpMs }
        if ($script:StopRequested) { Info '    (accurate ping check skipped by you)' 'Yellow'; break }
        if ($n -gt 20 -and (($i + 1) % 25) -eq 0) { Write-Host ('    ping check ' + ($i + 1) + ' of ' + $n) -ForegroundColor DarkGray }
    }
    foreach ($it in $Items) {
        $k = $it.Proto + '://' + $it.Addr
        if ($fresh.ContainsKey($k)) { $it.TcpMs = $fresh[$k] }
    }
    return @($Items | Sort-Object TcpMs)
}

function Get-CatColor([string]$Cat) {
    if ($Cat -eq 'VERIFIED') { return 'Green' }
    if ($Cat -eq 'EXCELLENT') { return 'Cyan' }
    if ($Cat -eq 'GOOD') { return 'DarkCyan' }
    if ($Cat -eq 'USABLE') { return 'Yellow' }
    if ($Cat -eq 'BLOCKED') { return 'Red' }
    return 'DarkGray'
}

# Counts per class, protocols and top countries (colored).
function Show-Summary {
    param([array]$Items)
    $cats = @(
        @('VERIFIED', 'opened in a real browser'),
        @('EXCELLENT', ('real ' + $SiteName + ' page OK + fast')),
        @('GOOD', 'real page OK, or verified HTTPS'),
        @('USABLE', 'HTTPS OK, page not confirmed'),
        @('BLOCKED', 'blocked / challenge page (not saved)'),
        @('DEAD', 'reachable but no HTTPS answer')
    )
    Write-Host ''
    Info ('==================== RESULTS: ' + $Items.Count + ' proxies tested ====================') 'White'
    foreach ($c in $cats) {
        $n = @($Items | Where-Object { $_.Cat -eq $c[0] }).Count
        $bar = '#' * [Math]::Min($n, 36)
        $col = Get-CatColor $c[0]
        Write-Host ('  ' + (Fit-Text $c[0] 10) + ('{0,4}  ' -f $n)) -NoNewline -ForegroundColor $col
        Write-Host (Fit-Text $bar 37) -NoNewline -ForegroundColor $col
        Write-Host $c[1] -ForegroundColor DarkGray
    }
    $good = @($Items | Where-Object { $_.CatRank -le 3 })
    $h = @($good | Where-Object { $_.Proto -eq 'http' }).Count
    $s5 = @($good | Where-Object { $_.Proto -eq 'socks5' }).Count
    $top = @($good | Where-Object { $_.CountryCode } | Group-Object CountryCode | Sort-Object Count -Descending | Select-Object -First 6 | ForEach-Object { $_.Name + ' ' + $_.Count })
    Write-Host ('  Working: HTTP ' + $h + '   SOCKS5 ' + $s5 + '   Top countries: ' + ($top -join ', ')) -ForegroundColor White
}

function Pick-FromTopList {
    param([array]$Items, [int]$DefaultNumber, [bool]$Grouped = $false)
    $pageSize = 20
    $page = [int][Math]::Floor(($DefaultNumber - 1) / $pageSize)
    if ($Grouped) { $page = 0 }
    $titleTxt = 'TOP ' + $Items.Count + ' BY PING'
    if ($Grouped) { $titleTxt = [string]$Items.Count + ' PROXIES BY CATEGORY' }
    while ($true) {
        $pages = [int][Math]::Ceiling($Items.Count / $pageSize)
        if ($pages -lt 1) { $pages = 1 }
        if ($page -ge $pages) { $page = 0 }
        if ($page -lt 0) { $page = $pages - 1 }
        Write-Host ''
        Info ('==================== ' + $titleTxt + ' - page ' + ($page + 1) + '/' + $pages + ' ====================') 'White'
        Write-Host '  ' -NoNewline
        Write-Host 'VERIFIED' -NoNewline -ForegroundColor Green;   Write-Host ' opened in a real browser   ' -NoNewline -ForegroundColor DarkGray
        Write-Host 'EXCELLENT' -NoNewline -ForegroundColor Cyan;   Write-Host ' real page OK + fast' -ForegroundColor DarkGray
        Write-Host '  ' -NoNewline
        Write-Host 'GOOD' -NoNewline -ForegroundColor DarkCyan;    Write-Host ' real page / HTTPS OK   ' -NoNewline -ForegroundColor DarkGray
        Write-Host 'USABLE' -NoNewline -ForegroundColor Yellow;    Write-Host ' page not confirmed' -ForegroundColor DarkGray
        Write-Host '  ' -NoNewline
        Write-Host 'BLOCKED' -NoNewline -ForegroundColor Red;      Write-Host ' challenge page   ' -NoNewline -ForegroundColor DarkGray
        Write-Host 'DEAD' -NoNewline -ForegroundColor DarkGray;    Write-Host ' no HTTPS' -ForegroundColor DarkGray
        if ($Grouped) { Write-Host ('  BEST PICK: ' + (Format-TopLine $Items[$DefaultNumber - 1] $DefaultNumber)) -ForegroundColor Black -BackgroundColor Green }
        Write-Host ("{0,3}  {1} {2} {3} {4} {5}" -f 'No.', (Fit-Text 'CLASS' 9), (Fit-Text 'PING' 8), (Fit-Text 'COUNTRY' 22), (Fit-Text 'PROXY' 30), 'STATUS') -ForegroundColor White
        $start = $page * $pageSize
        $end = [Math]::Min($start + $pageSize - 1, $Items.Count - 1)
        for ($i = $start; $i -le $end; $i++) {
            $it = $Items[$i]
            $num = $i + 1
            if ($Grouped -and ($i -eq $start -or $it.Cat -ne $Items[$i - 1].Cat)) {
                $total = @($Items | Where-Object { $_.Cat -eq $it.Cat }).Count
                Write-Host ('  ---- ' + $it.Cat + ' (' + $total + ') ----') -ForegroundColor (Get-CatColor $it.Cat)
            }
            $line = Format-TopLine $it $num
            if ($num -eq $DefaultNumber) {
                Write-Host ($line + '  <== BEST') -ForegroundColor Black -BackgroundColor Green
            } else {
                Write-Host $line -ForegroundColor (Get-CatColor $it.Cat)
            }
        }
        Write-Host '------------------------------------------------------------' -ForegroundColor DarkGray
        Write-Host '  number' -NoNewline -ForegroundColor Yellow;  Write-Host ' = connect with that proxy    ' -NoNewline
        Write-Host 'Enter' -NoNewline -ForegroundColor Yellow;     Write-Host (' = my BEST pick (#' + $DefaultNumber + ')')
        Write-Host '  N' -NoNewline -ForegroundColor Yellow;       Write-Host ' next page   ' -NoNewline
        Write-Host 'P' -NoNewline -ForegroundColor Yellow;         Write-Host ' previous page   ' -NoNewline
        Write-Host 'A' -NoNewline -ForegroundColor Yellow;         Write-Host ' show all   ' -NoNewline
        Write-Host 'V / E / G / U' -NoNewline -ForegroundColor Yellow; Write-Host ' jump to VERIFIED / EXCELLENT / GOOD / USABLE'
        $choice = Read-Host 'Your choice'
        $choice = ([string]$choice).Trim()
        if ($choice.Length -eq 0) { return $Items[$DefaultNumber - 1] }
        $low = $choice.ToLower()
        if ($low -eq 'n' -or $low -eq '+') { $page++; continue }
        if ($low -eq 'p' -or $low -eq '-') { $page--; continue }
        if ($low -eq 'a' -or $low -eq 'all') { $pageSize = 100; $page = 0; continue }
        $jump = ''
        if ($low -eq 'v') { $jump = 'VERIFIED' } elseif ($low -eq 'e') { $jump = 'EXCELLENT' } elseif ($low -eq 'g') { $jump = 'GOOD' } elseif ($low -eq 'u') { $jump = 'USABLE' }
        if ($jump) {
            $idx = -1
            for ($k = 0; $k -lt $Items.Count; $k++) { if ($Items[$k].Cat -eq $jump) { $idx = $k; break } }
            if ($idx -ge 0) { $page = [int][Math]::Floor($idx / $pageSize) } else { Info ('No ' + $jump + ' proxy in this list.') 'Yellow' }
            continue
        }
        if ($choice -match '^[0-9]+$') {
            $n = [int]$choice
            if ($n -ge 1 -and $n -le $Items.Count) { return $Items[$n - 1] }
        }
        Info 'Invalid choice - try again.' 'Yellow'
    }
}


function Run-Top100 {
    param([array]$Sources, [bool]$Deep = $false)
    Show-DirectCheck
    $sampleCap = 1600; $topN = 100; $threads = 30; $maxSec = 170; $aliveStop = 600; $cntryStop = 60
    $chunkSize = 500; $tcpTimeout = 2600; $parseMax = 3000
    # DEEP SCAN: no caps at all - every list is read completely, every proxy is pinged,
    # every reachable proxy is tested. (0 = unlimited)
    if ($Deep) { $sampleCap = 0; $topN = 0; $threads = 60; $maxSec = 900; $aliveStop = 0; $cntryStop = 0; $chunkSize = 1500; $tcpTimeout = 3500; $parseMax = 0 }
    $script:StopEnabled = $Deep; $script:StopRequested = $false
    if ($Deep) {
        Info '[*] DEEP SCAN (no limits): reading EVERY list completely and pinging EVERY proxy...' 'White'
        Info '    Press S at any time to stop scanning and test what was found so far.' 'Yellow'
    }
    else { Info '[*] TOP-100 mode: collecting proxies and measuring ping...' 'White' }
    if ($WantCountry) { Info ('[*] Location filter: only proxies located in ' + $WantCountry + ' are kept.') 'White' }
    $seen = @{}
    $aliveAll = @()
    $aliveAny = @()
    $srcNo = 0
    foreach ($src in $Sources) {
        $srcNo++
        Info ("[*] Reading " + $src.Proto.ToUpper() + " list...")
        Write-Host ("    " + $src.Url)
        $txt = Download-List $src.Url
        if (-not $txt) { Info '    (download failed, skipping)' 'DarkYellow'; continue }
        $allList = New-Object System.Collections.ArrayList
        foreach ($pp in @(Parse-Proxies $txt $src.Proto $parseMax)) {
            $key = $pp.Proto + '://' + $pp.Addr
            if (-not $seen.ContainsKey($key)) { $seen[$key] = $true; [void]$allList.Add($pp) }
        }
        $all = @($allList.ToArray())
        if ($all.Count -eq 0) { Info '    (no new proxies in this list)' 'DarkYellow'; continue }
        Info ("    Got " + $all.Count + " candidates.")
        if (-not $Deep) { $all = @(Sample-Shuffle $all $sampleCap) }
        $srcAlive = @()
        for ($start = 0; $start -lt $all.Count; $start += $chunkSize) {
            $end = [Math]::Min($start + $chunkSize - 1, $all.Count - 1)
            $chunk = @($all[$start..$end])
            Write-Host ("[*] Ping scan: " + ($start + 1) + "-" + ($end + 1) + " of " + $all.Count + "...")
            $srcAlive += @(Tcp-Filter $chunk $tcpTimeout)
            if ($script:StopRequested) { break }
        }
        $aliveAny += $srcAlive
        if ($WantCountry) {
            $aliveAll += @(Filter-ByCountry $srcAlive $Deep)
            Write-Host ("    Reachable so far: " + $aliveAny.Count + "   located in " + $WantCountry + ": " + $aliveAll.Count)
            if ($cntryStop -gt 0 -and $aliveAll.Count -ge $cntryStop) { break }
        } else {
            $aliveAll += @(Filter-ByCountry $srcAlive $Deep)
            Write-Host ("    Reachable so far: " + $aliveAll.Count)
            if (-not $Deep -and $srcNo -ge 3 -and $aliveAll.Count -ge 250) { break }
            if ($aliveStop -gt 0 -and $aliveAll.Count -ge $aliveStop) { break }
        }
        if ($script:StopRequested) { Info '[!] Scan stopped by you - continuing with the proxies found so far.' 'Yellow'; break }
    }
    if ($WantCountry -and $aliveAll.Count -eq 0 -and $aliveAny.Count -gt 0) {
        Info ('[!] No reachable proxy located in ' + $WantCountry + ' right now - showing the nearest ones from any country instead.') 'Yellow'
        $aliveAll = $aliveAny
    }
    if ($aliveAll.Count -eq 0) {
        Write-Host ''
        Info '[X] No reachable proxy found this time.' 'Red'
        exit 1
    }

    $script:StopRequested = $false
    $top = @($aliveAll | Sort-Object TcpMs)
    if ($topN -gt 0) { $top = @($top | Select-Object -First $topN) }
    if ($Deep) { Info '    (press S to skip the ping check)' 'DarkGray' }
    $top = @(Refine-Ping $top)
    $script:StopRequested = $false
    $resultsByUrl = @{}
    if ($Deep) {
        Info ("[*] DEEP TEST: " + $top.Count + " reachable proxies, tested on " + $SiteHost + " " + $threads + " at a time (this can take a long time)...") 'White'
        Info '    Press S at any time to stop testing and show the results found so far.' 'Yellow'
        $testedSet = @{}
        $roundSize = 1200
        $rounds = [int][Math]::Ceiling($top.Count / $roundSize)
        for ($ri = 0; $ri -lt $rounds; $ri++) {
            $chunk = @($top | Select-Object -Skip ($ri * $roundSize) -First $roundSize)
            Info ("[*] Round " + ($ri + 1) + " of " + $rounds + ": proxies " + (($ri * $roundSize) + 1) + " to " + (($ri * $roundSize) + $chunk.Count) + " of " + $top.Count) 'White'
            $rr = @(Test-Batch $chunk $threads $maxSec $true)
            foreach ($r in $rr) { $resultsByUrl[$r.Url] = $r }
            foreach ($u in @($script:LastBatchDone.Keys)) { $testedSet[$u] = $true }
            # keep every working proxy right away (survives Ctrl+C / closing the window)
            Update-SavedFile -Good @($rr | Where-Object { Is-Proven $_ })
            $okTotal = @($resultsByUrl.Values | Where-Object { Is-Proven $_ }).Count
            Info ("    Working so far: " + $okTotal + "   (saved to your list as they are found)") 'Green'
            if ($script:StopRequested) { break }
        }
        if ($script:StopRequested) {
            $top = @($top | Where-Object { $testedSet.ContainsKey(($_.Proto + '://' + $_.Addr).ToLower()) })
            Info ('[!] Stopped by you: ' + $top.Count + ' proxies were tested - showing the results so far.') 'Yellow'
            if ($top.Count -eq 0) { Info '[X] Stopped before any proxy was tested.' 'Red'; exit 1 }
        }
    } else {
        Info ("[*] Testing the TOP " + $top.Count + " (lowest ping) against " + $SiteHost + " - " + $threads + " at a time...") 'White'
        foreach ($r in @(Test-Batch $top $threads $maxSec $true)) { $resultsByUrl[$r.Url] = $r }
    }
    $script:StopEnabled = $false
    $script:StopRequested = $false
    Finish-TopList $top $resultsByUrl $Deep
}

# Shared by the search (TOP 100) and the saved-list mode: country lookup,
# ping-sorted list, pick, last browser check.
function Finish-TopList {
    param([array]$top, $resultsByUrl, [bool]$Grouped = $false)
    Info '[*] Looking up countries...'
    $geoTop = $top
    if ($Grouped) {
        # deep scan: thousands were tested - only look up the working ones
        $geoTop = @($top | Where-Object { $k = $_.Proto + '://' + $_.Addr; $resultsByUrl.ContainsKey($k) -and -not $resultsByUrl[$k].RootChallenge })
    }
    $ips = @($geoTop | ForEach-Object { $_.Addr.Split(':')[0] })
    Ensure-Geo $ips
    $geo = $script:GeoCache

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
            if ($rootClean) { $tier = 3; $suggested = $true; $status = ('real ' + $SiteName + ' page OK') }
            elseif (($StageOk -contains [string]$code) -and ($rootCode -eq '200' -or $rootCode -eq '206') -and -not $rootChal) { $tier = 2; $suggested = $true; $status = ($SiteName + ' page received (title not confirmed)') }
            elseif (($StageOk -contains [string]$code) -and -not $rootChal) { $tier = 1; $status = ($SiteName + ' answers - page not confirmed') }
            elseif ($rootChal) { $tier = 0; $status = 'Blocked / challenge page' }
            else { $tier = 0; $status = ('Answers, but ' + $SiteName + ' is NOT reachable through it') }
        }
        $cat = 'DEAD'; $catRank = 5
        if ($rootChal) { $cat = 'BLOCKED'; $catRank = 4 }
        elseif ($tier -eq 3 -and $pingItem.TcpMs -le 250 -and $secs -le 1.5) { $cat = 'EXCELLENT'; $catRank = 1 }
        elseif ($tier -ge 2) { $cat = 'GOOD'; $catRank = 2 }
        elseif ($tier -eq 1) { $cat = 'USABLE'; $catRank = 3 }
        $display += (New-Object PSObject -Property @{
            Proto = $pingItem.Proto; Addr = $pingItem.Addr; Url = $url; TcpMs = $pingItem.TcpMs
            Code = $code; TimeSec = $secs; Verified = $ver; RootCode = $rootCode
            RootClean = $rootClean; RootChallenge = $rootChal; Score = $score
            Country = $country; CountryCode = $ccode; Tier = $tier
            IsSuggested = $suggested; Status = $status; Cat = $cat; CatRank = $catRank; BrowserOK = $null; BrowserNote = ''
        })
    }

    # ---- real-browser check of the best candidates (curl success does not always mean a browser works) ----
    if ($Browser -and (Test-Path $Browser)) {
        $nCheck = 12; if ($Grouped) { $nCheck = 60 }
        $cands = @($display | Where-Object { $_.CatRank -le 3 } | Sort-Object -Property @{ Expression = { $_.Tier }; Descending = $true }, @{ Expression = { $_.Score }; Descending = $false } | Select-Object -First $nCheck)
        if ($cands.Count -gt 0) {
            $estMin = [int][Math]::Ceiling($cands.Count * $Sites.Count * 30 / 4 / 60)
            Write-Host ''
            Info ('[*] REAL-BROWSER CHECK: opening ' + $SiteHost + ' in a hidden browser through the best ' + $cands.Count + ' proxies, 4 at a time (about ' + $estMin + ' min)...') 'White'
            Info '    Press S to stop this check.' 'Yellow'
            $bv = Verify-InBrowser $cands 4 55
            foreach ($it in $display) {
                if ($bv.ContainsKey($it.Url)) {
                    $it.BrowserOK = [bool]$bv[$it.Url].Ok
                    $it.BrowserNote = [string]$bv[$it.Url].Reason
                    if ($it.BrowserOK) {
                        $it.Cat = 'VERIFIED'; $it.CatRank = 0
                        $it.Status = ('VERIFIED - ' + $SiteName + ' really opened in a browser')
                    } else {
                        $it.Cat = 'USABLE'; $it.CatRank = 3
                        $it.Status = ('Browser test failed - ' + $it.BrowserNote)
                    }
                }
            }
            $okN = @($display | Where-Object { $_.BrowserOK -eq $true }).Count
            if ($okN -gt 0) { Info ('[*] ' + $okN + ' proxies really opened ' + $SiteHost + ' in a browser - they are marked VERIFIED.') 'Green' }
            else {
                Info ('[!] NONE of the ' + $cands.Count + ' best proxies could open ' + $SiteHost + ' in a real browser.') 'Red'
                Info '    Free proxies are often too slow or blocked by these sites. The list below is curl-tested only:' 'Yellow'
                Info '    try another scan later, switch the site with the T key, or use a paid proxy / VPN.' 'Yellow'
            }
        }
    } else {
        Info '    (real-browser check skipped: no Chromium browser was found)' 'DarkGray'
    }

    if ($Grouped) { $display = @($display | Sort-Object CatRank, TcpMs) }
    Update-SavedFile -Good @($display | Where-Object { (Is-Proven $_) -and $_.BrowserOK -ne $false })
    if ($SaveFile -and ($script:LastAdded + $script:LastUpdated) -gt 0) {
        Info ('[*] Registered as OK in your saved list: ' + ($script:LastAdded + $script:LastUpdated) + ' proxies (' + $script:LastAdded + ' new) - ' + $SiteHost + ' really opened through them.') 'Green'
    }
    $allDisplay = $display
    if (@($display | Where-Object { $_.Tier -ge 1 }).Count -eq 0) {
        Show-Summary $allDisplay
        Info ('[X] No proxy in this list could open ' + $SiteHost + ' - not offering any of them.') 'Red'
        exit 1
    }
    if ($Grouped) {
        # deep scan: the list shows the working proxies; the summary counts everything
        $display = @($display | Where-Object { $_.CatRank -le 3 })
        if ($display.Count -eq 0) {
            Show-Summary $allDisplay
            Info '[X] No working proxy was found in this deep scan.' 'Red'
            exit 1
        }
    }

    # My suggestion: best score among the strongest tier available
    $defaultItem = $null
    $verOnes = @($display | Where-Object { $_.BrowserOK -eq $true } | Sort-Object Score | Select-Object -First 1)
    if ($verOnes.Count -gt 0) { $defaultItem = $verOnes[0] }
    if (-not $defaultItem) {
        foreach ($wantTier in @(3, 2, 1, 0)) {
            $cand = @($display | Where-Object { $_.Tier -eq $wantTier -and $_.BrowserOK -ne $false } | Sort-Object Score | Select-Object -First 1)
            if ($cand.Count -gt 0) { $defaultItem = $cand[0]; break }
        }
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
        $lines += ("No.  " + (Fit-Text 'CLASS' 9) + " " + (Fit-Text 'PING' 8) + " " + (Fit-Text 'COUNTRY' 22) + " " + (Fit-Text 'PROXY' 30) + " STATUS")
        for ($i = 0; $i -lt $display.Count; $i++) { $lines += (Format-TopLine $display[$i] ($i + 1)) }
        Set-Content -Path (Join-Path $WorkDir 'top100.txt') -Value $lines -Encoding UTF8
    } catch {}

    Show-Summary $allDisplay
    $pick = Pick-FromTopList $display $defaultNumber $Grouped
    $pickNumber = 0
    for ($i = 0; $i -lt $display.Count; $i++) {
        if ($display[$i].Url -eq $pick.Url) { $pickNumber = $i + 1; break }
    }
    Info ("[*] You selected #" + $pickNumber + ": " + $pick.Url + "  (" + $pick.Country + ", ping " + $pick.TcpMs + " ms)") 'Green'
    $script:FallbackPool = @($display | Where-Object { $_.Tier -gt 0 })

    $grade = 'FALLBACK'
    if ($pick.BrowserOK -eq $true) { $grade = 'BROWSER_VERIFIED' }
    elseif ($pick.RootClean) { $grade = 'ROOT_VERIFIED' }
    if ($pick.Tier -ge 1 -and $Browser -and (Test-Path $Browser)) {
        $script:BrowserTestsDone++
        Info ("[*] One last real-browser check of your pick (up to ~30s)...")
        $okBrowser = Test-BrowserCandidate $pick
        if ($okBrowser) { $grade = 'BROWSER_VERIFIED' }
    }
    Finish-With $pick $display $grade
}


# ---------------- LOCATION CHANGER ----------------
# Chromium browsers (Chrome/Edge/Brave/Opera/Vivaldi): talks to the browser
# over its LOCAL debugging port (127.0.0.1 only) and sets the GPS location and
# time zone of every tab to the proxy's real exit location. The browser keeps
# its normal look and nothing is installed. When the browser closes, this
# helper ends and everything is back to normal.
# Firefox: writes a fake network-location answer into its own profile.
function Write-Status {
    param([string]$Text)
    if (-not $ResultFile) { return }
    try {
        $tmp = $ResultFile + '.tmp'
        Set-Content -Path $tmp -Value $Text -Encoding ASCII
        Move-Item -Path $tmp -Destination $ResultFile -Force
    } catch {}
}

function Clean-Ascii([string]$s, [string]$fallback) {
    $c = (([string]$s) -replace '[^A-Za-z0-9 ._/,+-]', '').Trim()
    if (-not $c) { return $fallback }
    return $c
}

$script:ws = $null
$script:cts = $null
$script:msgId = 0
$script:rxTask = $null
$script:rxSb = $null
$script:rxBuf = $null
$script:rxSeg = $null

function Send-Cdp {
    param([string]$Method, [string]$ParamsJson = '{}', [string]$SessionId = '')
    $script:msgId++
    $j = '{"id":' + $script:msgId + ',"method":"' + $Method + '","params":' + $ParamsJson
    if ($SessionId) { $j += ',"sessionId":"' + $SessionId + '"' }
    $j += '}'
    $bytes = [Text.Encoding]::UTF8.GetBytes($j)
    $seg = New-Object 'System.ArraySegment[byte]' -ArgumentList @(, $bytes)
    try { [void]$script:ws.SendAsync($seg, [System.Net.WebSockets.WebSocketMessageType]::Text, $true, $script:cts.Token).Wait(5000) } catch {}
    return $script:msgId
}

# Returns the next message text, '' on timeout, $null when the connection closed.
function Receive-Cdp {
    param([int]$TimeoutMs = 0)
    if (-not $script:rxBuf) {
        $script:rxBuf = New-Object byte[] 65536
        $script:rxSeg = New-Object 'System.ArraySegment[byte]' -ArgumentList @(, $script:rxBuf)
        $script:rxSb = New-Object System.Text.StringBuilder
    }
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($true) {
        if (-not $script:rxTask) {
            try { $script:rxTask = $script:ws.ReceiveAsync($script:rxSeg, $script:cts.Token) } catch { return $null }
        }
        while (-not $script:rxTask.IsCompleted) {
            if ($script:ws.State -ne [System.Net.WebSockets.WebSocketState]::Open) { return $null }
            if ($TimeoutMs -gt 0 -and $sw.ElapsedMilliseconds -ge $TimeoutMs) { return '' }
            Start-Sleep -Milliseconds 20
        }
        $t = $script:rxTask
        $script:rxTask = $null
        if ($t.IsFaulted -or $t.IsCanceled) { return $null }
        $res = $t.Result
        if ($res.MessageType -eq [System.Net.WebSockets.WebSocketMessageType]::Close) { return $null }
        [void]$script:rxSb.Append([Text.Encoding]::UTF8.GetString($script:rxBuf, 0, $res.Count))
        if ($res.EndOfMessage) {
            $s = $script:rxSb.ToString()
            [void]$script:rxSb.Clear()
            return $s
        }
    }
}

function Run-LocSpoof {
    $g = Get-ExitGeo $Proxy
    if (-not $g) { Write-Status 'FAIL|could not detect the proxy location|-|-|-|-|-'; return }
    $country = Clean-Ascii $g.Country 'Unknown'
    $city = Clean-Ascii $g.City 'Unknown'
    $tz = Clean-Ascii $g.Tz ''
    $rnd = New-Object System.Random
    # tiny random offset (about 1 km) so it looks like a real device, not a city center
    $lat = $g.Lat + ($rnd.NextDouble() - 0.5) * 0.02
    $lon = $g.Lon + ($rnd.NextDouble() - 0.5) * 0.02
    $latS = $lat.ToString('0.000000', $Invariant)
    $lonS = $lon.ToString('0.000000', $Invariant)
    $winNote = '-'
    if ($Scope -eq 'WINDOWS') { $winNote = Apply-WindowsLocation $g }

    # Chromium writes its local control port into the profile folder
    $portFile = Join-Path $ProfileDir 'DevToolsActivePort'
    $port = ''; $wsPath = ''
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($sw.Elapsed.TotalSeconds -lt 30) {
        if (Test-Path $portFile) {
            $ln = @(Get-Content $portFile)
            if ($ln.Count -ge 2 -and ([string]$ln[0]) -match '^\d+$') { $port = ([string]$ln[0]).Trim(); $wsPath = ([string]$ln[1]).Trim(); break }
        }
        Start-Sleep -Milliseconds 300
    }
    if (-not $port) { Write-Status 'FAIL|the browser did not open its local control port|-|-|-|-|-'; return }

    $script:ws = New-Object System.Net.WebSockets.ClientWebSocket
    $script:cts = New-Object System.Threading.CancellationTokenSource
    $uri = New-Object System.Uri ('ws://127.0.0.1:' + $port + $wsPath)
    $connected = $false
    try { $connected = $script:ws.ConnectAsync($uri, $script:cts.Token).Wait(10000) } catch {}
    if (-not $connected -or $script:ws.State -ne [System.Net.WebSockets.WebSocketState]::Open) {
        Write-Status 'FAIL|could not connect to the browser control port|-|-|-|-|-'
        return
    }

    $emuTz = ''
    if ($tz) { $emuTz = '{"timezoneId":"' + $tz + '"}' }
    $emuGeo = '{"latitude":' + $latS + ',"longitude":' + $lonS + ',"accuracy":30}'
    $autoJson = '{"autoAttach":true,"waitForDebuggerOnStart":true,"flatten":true}'
    $attached = @{}
    $statusDone = $false
    $okLine = 'OK|' + $country + '|' + $city + '|' + $(if ($tz) { $tz } else { 'unchanged' }) + '|' + $latS + '|' + $lonS + '|' + $winNote

    [void](Send-Cdp 'Target.setAutoAttach' $autoJson)
    $getId = Send-Cdp 'Target.getTargets'
    $life = [Diagnostics.Stopwatch]::StartNew()

    while ($true) {
        $line = Receive-Cdp 1000
        if ($line -eq $null) { break }
        if ($line -eq '') {
            if (-not $statusDone -and $life.Elapsed.TotalSeconds -gt 25) {
                Write-Status 'FAIL|no browser tab could be reached|-|-|-|-|-'
                $statusDone = $true
            }
            continue
        }
        $m = $null
        try { $m = ConvertFrom-Json $line } catch { continue }
        if (-not $m) { continue }

        if ($m.method -eq 'Target.attachedToTarget') {
            $sid = [string]$m.params.sessionId
            $ti = $m.params.targetInfo
            $type = [string]$ti.type
            $attached[[string]$ti.targetId] = $true
            if ($type -eq 'page' -or $type -eq 'iframe') {
                if ($emuTz) { [void](Send-Cdp 'Emulation.setTimezoneOverride' $emuTz $sid) }
                [void](Send-Cdp 'Emulation.setGeolocationOverride' $emuGeo $sid)
                [void](Send-Cdp 'Target.setAutoAttach' $autoJson $sid)
                # a tab that was already open before we connected: reload it once so it starts with the new location
                if ($type -eq 'page' -and -not $m.params.waitingForDebugger -and ([string]$ti.url) -match '^https?://') {
                    [void](Send-Cdp 'Page.reload' '{}' $sid)
                }
                if ($type -eq 'page' -and -not $statusDone) { Write-Status $okLine; $statusDone = $true }
            }
            if ($m.params.waitingForDebugger) { [void](Send-Cdp 'Runtime.runIfWaitingForDebugger' '{}' $sid) }
        }
        elseif ($m.id -eq $getId -and $m.result) {
            foreach ($t in @($m.result.targetInfos)) {
                if ($t.type -eq 'page' -and -not $attached.ContainsKey([string]$t.targetId)) {
                    [void](Send-Cdp 'Target.attachToTarget' ('{"targetId":"' + $t.targetId + '","flatten":true}'))
                }
            }
        }
    }
    return
}

function Run-FirefoxGeo {
    $g = Get-ExitGeo $Proxy
    if (-not $g) { Write-Status 'FAIL|could not detect the proxy location|-|-|-|-|-'; exit 1 }
    $country = Clean-Ascii $g.Country 'Unknown'
    $city = Clean-Ascii $g.City 'Unknown'
    $tz = Clean-Ascii $g.Tz 'unchanged'
    $lat = ($g.Lat + ((New-Object System.Random).NextDouble() - 0.5) * 0.02).ToString('0.000000', $Invariant)
    $lon = ($g.Lon + ((New-Object System.Random).NextDouble() - 0.5) * 0.02).ToString('0.000000', $Invariant)
    $userjs = Join-Path $ProfileDir 'user.js'
    $lines = @(
        ('user_pref("geo.provider.network.url", "data:application/json,{\"location\": {\"lat\": ' + $lat + ', \"lng\": ' + $lon + '}, \"accuracy\": 30.0}");'),
        'user_pref("geo.provider.use_geoclue", false);',
        'user_pref("geo.provider.ms-windows-location", false);',
        'user_pref("geo.provider.use_corelocation", false);',
        'user_pref("geo.prompt.testing", true);',
        'user_pref("geo.prompt.testing.allow", true);'
    )
    try { Add-Content -Path $userjs -Value $lines -Encoding ASCII } catch { Write-Status 'FAIL|could not write the Firefox profile|-|-|-|-|-'; exit 1 }
    Write-Status ('OK|' + $country + '|' + $city + '|' + $tz + '|' + $lat + '|' + $lon + '|Firefox: GPS location only - the time zone stays as is')
    exit 0
}

# ---------------- WHOLE-WINDOWS scope (optional) ----------------
# Sets the Windows time zone (needs administrator) and the home region to the
# proxy country. Originals are saved in win_original.txt and put back when the
# browser closes (or at the next start of this file if it was killed).
$script:TzUtil = 'tzutil.exe'

function Test-IsAdmin {
    try {
        $id = [Security.Principal.WindowsIdentity]::GetCurrent()
        $p = New-Object Security.Principal.WindowsPrincipal($id)
        return $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    } catch { return $false }
}

function Get-WinTzId {
    param([string]$Iana, $OffsetSec)
    $map = @{
        'America/New_York'='Eastern Standard Time'; 'America/Toronto'='Eastern Standard Time'; 'America/Detroit'='Eastern Standard Time'
        'America/Chicago'='Central Standard Time'; 'America/Denver'='Mountain Standard Time'; 'America/Phoenix'='US Mountain Standard Time'
        'America/Los_Angeles'='Pacific Standard Time'; 'America/Vancouver'='Pacific Standard Time'; 'America/Anchorage'='Alaskan Standard Time'
        'America/Mexico_City'='Central Standard Time (Mexico)'; 'America/Sao_Paulo'='E. South America Standard Time'
        'America/Argentina/Buenos_Aires'='Argentina Standard Time'; 'America/Bogota'='SA Pacific Standard Time'
        'Europe/London'='GMT Standard Time'; 'Europe/Dublin'='GMT Standard Time'; 'Europe/Lisbon'='GMT Standard Time'
        'Europe/Berlin'='W. Europe Standard Time'; 'Europe/Amsterdam'='W. Europe Standard Time'; 'Europe/Zurich'='W. Europe Standard Time'
        'Europe/Vienna'='W. Europe Standard Time'; 'Europe/Rome'='W. Europe Standard Time'; 'Europe/Stockholm'='W. Europe Standard Time'
        'Europe/Oslo'='W. Europe Standard Time'; 'Europe/Paris'='Romance Standard Time'; 'Europe/Madrid'='Romance Standard Time'
        'Europe/Brussels'='Romance Standard Time'; 'Europe/Copenhagen'='Romance Standard Time'; 'Europe/Warsaw'='Central European Standard Time'
        'Europe/Prague'='Central Europe Standard Time'; 'Europe/Budapest'='Central Europe Standard Time'; 'Europe/Helsinki'='FLE Standard Time'
        'Europe/Kiev'='FLE Standard Time'; 'Europe/Kyiv'='FLE Standard Time'; 'Europe/Riga'='FLE Standard Time'; 'Europe/Athens'='GTB Standard Time'
        'Europe/Bucharest'='GTB Standard Time'; 'Europe/Istanbul'='Turkey Standard Time'; 'Europe/Moscow'='Russian Standard Time'
        'Asia/Dubai'='Arabian Standard Time'; 'Asia/Tehran'='Iran Standard Time'; 'Asia/Tbilisi'='Georgian Standard Time'
        'Asia/Kolkata'='India Standard Time'; 'Asia/Calcutta'='India Standard Time'; 'Asia/Singapore'='Singapore Standard Time'
        'Asia/Hong_Kong'='China Standard Time'; 'Asia/Shanghai'='China Standard Time'; 'Asia/Tokyo'='Tokyo Standard Time'
        'Asia/Seoul'='Korea Standard Time'; 'Asia/Bangkok'='SE Asia Standard Time'; 'Asia/Jakarta'='SE Asia Standard Time'
        'Australia/Sydney'='AUS Eastern Standard Time'; 'Pacific/Auckland'='New Zealand Standard Time'
        'Africa/Johannesburg'='South Africa Standard Time'; 'Africa/Cairo'='Egypt Standard Time'
    }
    if ($Iana -and $map.ContainsKey($Iana)) { return $map[$Iana] }
    # fallback: any Windows zone whose current UTC offset matches
    if ($OffsetSec -ne $null) {
        try {
            foreach ($z in [TimeZoneInfo]::GetSystemTimeZones()) {
                if ([int]$z.GetUtcOffset([DateTime]::UtcNow).TotalSeconds -eq [int]$OffsetSec) { return $z.Id }
            }
        } catch {}
    }
    return ''
}

function Get-CurrentTzId { try { return [string](& $script:TzUtil /g 2>$null | Select-Object -First 1) } catch { return '' } }

function Apply-WindowsLocation {
    param($g)
    $notes = @()
    $wf = Join-Path $WorkDir 'win_original.txt'
    $origTz = ''; $origGeo = ''
    if (Test-Path $wf) {
        $l = @(Get-Content $wf)
        if ($l.Count -ge 1) { $origTz = [string]$l[0] }
        if ($l.Count -ge 2) { $origGeo = [string]$l[1] }
    } else {
        $origTz = Get-CurrentTzId
        try { if (Get-Command Get-WinHomeLocation -ErrorAction SilentlyContinue) { $origGeo = [string](Get-WinHomeLocation).GeoId } } catch {}
    }
    Set-Content -Path $wf -Value @($origTz, $origGeo, [string]$PID) -Encoding ASCII
    $changed = $false
    $newTz = Get-WinTzId $g.Tz $g.Offset
    if ($newTz -and (Test-IsAdmin)) {
        try { & $script:TzUtil /s $newTz 2>$null | Out-Null } catch {}
        if ((Get-CurrentTzId) -eq $newTz) { $notes += ('Windows time zone ' + $newTz); $changed = $true }
        else { $notes += 'Windows time zone could not be set' }
    } elseif ($newTz) {
        $notes += 'Windows time zone NOT changed - run this file as administrator'
    } else {
        $notes += 'no matching Windows time zone found'
    }
    try {
        $geo = [int](New-Object System.Globalization.RegionInfo $g.Code).GeoId
        if ((Get-Command Set-WinHomeLocation -ErrorAction SilentlyContinue) -and $geo -gt 0) {
            Set-WinHomeLocation -GeoId $geo
            $notes += ('Windows region ' + $g.Code); $changed = $true
        }
    } catch {}
    if (-not $changed) { try { Remove-Item $wf -Force } catch {} }
    $txt = Clean-Ascii ($notes -join ', ') '-'
    if ($changed) { $txt += ' - restored when the browser closes' }
    return $txt
}

function Restore-WindowsLocation {
    param([switch]$Force)
    $wf = Join-Path $WorkDir 'win_original.txt'
    if (-not (Test-Path $wf)) { return }
    $l = @(Get-Content $wf)
    # a newer helper (next proxy) took over: leave the restore to it
    if (-not $Force -and $l.Count -ge 3 -and [string]$l[2] -ne [string]$PID) { return }
    $ok = $true
    if ($l.Count -ge 1 -and $l[0]) {
        if ((Get-CurrentTzId) -ne [string]$l[0]) {
            try { & $script:TzUtil /s ([string]$l[0]) 2>$null | Out-Null } catch {}
            if ((Get-CurrentTzId) -ne [string]$l[0]) { $ok = $false }
        }
    }
    if ($l.Count -ge 2 -and $l[1] -match '^\d+$') {
        try { if (Get-Command Set-WinHomeLocation -ErrorAction SilentlyContinue) { Set-WinHomeLocation -GeoId ([int]$l[1]) } } catch {}
    }
    if ($ok) { try { Remove-Item $wf -Force } catch {} }
}

function Test-ArenaBrowserRunning {
    try {
        $n = @(Get-WmiObject Win32_Process | Where-Object {
            @('chrome.exe','msedge.exe','brave.exe','firefox.exe','opera.exe','vivaldi.exe') -contains $_.Name -and $_.CommandLine -like '*ArenaProxyChrome*'
        }).Count
        return ($n -gt 0)
    } catch { return $false }
}

# ---------------- Saved proxy list (next to the .bat file) ----------------
# One line per proxy:  proxy | ping ms | country | last time it worked
# No duplicates, best ping first, re-sorted on every update.
function Read-SavedMap {
    $map = @{}
    if (-not $SaveFile -or -not (Test-Path $SaveFile)) { return $map }
    foreach ($ln in @(Get-Content $SaveFile)) {
        $t = ([string]$ln).Trim()
        if ($t -notmatch '^(http|socks5)://') { continue }
        $f = $t.Split('|')
        $url = $f[0].Trim().ToLower()
        $ping = 99999
        if ($f.Count -ge 2 -and $f[1].Trim() -match '^\d+$') { $ping = [int]$f[1].Trim() }
        $cc = '-'; if ($f.Count -ge 3 -and $f[2].Trim()) { $cc = $f[2].Trim() }
        $dt = '-'; if ($f.Count -ge 4 -and $f[3].Trim()) { $dt = $f[3].Trim() }
        $map[$url] = New-Object PSObject -Property @{ Url = $url; Ping = $ping; Cc = $cc; Date = $dt }
    }
    return $map
}

function Write-SavedMap($map) {
    $items = @($map.Values | Sort-Object Ping, Url | Select-Object -First 3000)
    $lines = @('# Arena proxy list - saved by Arena-Chrome-Proxy.bat, best ping first',
               '# proxy | ping in ms (99999 = did not work at the last check) | country | last time it worked')
    foreach ($i in $items) { $lines += ($i.Url + '|' + $i.Ping + '|' + $i.Cc + '|' + $i.Date) }
    Set-Content -Path $SaveFile -Value $lines -Encoding ASCII
}

# Good = items with Url/Addr/TcpMs (working now). BadUrls = proxies that failed:
# deleted when $DeleteBad, otherwise kept at the end of the list (ping 99999).
function Update-SavedFile {
    param([array]$Good = @(), [array]$BadUrls = @(), [bool]$DeleteBad = $false)
    if (-not $SaveFile) { return }
    try {
        $map = Read-SavedMap
        $now = Get-Date -Format 'yyyy-MM-dd HH:mm'
        $add = 0; $upd = 0
        foreach ($g in $Good) {
            if (-not $g -or -not $g.Url) { continue }
            $url = ([string]$g.Url).ToLower()
            $cc = '-'
            if ($map.ContainsKey($url)) { $cc = $map[$url].Cc }
            $ip = ([string]$g.Addr).Split(':')[0]
            if ($g.CountryCode) { $cc = [string]$g.CountryCode }
            elseif ($script:GeoCache.ContainsKey($ip) -and $script:GeoCache[$ip].Code) { $cc = $script:GeoCache[$ip].Code }
            $ping = 99998
            try { $ping = [Math]::Max(1, [int][Math]::Round([double]$g.TcpMs)) } catch {}
            if ($map.ContainsKey($url)) { $upd++ } else { $add++ }
            $map[$url] = New-Object PSObject -Property @{ Url = $url; Ping = $ping; Cc = $cc; Date = $now }
        }
        foreach ($u in $BadUrls) {
            $k = ([string]$u).ToLower()
            if (-not $map.ContainsKey($k)) { continue }
            if ($DeleteBad) { $map.Remove($k) } else { $map[$k].Ping = 99999 }
        }
        Write-SavedMap $map
        $script:LastAdded = $add; $script:LastUpdated = $upd
    } catch { Info ('[!] Could not update the saved list: ' + $_) 'Yellow' }
}

# Menu [7]: test the saved proxies first, offer to delete the bad ones.
function Run-Saved {
    Show-DirectCheck
    $map = Read-SavedMap
    $entries = @($map.Values | Sort-Object Ping)
    if ($WantCountry) { $entries = @($entries | Where-Object { $_.Cc -eq $WantCountry }) }
    if ($ExcludeList.Count -gt 0) { $entries = @($entries | Where-Object { $ExcludeList -notcontains $_.Cc }) }
    if ($entries.Count -eq 0) {
        Info '[X] No saved proxies to test yet (a normal search saves the working ones).' 'Yellow'
        exit 3
    }
    Info ('[*] Testing ' + $entries.Count + ' saved proxies (best ping first)...') 'White'
    $cands = @()
    foreach ($e in $entries) {
        if ($e.Url -match '^(http|socks5)://(.+)$') { $cands += (New-Object PSObject -Property @{ Proto = $matches[1]; Addr = $matches[2] }) }
    }
    $alive = @()
    for ($start = 0; $start -lt $cands.Count; $start += 500) {
        $end = [Math]::Min($start + 499, $cands.Count - 1)
        $alive += @(Tcp-Filter @($cands[$start..$end]) 3500)
    }
    Info ('    Reachable: ' + $alive.Count + ' of ' + $cands.Count)
    $resultsByUrl = @{}
    if ($alive.Count -gt 0) {
        Info ('[*] Testing the reachable ones against ' + $SiteHost + ' - 30 at a time...') 'White'
        foreach ($r in @(Test-Batch $alive 30 200 $true)) { $resultsByUrl[$r.Url] = $r }
    }
    $aliveByUrl = @{}
    foreach ($a in $alive) { $aliveByUrl[($a.Proto + '://' + $a.Addr).ToLower()] = $a }
    $goodItems = @(); $badUrls = @()
    foreach ($c in $cands) {
        $u = ($c.Proto + '://' + $c.Addr).ToLower()
        $r = $null
        if ($resultsByUrl.ContainsKey($u)) { $r = $resultsByUrl[$u] }
        if ($aliveByUrl.ContainsKey($u) -and $r -and (Is-Proven $r)) { $goodItems += $aliveByUrl[$u] }
        else { $badUrls += $u }
    }
    Write-Host ''
    Info ('[*] Working: ' + $goodItems.Count + '     Dead or blocked: ' + $badUrls.Count) 'White'
    $del = $false
    if ($badUrls.Count -gt 0) {
        $ans = Read-Host ('Delete the ' + $badUrls.Count + ' bad proxies from the saved list? [Y/n]')
        if ($ans -notmatch '^\s*[nN]') { $del = $true }
    }
    Update-SavedFile -Good $goodItems -BadUrls $badUrls -DeleteBad $del
    if ($del) { Info '    Bad proxies deleted. The saved list is updated and sorted by ping.' 'Green' }
    elseif ($badUrls.Count -gt 0) { Info '    Bad proxies kept at the end of the saved list.' 'DarkYellow' }
    else { Info '    The saved list is updated and sorted by ping.' 'Green' }
    if ($goodItems.Count -eq 0) {
        Info '[X] None of the saved proxies works right now.' 'Red'
        exit 1
    }
    Finish-TopList @($goodItems | Sort-Object TcpMs) $resultsByUrl
}

# Menu [1]: QUICK CONNECT - test the best saved proxies at once, take the best.
function Run-Quick {
    Show-DirectCheck
    $map = Read-SavedMap
    $entries = @($map.Values | Where-Object { $_.Ping -lt 99999 } | Sort-Object Ping)
    if ($WantCountry) { $entries = @($entries | Where-Object { $_.Cc -eq $WantCountry }) }
    $urls = @()
    if (-not $WantCountry -and (Test-Path $CacheFile)) {
        $urls += @(Get-Content $CacheFile | Where-Object { $_ -match '^\s*(http|socks5)://' } | ForEach-Object { $_.Trim().ToLower() } | Select-Object -First 4)
    }
    $urls += @($entries | ForEach-Object { $_.Url })
    $urls = @($urls | Select-Object -Unique | Select-Object -First 24)
    if ($urls.Count -eq 0) { Info '[!] Nothing saved yet.' 'Yellow'; exit 3 }
    Info ('[*] QUICK CONNECT: testing ' + $urls.Count + ' saved proxies at once...') 'White'
    $cands = @()
    foreach ($u in $urls) {
        if ($u -match '^(http|socks5)://(.+)$') { $cands += (New-Object PSObject -Property @{ Proto = $matches[1]; Addr = $matches[2] }) }
    }
    if ($ExcludeList.Count -gt 0 -and $cands.Count -gt 0) {
        Ensure-Geo @($cands | ForEach-Object { $_.Addr.Split(':')[0] })
        $cands = @($cands | Where-Object { $g = $script:GeoCache[$_.Addr.Split(':')[0]]; -not ($g -and ($ExcludeList -contains $g.Code)) })
        if ($cands.Count -eq 0) { Info '[!] All saved proxies are in skipped countries.' 'Yellow'; exit 3 }
    }
    $alive = @(Tcp-Filter $cands 2500)
    Info ('    Reachable: ' + $alive.Count + ' of ' + $cands.Count)
    $res = @()
    if ($alive.Count -gt 0) { $res = @(Test-Batch $alive 24 45 $false) }
    $good = @($res | Where-Object { Is-Proven $_ })
    $goodUrls = @{}
    foreach ($g in $good) { $goodUrls[([string]$g.Url).ToLower()] = $true }
    $bad = @()
    foreach ($c in $cands) {
        $k = ($c.Proto + '://' + $c.Addr).ToLower()
        if (-not $goodUrls.ContainsKey($k)) { $bad += $k }
    }
    # failures are not deleted here: they move to the end of the saved list
    Update-SavedFile -Good $good -BadUrls $bad -DeleteBad $false
    if ($good.Count -eq 0) { Info '[!] No saved proxy works right now.' 'Yellow'; exit 1 }
    $ranked = @($good | Sort-Object Score)
    $pick = $ranked[0]
    $grade = 'FALLBACK'
    if ($pick.RootClean) { $grade = 'ROOT_VERIFIED' }
    if ($Browser -and (Test-Path $Browser)) {
        $first = @($ranked | Select-Object -First ([Math]::Min(4, $ranked.Count)))
        Info ('[*] Checking the best ' + $first.Count + ' in a real browser (' + $SiteHost + ')...') 'White'
        $bv = Verify-InBrowser $first 4 50
        $vOk = @($first | Where-Object { $bv.ContainsKey($_.Url) -and $bv[$_.Url].Ok })
        if ($vOk.Count -gt 0) { $pick = $vOk[0]; $grade = 'BROWSER_VERIFIED' }
        else { Info ('[!] None of the best saved proxies opened ' + $SiteHost + ' in a real browser - using the best one anyway.') 'Yellow' }
    }
    Info ('[*] Connecting through ' + $pick.Url + '   (ping ' + $pick.TcpMs + ' ms, ' + $good.Count + ' saved proxies work)') 'Green'
    Finish-With $pick $good $grade
}

# ---------------- DIAGNOSE (key D after a launch) ----------------
function Diag-Fetch([string]$url, [string]$px) {
    $tmp = Join-Path $WorkDir 'diag_body.tmp'
    $cargs = @('-sL', '-o', $tmp, '-w', '%{http_code}|%{time_total}|%{url_effective}', '--connect-timeout', '7', '--max-time', '18', '--range', '0-65535', '-A', $UA)
    if ($px) { $cargs += @('-x', $px) }
    $cargs += $url
    $out = ''
    try { $out = [string](& $CurlExe @cargs 2>$null) } catch {}
    $f = $out.Split('|')
    $code = '000'; $secs = ''; $eff = ''
    if ($f.Count -ge 2) { $code = $f[0]; $secs = $f[1] }
    if ($f.Count -ge 3) { $eff = $f[2] }
    $body = ''
    try {
        if (Test-Path $tmp) {
            $body = [IO.File]::ReadAllText($tmp)
            if ($body.Length -gt 6000) { $body = $body.Substring(0, 6000) }
        }
    } catch {}
    try { Remove-Item $tmp -Force -ErrorAction SilentlyContinue } catch {}
    $text = 'HTTP ' + $code; $color = 'Yellow'; $kind = 'other'
    if ($code -eq '000') { $text = 'NO ANSWER'; $color = 'Red'; $kind = 'none' }
    elseif ($eff -match 'google\.com/sorry' -or $body -match 'unusual traffic') { $text = 'BLOCKED by Google'; $color = 'Red'; $kind = 'blocked' }
    elseif ($body -match 'Just a moment|Attention Required') { $text = 'BLOCKED (challenge)'; $color = 'Red'; $kind = 'blocked' }
    elseif ($code -eq '403' -or $code -eq '429') { $text = 'BLOCKED (HTTP ' + $code + ')'; $color = 'Red'; $kind = 'blocked' }
    elseif ($code -match '^(200|204|206|30\d)$') {
        $sec = ''
        try { $sec = ([double]::Parse($secs, $Invariant)).ToString('0.0', $Invariant) + 's' } catch {}
        $text = ('OK ' + $sec).Trim(); $color = 'Green'; $kind = 'ok'
    }
    return @{ Text = $text; Color = $color; Kind = $kind }
}

function Run-Diag {
    Write-Host ''
    Info '==================== DIAGNOSIS ====================' 'White'
    Info ('Proxy under test : ' + $Proxy) 'Cyan'
    $g = Get-ExitGeo $Proxy
    if ($g) { Info ('Proxy exits in  : ' + $g.City + ', ' + $g.Country + '  (' + $g.Query + ')') 'Cyan' }
    else { Info 'Proxy exits in  : could not be detected (the proxy may be dead)' 'Yellow' }
    $px = $Proxy -replace '^socks5://', 'socks5h://'
    $rows = @(
        @('Google connectivity', 'https://www.gstatic.com/generate_204'),
        @('YouTube quick check', 'https://www.youtube.com/generate_204'),
        @('YouTube home page', 'https://www.youtube.com/'),
        @('Arena home page', 'https://arena.ai/')
    )
    Write-Host ''
    Write-Host ('  ' + (Fit-Text 'TEST' 22) + (Fit-Text 'WITHOUT PROXY' 22) + 'THROUGH THE PROXY') -ForegroundColor White
    $via = @{}; $direct = @{}
    foreach ($r in $rows) {
        $d = Diag-Fetch $r[1] ''
        $p = Diag-Fetch $r[1] $px
        $direct[$r[0]] = $d; $via[$r[0]] = $p
        Write-Host ('  ' + (Fit-Text $r[0] 22)) -NoNewline
        Write-Host (Fit-Text $d.Text 22) -NoNewline -ForegroundColor $d.Color
        Write-Host $p.Text -ForegroundColor $p.Color
    }
    $brOk = $null; $brReason = ''
    if ($Browser -and (Test-Path $Browser)) {
        Write-Host ''
        Info ('[*] Opening ' + $SiteHost + ' in a hidden browser through this proxy (up to about a minute)...') 'White'
        $item = New-Object PSObject -Property @{ Url = $Proxy }
        $v = Verify-InBrowser @($item) 1 60
        if ($v.ContainsKey($Proxy)) {
            $brOk = [bool]$v[$Proxy].Ok; $brReason = [string]$v[$Proxy].Reason
            if ($brOk) { Info ('    Real browser: OK - ' + $brReason) 'Green' }
            else { Info ('    Real browser: FAILED - ' + $brReason) 'Red' }
        }
    }
    Write-Host ''
    Info 'What this means:' 'White'
    if ($via['Google connectivity'].Kind -ne 'ok') {
        Info '  * This proxy cannot reach normal HTTPS sites at all (dead, or HTTP-only). Press N for the next one.' 'Red'
    } elseif ($via['YouTube home page'].Kind -eq 'blocked' -or $via['YouTube quick check'].Kind -eq 'blocked') {
        Info '  * YouTube / Google blocks this proxy IP (very common for free proxies). Press N for the next one.' 'Red'
    } elseif ($via['Arena home page'].Kind -eq 'blocked') {
        Info '  * Arena (Cloudflare) blocks this proxy IP. Press N for the next one.' 'Red'
    } elseif ($brOk -eq $false) {
        Info '  * The proxy answers simple requests, but a real browser cannot open the page (too slow, drops connections or blocks browsers).' 'Yellow'
        Info '    Press N for the next one.' 'Yellow'
    } elseif ($brOk -eq $true) {
        Info '  * Everything works through this proxy. If the visible browser still shows an error, tell me the exact error text.' 'Green'
    } else {
        Info '  * The proxy answers. If the visible browser still fails, tell me the exact error text shown in the browser.' 'Yellow'
    }
    if ($direct['YouTube quick check'].Kind -eq 'ok') { Info '  * Note: your own connection already reaches YouTube without a proxy.' 'DarkGray' }
    if ($direct['Arena home page'].Kind -eq 'ok') { Info '  * Note: your own connection already reaches Arena without a proxy.' 'DarkGray' }
}

# ---------------- CONNECTION INFO (shown for every proxy before the browser opens) ----------------
function Measure-TcpPing {
    param([string]$Proto, [string]$Addr)
    $best = $null
    for ($i = 0; $i -lt 3; $i++) {
        $o = New-Object PSObject -Property @{ Proto = $Proto; Addr = $Addr }
        $r = @(Tcp-Filter @($o) 2500)
        if ($r.Count -gt 0) {
            $ms = [double]$r[0].TcpMs
            if ($best -eq $null -or $ms -lt $best) { $best = $ms }
        }
    }
    return $best
}

function Get-QualityText([double]$mbit) {
    if ($mbit -ge 8) { return '1080p and higher plays smoothly' }
    if ($mbit -ge 4.5) { return 'up to 1080p' }
    if ($mbit -ge 2.5) { return 'up to 720p' }
    if ($mbit -ge 1.2) { return 'up to 480p' }
    if ($mbit -ge 0.7) { return 'up to 360p' }
    if ($mbit -ge 0.4) { return 'up to 240p (very slow)' }
    return 'too slow for video - web pages only'
}

function Run-Info {
    $isSocks = ($Proxy -match '^socks5')
    $protoName = 'HTTP proxy'; $proto = 'http'
    if ($isSocks) { $protoName = 'SOCKS5 proxy'; $proto = 'socks5' }
    $px = $Proxy -replace '^socks5://', 'socks5h://'
    $addr = $Proxy -replace '^[A-Za-z0-9]+://', ''
    Write-Host ''
    Info '==================== PROXY CONNECTION INFO ====================' 'White'
    Info ('Proxy      : ' + $Proxy + '   (' + $protoName + ')') 'Cyan'

    # does it carry HTTPS traffic at all?
    $net = Diag-Fetch 'https://www.gstatic.com/generate_204' $px
    $alive = $true
    foreach ($st in $Sites) {
        $sr = Diag-Fetch $st.Root $px
        Write-Host ('Opens      : ' + (Fit-Text $st.Name 10)) -NoNewline
        Write-Host $sr.Text -ForegroundColor $sr.Color
        if ($sr.Kind -ne 'ok') { $alive = $false }
    }
    Write-Host ('Internet   : ' + (Fit-Text 'Google' 10)) -NoNewline
    Write-Host $net.Text -ForegroundColor $net.Color

    # where does it exit?
    $g = Get-ExitGeo $Proxy
    $cc = ''; $place = 'unknown'
    if ($g) {
        $cc = [string]$g.Code
        $place = ([string]$g.City + ', ' + [string]$g.Country)
        Info ('Exit IP    : ' + $g.Query) 'Cyan'
        Info ('Location   : ' + $place + '  [' + $cc + ']') 'Cyan'
        if ($g.Isp) { Info ('Provider   : ' + $g.Isp) 'Cyan' }
    } else {
        Info 'Location   : unknown (could not be detected)' 'Yellow'
    }

    # latency to the proxy
    $pm = Measure-TcpPing $proto $addr
    $pmTxt = 'no answer'
    if ($pm -ne $null) {
        $pmTxt = ([int][Math]::Round($pm)).ToString() + ' ms'
        $pc = 'Green'; if ($pm -gt 400) { $pc = 'Red' } elseif ($pm -gt 150) { $pc = 'Yellow' }
        Write-Host 'Ping       : ' -NoNewline; Write-Host $pmTxt -ForegroundColor $pc
    } else {
        Info 'Ping       : no answer' 'Red'
    }

    # download speed (bit rate) through the proxy
    $mbit = $null; $kbs = 0; $ttfb = ''
    if ($alive) {
        Write-Host 'Speed test : measuring the download speed (up to ~15 seconds)...' -ForegroundColor DarkGray
        foreach ($u in @('https://speed.cloudflare.com/__down?bytes=3000000', 'https://proof.ovh.net/files/1Mb.dat')) {
            $o = ''
            try { $o = [string](& $CurlExe -s -o NUL -w '%{speed_download}|%{size_download}|%{time_starttransfer}|%{http_code}' --connect-timeout 6 --max-time 9 -x $px -A $UA $u 2>$null) } catch {}
            $f = $o.Split('|')
            if ($f.Count -ge 4 -and $f[3] -eq '200') {
                try {
                    $bytes = [double]::Parse($f[1], $Invariant)
                    $bps = [double]::Parse($f[0], $Invariant)
                    if ($bytes -gt 50000 -and $bps -gt 0) {
                        $mbit = $bps * 8 / 1000000
                        $kbs = $bps / 1024
                        $ttfb = ([double]::Parse($f[2], $Invariant)).ToString('0.00', $Invariant)
                        break
                    }
                } catch {}
            }
        }
    }
    $speedTxt = 'not measured'
    if ($mbit -ne $null) {
        $speedTxt = $mbit.ToString('0.0', $Invariant) + ' Mbit/s'
        $sc = 'Green'; if ($mbit -lt 1) { $sc = 'Red' } elseif ($mbit -lt 4) { $sc = 'Yellow' }
        $bar = '#' * [Math]::Max(1, [Math]::Min(30, [int][Math]::Ceiling($mbit * 3)))
        Write-Host 'Download   : ' -NoNewline
        Write-Host ($speedTxt + '  (' + ([int]$kbs).ToString() + ' KB/s)  ') -NoNewline -ForegroundColor $sc
        Write-Host $bar -ForegroundColor $sc
        if ($ttfb) { Info ('Response   : first data after ' + $ttfb + ' s') 'Cyan' }
        Info ('Video      : ' + (Get-QualityText $mbit) + '  (YouTube estimate)') $sc
    } elseif ($alive) {
        Info 'Download   : speed test failed (the proxy answers, but bulk downloads are blocked or too slow)' 'Yellow'
    } else {
        Info 'Download   : not tested (the test site does not open through this proxy)' 'DarkGray'
    }

    # one-line summary for the next screen
    try {
        $sumPlace = Clean-Ascii $place 'unknown'
        $line = $sumPlace + '  ping ' + $pmTxt + '  speed ' + $speedTxt
        Set-Content -Path (Join-Path $WorkDir 'proxy_info.txt') -Value $line -Encoding ASCII
    } catch {}

    Write-Host ''
    if (-not $alive) {
        if ($net.Kind -eq 'ok') { Info ('[X] RESULT: this proxy reaches the internet but NOT ' + $SiteHost + ' (filtered or blocked through it) - useless for you.') 'Red' }
        else { Info '[X] RESULT: this proxy did not carry an HTTPS request (it cannot even reach Google). Dead or blocked.' 'Red' }
        exit 1
    }
    if ($cc -and ($ExcludeList -contains $cc)) {
        Info ('[X] RESULT: this proxy is located in ' + $g.Country + ' - the sites are filtered there too, it will not help.') 'Red'
        exit 1
    }
    if ($mbit -ne $null -and $mbit -lt 0.3) { Info '[!] RESULT: it works but is very slow - pages may take a long time to load.' 'Yellow' }
    else { Info '[OK] RESULT: the proxy carries HTTPS traffic.' 'Green' }
    exit 0
}

# The test only means something if the site is BLOCKED on your own connection.
function Show-DirectCheck {
    $code = ''
    try { $code = [string](& $CurlExe -s -o NUL -w '%{http_code}' --connect-timeout 6 --max-time 10 -A $UA $TestUrl 2>$null) } catch {}
    if (@('200', '204') -contains $code) {
        Info ('[!] ' + $SiteName + ' opens even WITHOUT a proxy on this connection (a VPN or another proxy may be on).') 'Yellow'
        Info '    Then a proxy test proves nothing - turn the VPN off while scanning.' 'Yellow'
    } else {
        Info ('[OK] ' + $SiteName + ' is blocked on your own connection, so a proxy that reaches it really bypasses the filter.') 'Green'
    }
}

# ---------------- Main ----------------
if ($Mode -eq 'loc') { Run-LocSpoof; Restore-WindowsLocation; exit 0 }
if ($Mode -eq 'winrestore') {
    if (-not (Test-ArenaBrowserRunning)) {
        Restore-WindowsLocation -Force
        if (-not (Test-Path (Join-Path $WorkDir 'win_original.txt'))) { Write-Host '[Location] Windows time zone / region restored to your original settings.' }
        else { Write-Host '[Location] Could not restore the Windows time zone - run this file as administrator once.' }
    }
    exit 0
}
if ($Mode -eq 'winwatch') {
    $g = Get-ExitGeo $Proxy
    if ($g) {
        [void](Apply-WindowsLocation $g)
        Start-Sleep -Seconds 20
        while (Test-ArenaBrowserRunning) { Start-Sleep -Seconds 3 }
        Restore-WindowsLocation
    }
    exit 0
}
if ($Mode -eq 'ffgeo') { Run-FirefoxGeo }
if ($Mode -eq 'diag') { Run-Diag; exit 0 }
if ($Mode -eq 'info') { Run-Info }
if (-not $ResultFile -or -not $CacheFile) { Write-Host 'Missing -ResultFile / -CacheFile'; exit 2 }
Info ("[*] Target: " + $Target + "   (v6.5: tested on " + $SiteName + " / Quick Connect / Deep Scan / TOP-100 / location changer)")

# Fresh proxy-list sources, best-quality first (republished roughly every hour)
# The FIRST lists are the freshest and already validated by their owners (ProxyScrape,
# VPSLab, Proxifly, IPLocate) - they are read and tested before everything else.
$sources = @(
    @{ Proto = 'socks5'; Url = 'https://raw.githubusercontent.com/proxyscrape/free-proxy-list/main/proxies/protocols/socks5/data.txt' },
    @{ Proto = 'http'; Url = 'https://raw.githubusercontent.com/proxyscrape/free-proxy-list/main/proxies/protocols/http/data.txt' },
    @{ Proto = 'http'; Url = 'https://raw.githubusercontent.com/proxyscrape/free-proxy-list/main/proxies/protocols/https/data.txt' },
    @{ Proto = 'socks5'; Url = 'https://raw.githubusercontent.com/VPSLabCloud/VPSLab-Free-Proxy-List/main/socks5_all.txt' },
    @{ Proto = 'http'; Url = 'https://raw.githubusercontent.com/VPSLabCloud/VPSLab-Free-Proxy-List/main/http_ssl.txt' },
    @{ Proto = 'http'; Url = 'https://raw.githubusercontent.com/VPSLabCloud/VPSLab-Free-Proxy-List/main/http_elite.txt' },
    @{ Proto = 'socks5'; Url = 'https://raw.githubusercontent.com/proxifly/free-proxy-list/main/proxies/protocols/socks5/data.txt' },
    @{ Proto = 'http'; Url = 'https://raw.githubusercontent.com/proxifly/free-proxy-list/main/proxies/protocols/http/data.txt' },
    @{ Proto = 'http'; Url = 'https://raw.githubusercontent.com/proxifly/free-proxy-list/main/proxies/protocols/https/data.txt' },
    @{ Proto = 'socks5'; Url = 'https://raw.githubusercontent.com/iplocate/free-proxy-list/main/protocols/socks5.txt' },
    @{ Proto = 'http'; Url = 'https://raw.githubusercontent.com/iplocate/free-proxy-list/main/protocols/http.txt' },
    @{ Proto = 'http'; Url = 'https://raw.githubusercontent.com/iplocate/free-proxy-list/main/protocols/https.txt' },
    @{ Proto = 'http'; Url = 'https://raw.githubusercontent.com/VPSLabCloud/VPSLab-Free-Proxy-List/main/http_all.txt' },
    @{ Proto = 'socks5'; Url = 'https://raw.githubusercontent.com/monosans/proxy-list/main/proxies/socks5.txt' },
    @{ Proto = 'http'; Url = 'https://raw.githubusercontent.com/monosans/proxy-list/main/proxies/http.txt' },
    @{ Proto = 'http'; Url = 'https://api.proxyscrape.com/v2/?request=displayproxies&protocol=http&timeout=5000&country=all&ssl=all&anonymity=all' },
    @{ Proto = 'socks5'; Url = 'https://api.proxyscrape.com/v2/?request=displayproxies&protocol=socks5&timeout=5000&country=all&ssl=all&anonymity=all' },
    @{ Proto = 'socks5'; Url = 'https://raw.githubusercontent.com/TheSpeedX/SOCKS-List/master/socks5.txt' },
    @{ Proto = 'http'; Url = 'https://raw.githubusercontent.com/TheSpeedX/SOCKS-List/master/http.txt' },
    @{ Proto = 'socks5'; Url = 'https://cdn.jsdelivr.net/gh/monosans/proxy-list@main/proxies/socks5.txt' },
    @{ Proto = 'http'; Url = 'https://cdn.jsdelivr.net/gh/monosans/proxy-list@main/proxies/http.txt' },
    @{ Proto = 'socks5'; Url = 'https://raw.githubusercontent.com/hookzof/socks5_list/master/proxy.txt' },
    @{ Proto = 'http'; Url = 'https://raw.githubusercontent.com/jetkai/proxy-list/main/online-proxies/txt/proxies-http.txt' },
    @{ Proto = 'http'; Url = 'https://raw.githubusercontent.com/jetkai/proxy-list/main/online-proxies/txt/proxies-https.txt' },
    @{ Proto = 'socks5'; Url = 'https://raw.githubusercontent.com/jetkai/proxy-list/main/online-proxies/txt/proxies-socks5.txt' },
    @{ Proto = 'http'; Url = 'https://raw.githubusercontent.com/sunny9577/proxy-scraper/master/generated/http_proxies.txt' },
    @{ Proto = 'http'; Url = 'https://raw.githubusercontent.com/vakhov/fresh-proxy-list/master/http.txt' },
    @{ Proto = 'http'; Url = 'https://raw.githubusercontent.com/zloi-user/hideip.me/main/http.txt' },
    @{ Proto = 'socks5'; Url = 'https://raw.githubusercontent.com/zloi-user/hideip.me/main/socks5.txt' },
    @{ Proto = 'http'; Url = 'https://raw.githubusercontent.com/mmpx12/proxy-list/master/http.txt' },
    @{ Proto = 'http'; Url = 'https://raw.githubusercontent.com/mmpx12/proxy-list/master/https.txt' },
    @{ Proto = 'socks5'; Url = 'https://raw.githubusercontent.com/mmpx12/proxy-list/master/socks5.txt' },
    @{ Proto = 'http'; Url = 'https://raw.githubusercontent.com/roosterkid/openproxylist/main/HTTPS_RAW.txt' },
    @{ Proto = 'socks5'; Url = 'https://raw.githubusercontent.com/ShiftyTR/Proxy-List/master/socks5.txt' },
    @{ Proto = 'http'; Url = 'https://raw.githubusercontent.com/clarketm/proxy-list/master/proxy-list-raw.txt' },
    @{ Proto = 'socks5'; Url = 'https://raw.githubusercontent.com/dpangestuw/Free-Proxy/main/socks5_proxies.txt' },
    @{ Proto = 'http'; Url = 'https://raw.githubusercontent.com/dpangestuw/Free-Proxy/main/http_proxies.txt' },
    @{ Proto = 'socks5'; Url = 'https://raw.githubusercontent.com/r00tee/Proxy-List/main/Socks5.txt' },
    @{ Proto = 'http'; Url = 'https://raw.githubusercontent.com/r00tee/Proxy-List/main/Https.txt' },
    @{ Proto = 'socks5'; Url = 'https://raw.githubusercontent.com/Anonym0usWork1221/Free-Proxies/main/proxy_files/socks5_proxies.txt' },
    @{ Proto = 'http'; Url = 'https://raw.githubusercontent.com/Anonym0usWork1221/Free-Proxies/main/proxy_files/http_proxies.txt' },
    @{ Proto = 'socks5'; Url = 'https://raw.githubusercontent.com/ErcinDedeoglu/proxies/main/proxies/socks5.txt' },
    @{ Proto = 'http'; Url = 'https://raw.githubusercontent.com/ErcinDedeoglu/proxies/main/proxies/http.txt' },
    @{ Proto = 'socks5'; Url = 'https://raw.githubusercontent.com/MuRongPIG/Proxy-Master/main/socks5.txt' },
    @{ Proto = 'http'; Url = 'https://raw.githubusercontent.com/MuRongPIG/Proxy-Master/main/http.txt' }
)


# A country was chosen: its own ready-made lists go FIRST (much faster than scanning everything)
if ($WantCountry) {
    $cl = $WantCountry.ToLower()
    $sources = @(
        @{ Proto = 'auto';   Url = ('https://raw.githubusercontent.com/proxifly/free-proxy-list/main/proxies/countries/' + $WantCountry + '/data.txt') },
        @{ Proto = 'socks5'; Url = ('https://raw.githubusercontent.com/proxyscrape/free-proxy-list/main/proxies/countries/' + $cl + '/socks5/data.txt') },
        @{ Proto = 'http';   Url = ('https://raw.githubusercontent.com/proxyscrape/free-proxy-list/main/proxies/countries/' + $cl + '/http/data.txt') }
    ) + $sources
}

if ($Mode -eq 'saved') { Run-Saved }
if ($Mode -eq 'quick') { Run-Quick }

# TOP-100 mode: build the ping-sorted country list and let the user pick
if ($Mode -eq 'top100' -or $Mode -eq 'deep') {
    Info '[*] Downloading all proxy lists in parallel...'
    Prefetch-Lists $sources ($Mode -eq 'deep')
    Run-Top100 $sources ($Mode -eq 'deep')
}

# 1) Fast mode: re-test previously working proxies first - strictly this time
if ($Mode -eq 'fast' -and -not $WantCountry -and (Test-Path $CacheFile)) {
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
            Info ('[!] Saved proxies are reachable but did NOT pass the strict ' + $SiteName + ' page test.') 'Yellow'
        }
        Info '[*] Searching fresh lists...' 'Yellow'
    }
}

Info '[*] Downloading all proxy lists in parallel...'
Prefetch-Lists $sources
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
    for ($start = 0; $start -lt $all.Count; $start += 500) {
        $end = [Math]::Min($start + 499, $all.Count - 1)
        $chunk = @($all[$start..$end])
        Write-Host ("[*] Quick ping scan: " + ($start + 1) + "-" + ($end + 1) + " of " + $all.Count + "...")
        $allAlive += @(Tcp-Filter $chunk)
    }
    $allAlive = @($allAlive | Sort-Object TcpMs)
    if ($WantCountry -or $ExcludeList.Count -gt 0) {
        $allAlive = @(Filter-ByCountry $allAlive)
        Write-Host ("    After the country filter: " + $allAlive.Count)
    }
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
        Info ('    Reachable, but none passed the STRICT ' + $SiteName + ' page test yet. Keep searching...') 'DarkYellow'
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
