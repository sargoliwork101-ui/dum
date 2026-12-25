@echo off
setlocal EnableExtensions EnableDelayedExpansion
title Arena.ai - Auto Proxy v8.8 (window + V2Ray + Quick Connect + Deep Scan + Location)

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
rem  My-Proxy-v8.8.bat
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
rem  - NEW v8.8 CURRENT SERVER: the main label names the server being connected
rem      to or used now and includes its address; double-click uses the clicked row.
rem  - NEW v8.7 BACK: when the browser window is closed the window offers
rem      an "open the browser" button that brings it back on the same server;
rem      closing this window with no browser open stops the tunnel and puts
rem      the Windows location back at once.
rem  - NEW v8.6 DOES NOT GET DELETED: the window offers once to add this
rem      .bat file, the work folder and xray.exe to the Windows Defender
rem      exclusion list (one Windows confirmation is asked). The Settings
rem      tab has the same button any time and shows whether it is in.
rem  - NEW v8.5 SPEED: a fast server is searched for before connecting (not
rem      the first one that merely works), the fastest few are timed again with
rem      a longer download, and slow saved servers make quick connect look on.
rem  - v8.4 SEARCH SETTINGS: a tab in the window to tick what a search
rem      looks at - V2Ray (which types, which lists), HTTP, SOCKS5.
rem  - v8.3 SAME WINDOW: another server no longer means closing the
rem      browser. The window asks, and on "keep" only the server behind the
rem      open browser window is changed.
rem  - v8.2 REAL PROOF: a server that only delivers the first few KB (a
rem      throttled address) is not counted as working any more, and one that
rem      fails the hidden-browser test is never connected.
rem  - v8.1 LOOK: a round main button (connect / stop / disconnect), a
rem      live speed graph, colored quality labels; the tables, which stayed
rem      hidden in v8.0, are visible again.
rem  - v8.0 WINDOW: everything now has buttons in one window (Persian):
rem      connect buttons, a table of found servers, the saved list, your own
rem      V2Ray links, settings, live traffic and a log. This black window only
rem      starts it and closes. Old text menu: run this file with "menu".
rem  - v7.4 V2RAY FIRST, EVERYWHERE: saved and fresh V2Ray servers are
rem      tested before any HTTP/SOCKS proxy; those are only tested when no V2Ray
rem      works. After every 100 tested servers the new working ones are added to
rem      Arena-Saved-Proxies.txt (next to this file).
rem  - v7.3 LIVE TRAFFIC: after connecting, this window shows the browser's
rem      bit rate through the proxy every second (DOWN / UP / total), so you see
rem      whether data really comes through - also while you browse.
rem  - v7.2 SMART ORDER: a slow server is never thrown away (it often still
rem      works, and on a slow connection every server looks slow). The best ones
rem      get 3 small requests (stability) and a short download (speed, compared
rem      with the others): stable and fast ones are tried first. If only slow
rem      ones are found, a few more are tested before the best one is used.
rem  - v7.0 V2RAY: V2Ray servers (VLESS Reality, Trojan, VMess, Shadowsocks,
rem      Hysteria2 Salamander/Gecko and ECH) from lists made for users in Iran are
rem      tested FIRST, with the official Xray-core engine (downloaded once, about
rem      16 MB, SHA-256 checked). It listens only on 127.0.0.1 and the browser uses
rem      it like a proxy. TLS and REALITY servers can get fragmentation. Classic
rem      HTTP/SOCKS proxies are still
rem      tested afterwards. Your own V2Ray links put in Arena-My-Configs.txt next
rem      to this file are tested before everything else and preferred if they work.
rem  - v6.5: fresher validated proxy lists are tested FIRST (ProxyScrape, VPSLab,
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
rem  (The same is true for free public V2Ray servers: strangers run them.)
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
set "SCANOFF="
set "SCANCLASSIC="
set "WSCAP="
set "BROWSER="
set "DEFASKSEEN="
if exist "%SETFILE%" for /f "usebackq tokens=1,* delims==" %%A in ("%SETFILE%") do (
    if /i "%%A"=="LOCSPOOF" set "LOCSPOOF=%%B"
    if /i "%%A"=="LOCSCOPE" set "LOCSCOPE=%%B"
    if /i "%%A"=="TESTSITE" set "TESTSITE=%%B"
    if /i "%%A"=="EXCL" set "EXCL=%%B"
    if /i "%%A"=="SCANOFF" set "SCANOFF=%%B"
    if /i "%%A"=="SCANCLASSIC" set "SCANCLASSIC=%%B"
    if /i "%%A"=="BROWSER" set "BROWSER=%%B"
    if /i "%%A"=="DEFASKSEEN" set "DEFASKSEEN=%%B"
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

rem ---------------- The window (v8.8) ----------------
rem "My-Proxy-v8.8.bat menu" opens the old text menu instead.
if /i "%~1"=="menu" goto MENU
echo.
echo %KC%[*]%K0% Opening the Arena Proxy window...
set "GUIDIR=%WORKDIR%\gui"
if not exist "%GUIDIR%" mkdir "%GUIDIR%" >nul 2>&1
del /q "%GUIDIR%\*" >nul 2>&1
if exist "%WORKDIR%\gui_ready.flag" del "%WORKDIR%\gui_ready.flag" >nul 2>&1
rem browsers found above, for the window's browser list
set "ARENA_P_CHROME=!P_CHROME!"
set "ARENA_P_EDGE=!P_EDGE!"
set "ARENA_P_BRAVE=!P_BRAVE!"
set "ARENA_P_FIREFOX=!P_FIREFOX!"
set "ARENA_P_OPERA=!P_OPERA!"
set "ARENA_P_OPERAGX=!P_OPERAGX!"
set "ARENA_P_VIVALDI=!P_VIVALDI!"
set "GUIFLAG=%WORKDIR%\gui_ready.flag"
rem started hidden, so no second black window stays behind
set "GUI_ARGS=-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "!PS1FILE!" -Mode gui -WorkDir "!WORKDIR!" -CurlPath "!CURL_EXE!" -SaveFile "!SAVEFILE!" -ForGui -GuiLog "!GUIDIR!\window.log""
rem waits until the window is up; falls back to the menu if it cannot start
"%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -Command "$p = Start-Process -FilePath $env:PS_EXE -ArgumentList $env:GUI_ARGS -WindowStyle Hidden -PassThru; for ($i = 0; $i -lt 240 -and $p -and -not $p.HasExited -and -not (Test-Path $env:GUIFLAG); $i++) { Start-Sleep -Milliseconds 250 }; if ((Test-Path $env:GUIFLAG) -and (@(Get-Content $env:GUIFLAG)[0] -ne 'error')) { exit 0 }; exit 1"
if not errorlevel 1 exit /b 0
echo %KY%[!]%K0% The window did not open - using the text menu instead.
echo     Details, if any: %WORKDIR%\gui_error.txt
timeout /t 4 /nobreak >nul

:MENU
cls
set "LOCTXT=OFF"
if "%LOCSPOOF%"=="1" set "LOCTXT=ON"
set "CCTXT=ANY"
if defined WANTCC set "CCTXT=%WANTCC%"
set "SCTXT=BROWSER"
if /i "%LOCSCOPE%"=="WINDOWS" set "SCTXT=WINDOWS"
set "SAVEDN=0"
for /f %%C in ('findstr /r /c:"^http" /c:"^socks5" /c:"^xray" "%SAVEFILE%" 2^>nul ^| find /c /v ""') do set "SAVEDN=%%C"
echo %KW%============================================================%K0%
echo %KC%      A R E N A . A I     A U T O - P R O X Y     v8.8%K0%
echo %KW%============================================================%K0%
echo  %KD%Browsers found:%K0% %KW%%BCOUNT%%K0%     %KD%Saved proxies:%K0% %KY%%SAVEDN%%K0%
echo  %KD%Site ^(tested AND opened^):%K0% %KY%%TSTXT%%K0%
echo  %KD%Location:%K0% match %KY%%LOCTXT%%K0%  scope %KY%%SCTXT%%K0%  country %KY%%CCTXT%%K0%
echo %KD%------------------------------------------------------------%K0%
echo  %KM%V2Ray%K0% %KD%servers are tested first; HTTP/SOCKS only if no V2Ray works%K0%
echo  %KD%Working ones are saved to Arena-Saved-Proxies.txt every 100 tested%K0%
echo.
echo  %KG%CONNECT NOW%K0%
echo   %KY%[1]%K0% %KW%QUICK CONNECT%K0%  best saved V2Ray server in seconds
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
    echo %KC%[*]%K0% QUICK CONNECT: testing your saved V2Ray servers at the same time...
    echo     Usually 5 to 40 seconds - longer when the saved ones are slow.
)
if /i "%MODE%"=="saved" echo %KC%[*]%K0% Testing your saved proxies, V2Ray first...
if /i "%MODE%"=="deep" (
    echo [*] DEEP SCAN - no limits: reads every list COMPLETELY, pings EVERY proxy,
    echo     then tests ALL reachable ones on %TSTXT%. This can take 20 to 60+ minutes.
    echo     All V2Ray servers are tested first. The HTTP/SOCKS proxies only if no
    echo     V2Ray works - or if you press P when it asks.
    echo     Every 100 tested, the new working ones are saved to your list file,
    echo     so nothing is lost if you stop it. Do not close this window.
    echo     %KY%Press S at any time%K0% to stop and use what was found so far.
)
if /i "%MODE%"=="top100" (
    echo %KC%[*]%K0% SCAN: V2Ray servers first. The HTTP/SOCKS proxy lists only if no
    echo     V2Ray works - or if you press P when it asks. About 1 to 6 minutes.
)
if /i "%MODE%"=="fast" (
    echo %KC%[*]%K0% AUTO PICK: V2Ray first ^(last working, then fresh lists^), then proxies.
)
if /i "%MODE%"=="full" (
    echo %KC%[*]%K0% AUTO PICK ^(fresh^): fresh V2Ray lists first, then proxies.
)
echo.
"%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -File "%PS1FILE%" -Mode "%MODE%" -ResultFile "%RESULT%" -CacheFile "%CACHE%" -Target "%TARGET_URL%" -Browser "%TESTBROWSER%" -WorkDir "%WORKDIR%" -CurlPath "%CURL_EXE%" -WantCountry "%WANTCC%" -SaveFile "%SAVEFILE%" -TestSite "%TESTSITE%" -Exclude "%EXCLIST%" -ScanOff "%SCANOFF%" -ScanClassic "%SCANCLASSIC%"
if /i "%MODE%"=="quick" if errorlevel 1 (
    echo.
    echo %KY%[Quick]%K0% No saved V2Ray server to use - starting a fresh search...
    set "MODE=full"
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
set "SHOWPX=%PROXY%"
if /i "%PROXY:~0,7%"=="xray://" set "SHOWPX=V2Ray server - details above"
echo  A proxy is ready: !SHOWPX!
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
set "SHOWPX=%PROXY%"
if /i "%PROXY:~0,7%"=="xray://" set "SHOWPX=V2Ray engine - Xray"
echo  Starting %BROWSERNAME% with proxy: !SHOWPX!
echo ============================================================
if "%GRADE%"=="BROWSER_VERIFIED" echo  Verification: PASSED - your browser really loaded the page
if "%GRADE%"=="BROWSER_VERIFIED" echo  through this proxy during the test. This is the best result.
if "%GRADE%"=="ROOT_VERIFIED" echo  Verification: STRONG - the real home page was received
if "%GRADE%"=="ROOT_VERIFIED" echo  through this proxy. It should open normally.
if "%GRADE%"=="FALLBACK" echo  Verification: NOT fully passed. If Cloudflare shows a checkbox,
if "%GRADE%"=="FALLBACK" echo  tick it and WAIT 30 seconds. If it loops, answer N below to
if "%GRADE%"=="FALLBACK" echo  switch to the next candidate proxy.
if "%GRADE%"=="UNTESTED" echo  Verification: skipped by you - instant mode.
echo  An OLD Arena window from this file would ignore the new proxy, so it is
echo  closed first. Your normal browser windows are not touched.
echo  - Press Enter      : close the old Arena window if any, then launch
echo  - Type O then Enter: keep it open and launch anyway
set "KILLOLD="
set /p "KILLOLD=Your choice: "
if /i not "!KILLOLD!"=="O" (
    call :KILLARENA
    timeout /t 2 /nobreak >nul
)
rem Single stable proxy on purpose: Cloudflare ties its clearance to your
rem exit IP, so switching proxy mid-session (v1 behavior) caused endless
rem "Just a moment" loops. One stable proxy per launch.

:START_BROWSER
rem ---- the browser talks to a local Xray engine on 127.0.0.1: the V2Ray server,
rem      or a plain tunnel to the HTTP/SOCKS proxy. It counts the traffic for the
rem      live meter. Our own checks use a second port (TPROXY), so they are not
rem      counted ----
set "PSRC=%PROXY%"
if exist "%WORKDIR%\connect.txt" del "%WORKDIR%\connect.txt" >nul 2>&1
if exist "%WORKDIR%\connect_test.txt" del "%WORKDIR%\connect_test.txt" >nul 2>&1
"%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -File "%PS1FILE%" -Mode connect -Proxy "%PSRC%" -ResultFile "%WORKDIR%\connect.txt" -WorkDir "%WORKDIR%" -CurlPath "%CURL_EXE%" -SaveFile "%SAVEFILE%"
set "PROXY="
set "TPROXY="
if exist "%WORKDIR%\connect.txt" for /f "usebackq delims=" %%L in ("%WORKDIR%\connect.txt") do if not defined PROXY set "PROXY=%%L"
if exist "%WORKDIR%\connect_test.txt" for /f "usebackq delims=" %%L in ("%WORKDIR%\connect_test.txt") do if not defined TPROXY set "TPROXY=%%L"
if defined PROXY goto PROXY_READY
set "PROXY=%PSRC%"
rem an HTTP/SOCKS proxy also works without the engine - only the meter is missing
if /i not "%PSRC:~0,7%"=="xray://" goto PROXY_READY
echo.
echo %KR%[X]%K0% This V2Ray server could not be started ^(see above^).
echo     %KY%N%K0% = try the NEXT one now    %KD%Q%K0% = quit
choice /c NQ /n /m "Your choice [N/Q]: "
if errorlevel 2 exit /b 0
goto NEXTPROXY
:PROXY_READY
if not defined TPROXY set "TPROXY=%PROXY%"
rem ---- connection info + "dead on arrival" check for every proxy ----
set "INFOLINE="
if exist "%WORKDIR%\proxy_info.txt" del "%WORKDIR%\proxy_info.txt" >nul 2>&1
"%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -File "%PS1FILE%" -Mode info -Proxy "%TPROXY%" -WorkDir "%WORKDIR%" -CurlPath "%CURL_EXE%" -Exclude "%EXCLIST%" -Source "%PSRC%" -SaveFile "%SAVEFILE%"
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
rem every proxy kind is written: one left over from the last session would still be used
set "FFSOCKS=" & set "FFSOCKSPORT=0" & set "FFWEB=" & set "FFWEBPORT=0"
if /i "%PSCHEME%"=="socks5" (set "FFSOCKS=%PIP%" & set "FFSOCKSPORT=%PPORT%") else (set "FFWEB=%PIP%" & set "FFWEBPORT=%PPORT%")
> "%PROFILE%\user.js" echo user_pref("network.proxy.type", 1);
>> "%PROFILE%\user.js" echo user_pref("network.proxy.no_proxies_on", "localhost, 127.0.0.1");
>> "%PROFILE%\user.js" echo user_pref("network.proxy.socks_remote_dns", true);
>> "%PROFILE%\user.js" echo user_pref("network.proxy.socks5_remote_dns", true);
>> "%PROFILE%\user.js" echo user_pref("network.proxy.socks", "%FFSOCKS%");
>> "%PROFILE%\user.js" echo user_pref("network.proxy.socks_port", %FFSOCKSPORT%);
>> "%PROFILE%\user.js" echo user_pref("network.proxy.socks_version", 5);
>> "%PROFILE%\user.js" echo user_pref("network.proxy.http", "%FFWEB%");
>> "%PROFILE%\user.js" echo user_pref("network.proxy.http_port", %FFWEBPORT%);
>> "%PROFILE%\user.js" echo user_pref("network.proxy.ssl", "%FFWEB%");
>> "%PROFILE%\user.js" echo user_pref("network.proxy.ssl_port", %FFWEBPORT%);
>> "%PROFILE%\user.js" echo user_pref("network.proxy.share_proxy_settings", false);
>> "%PROFILE%\user.js" echo user_pref("network.http.http3.enable", false);
>> "%PROFILE%\user.js" echo user_pref("network.http.http3.enabled", false);
>> "%PROFILE%\user.js" echo user_pref("network.trr.mode", 5);
>> "%PROFILE%\user.js" echo user_pref("media.peerconnection.ice.default_address_only", true);
>> "%PROFILE%\user.js" echo user_pref("media.peerconnection.ice.proxy_only_if_behind_proxy", true);
if "%LOCSPOOF%"=="1" (
    if exist "%LOCSTATUS%" del "%LOCSTATUS%" >nul 2>&1
    echo %KC%[*]%K0% Location changer: reading the proxy location...
    "%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -File "%PS1FILE%" -Mode ffgeo -Proxy "%TPROXY%" -ProfileDir "%PROFILE%" -WorkDir "%WORKDIR%" -CurlPath "%CURL_EXE%" -ResultFile "%LOCSTATUS%"
    call :LOC_SHOW
    if /i "%LOCSCOPE%"=="WINDOWS" (
        start "" /min "%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%PS1FILE%" -Mode winwatch -Proxy "%TPROXY%" -WorkDir "%WORKDIR%" -CurlPath "%CURL_EXE%"
        echo %KM%[Location]%K0% Windows time zone / region will follow the proxy and be restored when Firefox closes.
        echo %KM%[Location]%K0% The time zone needs Run as administrator; the region does not.
    )
)
start "" "%BROWSER%" -profile "%PROFILE%" -no-remote %FFARGS%

:STARTED_ASK
set /a SHOWNUM=%IDX%+1
set "SHOWPX=%PSRC%"
if /i "%PSRC:~0,7%"=="xray://" set "SHOWPX=V2Ray server - see its details above"
echo.
echo ============================================================
echo  NOW CHECK THE %KY%%BROWSERNAME%%K0% WINDOW  ^(candidate %SHOWNUM%: %KC%!SHOWPX!%K0%^)
if defined INFOLINE echo  %KD%Connection:%K0% %KW%%INFOLINE%%K0%
echo ============================================================
echo  Give it up to 30 seconds. If Cloudflare shows a checkbox, tick it
echo  and wait. Did the page OPEN?
echo    %KG%Y%K0% = YES, it works ^(this proxy is remembered first^)
echo    %KR%N%K0% = NO / stuck on Cloudflare - try the NEXT proxy now
echo    %KM%D%K0% = DIAGNOSE this proxy ^(shows exactly which step fails^)
echo    %KD%Q%K0% = Quit this black window, keep %BROWSERNAME% as it is
if not exist "%WORKDIR%\xray_session.stats" goto ASK_PLAIN
echo.
echo  %KW%LIVE TRAFFIC%K0% of %BROWSERNAME% through this proxy ^(DOWN = data arriving^).
echo  Press %KG%Y%K0% / %KR%N%K0% / %KM%D%K0% / %KD%Q%K0% whenever you are ready:
"%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -File "%PS1FILE%" -Mode meter -WorkDir "%WORKDIR%"
set "MRC=%errorlevel%"
if "%MRC%"=="21" goto ANSWER_YES
if "%MRC%"=="22" goto NEXTPROXY
if "%MRC%"=="23" goto DIAG_NOW
if "%MRC%"=="24" exit /b 0
:ASK_PLAIN
choice /c YNQD /n /m "Your answer [Y/N/Q/D]: "
if errorlevel 4 goto DIAG_NOW
if errorlevel 3 exit /b 0
if errorlevel 2 goto NEXTPROXY
:ANSWER_YES
rem User confirmed it works: remember THIS proxy at the top of the cache
"%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -Command "$p=$env:PSRC; $rest=@(); if(Test-Path $env:CACHE){$rest=@(Get-Content $env:CACHE | Where-Object { $_ -and $_ -ne $p })}; Set-Content -Path $env:CACHE -Value (@($p)+$rest) -Encoding ASCII; Set-Content -Path $env:RESULT -Value $p -Encoding ASCII"
echo.
echo %KG%[Saved]%K0% Great - this working proxy is now remembered for next time.
echo  - This %BROWSERNAME% window has its OWN profile: your arena.ai login
echo    in it is saved for the next runs.
echo  - Closing that %BROWSERNAME% window = proxy OFF.
echo.
if not exist "%WORKDIR%\xray_session.stats" goto YES_END
echo  The live traffic stays below while you browse. Press %KY%Q%K0% to close this
echo  black window - %BROWSERNAME% stays open and keeps working.
"%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -File "%PS1FILE%" -Mode meter -Browsing -WorkDir "%WORKDIR%"
exit /b 0
:YES_END
timeout /t 6 /nobreak >nul
exit /b 0

:DIAG_NOW
echo.
"%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -File "%PS1FILE%" -Mode diag -Proxy "%TPROXY%" -Source "%PSRC%" -Browser "%TESTBROWSER%" -WorkDir "%WORKDIR%" -CurlPath "%CURL_EXE%" -TestSite "%TESTSITE%"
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
start "" /min "%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%PS1FILE%" -Mode loc -Scope "%LOCSCOPE%" -Proxy "%TPROXY%" -ProfileDir "%PROFILE%" -WorkDir "%WORKDIR%" -CurlPath "%CURL_EXE%" -ResultFile "%LOCSTATUS%"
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
>> "%SETFILE%" echo SCANOFF=%SCANOFF%
>> "%SETFILE%" echo SCANCLASSIC=%SCANCLASSIC%
>> "%SETFILE%" echo BROWSER=%BROWSER%
>> "%SETFILE%" echo DEFASKSEEN=%DEFASKSEEN%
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
echo      ^(or none matching your country and search settings^).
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
    [string]$Exclude = '',
    [string]$ScanOff = '',
    [string]$ScanClassic = '',
    [string]$Source = '',
    [int]$XrayPid = 0,
    [switch]$Browsing,
    [switch]$ForGui,
    [string]$GuiLog = '',
    [string]$KeepLocal = '',
    [switch]$DefAdd,
    [switch]$NoReload
)
$ScriptPath = $MyInvocation.MyCommand.Path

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

# What a search looks at (the window's search-settings tab). $ScanOff lists what is
# switched off: v2ray http socks5 | vless vmess trojan ss hy2 (V2Ray types) | iran
# big own (the V2Ray lists and your own Arena-My-Configs.txt)
$ScanOffList = @(([string]$ScanOff -split '[,; ]+') | Where-Object { $_ } | ForEach-Object { $_.Trim().ToLower() })
function Test-Scan([string]$what) { return ($ScanOffList -notcontains $what) }
# share links of a switched-off V2Ray type
$ScanSkipRx = @(@('vless', 'vmess', 'trojan', 'ss', 'hy2') | Where-Object { -not (Test-Scan $_) }) -join '|'
if ($ScanSkipRx) { $ScanSkipRx = '^(' + ($ScanSkipRx -replace 'hy2', 'hy2|hysteria2') + ')://' }
$ScanProxies = ((Test-Scan 'http') -or (Test-Scan 'socks5'))

# is a saved or last working server ("scheme://address") of a ticked type?
function Test-ScanUrl([string]$url, [string]$link) {
    if ($url -match '^(http|socks5)://') { return (Test-Scan $matches[1].ToLower()) }
    if ($url -notmatch '^xray://(.+)$') { return $true }
    $id = $matches[1]
    if (-not (Test-Scan 'v2ray')) { return $false }
    if (-not $ScanSkipRx) { return $true }
    if (-not $link) { $it = Get-XrayItem $id; if ($it) { $link = [string]$it.Link } }
    return ($link -notmatch $ScanSkipRx)
}

function Show-ScanNote {
    if ($ScanOffList.Count -eq 0) { return }
    $on = @()
    if (Test-Scan 'v2ray') {
        $types = @(@('vless', 'vmess', 'trojan', 'ss', 'hy2') | Where-Object { Test-Scan $_ })
        $lists = @(@(@('iran', 'Iran lists'), @('big', 'big lists'), @('own', 'your own configs')) | Where-Object { Test-Scan $_[0] } | ForEach-Object { $_[1] })
        $on += ('V2Ray (' + ($types -join ', ') + '; ' + ($lists -join ', ') + ')')
    }
    if (Test-Scan 'http') { $on += 'HTTP' }
    if (Test-Scan 'socks5') { $on += 'SOCKS5' }
    Info ('[*] Search settings: only ' + ($on -join ' + ') + ' is searched.') 'White'
}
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
$script:BrowserTestCap = 12
$script:BrowserFailed = @{}
$script:BrowserPassed = @{}
$script:HeadlessOk = $null   # does the hidden-browser test work on this PC?
$script:Stalled = @{}        # url -> it answered but stopped after a few KB
$StallBytes = 65536          # a page that breaks off before this is throttled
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

# ---------------- Started by the window (-ForGui) ----------------
# Everything printed goes to $GuiLog as "color|text"; "@@name<TAB>values" lines
# are progress events. The window's buttons are small files next to the log.
$script:GuiWriter = $null
$script:GuiStop = $false
$script:GuiListDone = $false
if ($ForGui -and $GuiLog) {
    try {
        $script:GuiWriter = New-Object IO.StreamWriter($GuiLog, $true, (New-Object Text.UTF8Encoding($false)))
        $script:GuiWriter.AutoFlush = $true
    } catch {}
}
function Send-Gui {
    if (-not $script:GuiWriter) { return }
    $parts = @($args | ForEach-Object { ([string]$_) -replace '[\t\r\n]+', ' ' })
    try { $script:GuiWriter.WriteLine('@@' + ($parts -join "`t")) } catch {}
}
if ($script:GuiWriter) {
    $script:GuiPart = ''
    function Write-Host {
        param([Parameter(Position = 0, ValueFromRemainingArguments = $true)]$Object, [switch]$NoNewline, $ForegroundColor, $BackgroundColor)
        $script:GuiPart += [string]$Object
        if ($NoNewline) { return }
        $text = $script:GuiPart; $script:GuiPart = ''
        # the window has its own buttons instead of console keys
        if ($text -match '^\s*\(?press ') { return }
        $text = $text -creplace 'Press N (for the next one|to try another one)', 'Use the Next button' -creplace 'press N (for the next one|to try another one)', 'use the Next button' -creplace 'N in the launcher tries', 'The Next button tries'
        $color = [string]$ForegroundColor
        if ($BackgroundColor) { $color = [string]$BackgroundColor }
        foreach ($line in ($text -split '\r?\n')) { try { $script:GuiWriter.WriteLine($color + '|' + $line) } catch {} }
    }
}
# the window's Stop button ends every following phase, Skip only the current one
function Test-GuiStop {
    if (-not $script:GuiStop) {
        $now = [Environment]::TickCount
        if (($now - $script:LastStopCheck) -ge 0 -and ($now - $script:LastStopCheck) -lt 200) { return $false }
        $script:LastStopCheck = $now
        $file = $GuiLog + '.stop'
        if (-not (Test-Path $file)) { return $false }
        $what = ''
        try { $what = [string](@(Get-Content $file -ErrorAction Stop)[0]) } catch {}
        Remove-Item $file -Force -ErrorAction SilentlyContinue
        if ($what -ne 'skip') { $script:GuiStop = $true }
    }
    $script:StopRequested = $true
    return $true
}
# a server that just passed: shown in the window's table at once
function Send-GuiOk($r) {
    $cc = [string]$r.ExitCc; $country = [string]$r.ExitCountry
    if ($r.Proto -ne 'xray' -and $script:GeoCache) {
        $g = $script:GeoCache[([string]$r.Addr).Split(':')[0]]
        if ($g) { $cc = [string]$g.Code; $country = [string]$g.Country }
    }
    $link = ''
    if ($r.Proto -eq 'xray') { $it = Get-XrayItem ([string]$r.Addr); if ($it) { $link = [string]$it.Link } }
    Send-Gui 'ok' $r.Url $r.TcpMs $cc $country (Get-ShowName $r) $link
}
# the ranked list of a finished search for the window, one server per line
function Write-GuiList([array]$Items, $Pick, [string]$Grade) {
    if (-not $script:GuiWriter) { return }
    $rows = @()
    foreach ($r in $Items) {
        if (-not $r -or -not $r.Url) { continue }
        $url = [string]$r.Url
        $cat = [string]$r.Cat
        if (-not $cat) {
            if ($r.RootChallenge) { $cat = 'BLOCKED' } elseif (Is-Proven $r) { $cat = 'GOOD' } else { $cat = 'USABLE' }
        }
        if ($Pick -and $url -eq [string]$Pick.Url -and $Grade -eq 'BROWSER_VERIFIED') { $cat = 'VERIFIED' }
        $cc = [string]$r.CountryCode; $country = [string]$r.Country
        if (-not $cc) { $cc = [string]$r.ExitCc; if ($r.ExitCountry) { $country = [string]$r.ExitCountry } }
        if (-not $cc -and $r.Proto -ne 'xray' -and $script:GeoCache) {
            $g = $script:GeoCache[([string]$r.Addr).Split(':')[0]]
            if ($g) { $cc = [string]$g.Code; $country = [string]$g.Country }
        }
        $status = [string]$r.Status
        if (-not $status) {
            $k = Get-SpeedKB $r
            if ($null -ne $k -and $k -ge 0) { $status = Format-Speed $k }
            $m = Get-Replies $r
            if ($null -ne $m -and $m -lt 3) { $status = ($status + ' unstable').Trim() }
        }
        $link = ''
        if ($url -like 'xray://*') { $it = Get-XrayItem $url.Substring(7); if ($it) { $link = [string]$it.Link } }
        $fields = @($url, $cat, [string]$r.TcpMs, $cc, $country, (Get-ShowName $r), $status, $link)
        $rows += (@($fields | ForEach-Object { ([string]$_) -replace '[\t\r\n]+', ' ' }) -join "`t")
    }
    try { [IO.File]::WriteAllText($GuiLog + '.list', ($rows -join "`n"), (New-Object Text.UTF8Encoding($false))); $script:GuiListDone = $true } catch {}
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
        if (-not (Test-Scan $p)) { continue }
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
    if ($script:GuiWriter) { return (Test-GuiStop) }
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
    $alive = @()
    foreach ($c in $Candidates) {
        if ($c.Proto -eq 'xray') {
            # V2Ray: ping the real server (Hysteria2 uses UDP: no TCP ping possible)
            $vi = $script:XrayMap[$c.Addr]
            if (-not $vi) { continue }
            if ($vi.Udp) { $alive += New-Object PSObject -Property @{ Proto = $c.Proto; Addr = $c.Addr; TcpMs = 999 }; continue }
            $parts = @($vi.Host, $vi.Port)
        } else { $parts = $c.Addr.Split(':') }
        if (([string]$parts[0]).Contains(':')) { $client = New-Object System.Net.Sockets.TcpClient([System.Net.Sockets.AddressFamily]::InterNetworkV6) }
        else { $client = New-Object System.Net.Sockets.TcpClient }
        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        try { $async = $client.BeginConnect($parts[0], [int]$parts[1], $null, $null) }
        catch { try { $client.Close() } catch {}; continue }
        [void]$pending.Add((New-Object PSObject -Property @{ C = $c; Client = $client; Async = $async; SW = $sw }))
    }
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
    # V2Ray entries: one xray.exe gives each of them its own local SOCKS5 port
    $xids = @($candList | Where-Object { $_.Proto -eq 'xray' } | ForEach-Object { $_.Addr })
    if ($xids.Count -gt 0) { Confirm-XrayPool $xids }
    # Runs inside a runspace-pool thread (much lighter and faster than one
    # PowerShell process per proxy, so many proxies can be tested at once).
    $ctl = [hashtable]::Synchronized(@{ Stop = $false })
    $testScript = {
        param($curl, $px, $fav, $root, $ua, $titleRx, $chalRx, $ctl, $root2, $titleRx2, $chalRx2, $tm, $geo, $stallBytes)
        if ($ctl.Stop) { return 'SKIP' }
        function Check-Root($rootUrl, $tRx, $cRx) {
            $c = '000'; $clean = '0'; $chal = '0'; $unfinished = $false; $stall = '0'
            try {
                $raw = & $curl -sL --range 0-65535 --connect-timeout $tm[0] --max-time $tm[3] -x $px -A $ua -w "`n__CODE__:%{http_code}|%{size_download}|%{url_effective}" $rootUrl 2>$null
                $rc = $LASTEXITCODE
                $unfinished = ($rc -eq 28)
                $body = ($raw -join "`n")
                $got = 0
                $mm = [regex]::Match($body, '__CODE__:(\d{3})\|(\d+)')
                if ($mm.Success) { $c = $mm.Groups[1].Value; $got = [long]$mm.Groups[2].Value }
                # an answer and the first few KB are no proof: a throttled address stops
                # there and the page never appears in the browser
                if ($c -ne '000' -and $got -lt $stallBytes -and @(18, 28, 52, 55, 56, 92) -contains $rc) { $stall = '1' }
                # block / challenge pages are judged on the start of the page + the final URL only
                $head = $body
                if ($head.Length -gt 4000) { $head = $head.Substring(0, 4000) }
                $tail = $body
                if ($tail.Length -gt 400) { $tail = $tail.Substring($tail.Length - 400) }
                if (($c -eq '200' -or $c -eq '206') -and $body -match $tRx) { $clean = '1' }
                if (($head + $tail) -match $cRx -or $c -eq '403' -or $c -eq '429') { $chal = '1' }
                if ($chal -eq '1' -or $stall -eq '1') { $clean = '0' }
            } catch {}
            $slow = '0'; if ($unfinished -and ($c -eq '200' -or $c -eq '206')) { $slow = '1' }
            return @($c, $clean, $chal, $slow, $stall)
        }
        $o1 = & $curl -s -o NUL -w "%{http_code} %{time_total}" --connect-timeout $tm[0] --max-time $tm[1] -x $px -A $ua $fav 2>$null
        $parts = ("$o1" -split ' ')
        $code = $parts[0]
        $t1 = $parts[1]
        $ok204 = '0'; $rootCode = '000'; $rootClean = '0'; $rootChal = '0'; $slow = '0'; $stall = '0'
        if ($ctl.Stop) { return 'SKIP' }
        if (@('200','204','301','302','303','307','308','403') -contains $code) {
            $o2 = & $curl -s -o NUL -w "%{http_code}" --connect-timeout $tm[0] --max-time $tm[2] -x $px 'https://www.gstatic.com/generate_204' 2>$null
            if ("$o2" -eq '204') { $ok204 = '1' }
            $r1 = Check-Root $root $titleRx $chalRx
            $rootCode = $r1[0]; $rootClean = $r1[1]; $rootChal = $r1[2]; $slow = $r1[3]; $stall = $r1[4]
            if ($root2 -and $rootChal -ne '1') {
                # BOTH sites: the proxy must also deliver the second site's real page
                $r2 = Check-Root $root2 $titleRx2 $chalRx2
                if ($r2[2] -eq '1') { $rootChal = '1' }
                if ($r2[3] -eq '1') { $slow = '1' }
                if ($r2[4] -eq '1') { $stall = '1' }
                if ($r2[1] -ne '1') { $rootClean = '0' }
            }
            if ($rootChal -eq '1') { $rootClean = '0' }
        }
        # V2Ray: the exit country can only be asked through the server itself
        $cc = ''; $cn = ''
        if ($geo -eq '1' -and $stall -ne '1' -and ($rootCode -eq '200' -or $rootCode -eq '206')) {
            $gj = [string](& $curl -s --connect-timeout $tm[0] --max-time 10 -x $px 'http://ip-api.com/json/?fields=status,country,countryCode' 2>$null)
            $gm = [regex]::Match($gj, '"countryCode"\s*:\s*"([A-Z]{2})"'); if ($gm.Success) { $cc = $gm.Groups[1].Value }
            $gm = [regex]::Match($gj, '"country"\s*:\s*"([^"|]*)"'); if ($gm.Success) { $cn = $gm.Groups[1].Value }
        }
        return "$code|$t1|$ok204|$rootCode|$rootClean|$rootChal|$cc|$cn|$slow|$stall"
    }
    $nThreads = [Math]::Max(1, [Math]::Min($Threads, $candList.Count))
    $pool = [RunspaceFactory]::CreateRunspacePool(1, $nThreads)
    $pool.Open()
    $pairs = New-Object System.Collections.ArrayList
    $found = New-Object System.Collections.ArrayList
    $stopNow = $false
    foreach ($c in $candList) {
        # seconds: connect, quick URL, Google check, home page
        $tm = @(4, 8, 7, 12); $geo = '0'
        if ($c.Proto -eq 'xray') {
            if (-not $script:XrayPorts.ContainsKey($c.Addr)) { continue }
            $proxyArg = 'socks5h://127.0.0.1:' + $script:XrayPorts[$c.Addr]
            $tm = @(9, 14, 12, 20); $geo = '1'
        } else {
            if ($c.Proto -eq 'socks5') { $scheme = 'socks5h' } else { $scheme = 'http' }
            $proxyArg = $scheme + '://' + $c.Addr
        }
        $ps = [PowerShell]::Create()
        $ps.RunspacePool = $pool
        [void]$ps.AddScript($testScript.ToString()).AddArgument($CurlExe).AddArgument($proxyArg).AddArgument($TestUrl).AddArgument($TestRoot).AddArgument($UA).AddArgument($TitleRx).AddArgument($ChalRx).AddArgument($ctl).AddArgument($Root2).AddArgument($TitleRx2).AddArgument($ChalRx2).AddArgument($tm).AddArgument($geo).AddArgument($StallBytes)
        $async = $ps.BeginInvoke()
        [void]$pairs.Add((New-Object PSObject -Property @{ PS = $ps; Async = $async; C = $c; Done = $false }))
        if ($script:GuiWriter -and ($pairs.Count % 8) -eq 0) {
            # a big batch takes a while to start: show results and obey Stop meanwhile
            foreach ($p in $pairs) { if (-not $p.Done -and $p.Async.IsCompleted) { Receive-Test $p $found } }
            Send-Gui 'prog' @($pairs | Where-Object { $_.Done }).Count
            if (Test-StopKey) { $stopNow = $true; break }
        }
    }
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $lastShown = 0; $lastSent = 0
    while ($sw.Elapsed.TotalSeconds -lt $MaxSeconds) {
        $done = 0
        foreach ($p in $pairs) {
            if ($p.Async.IsCompleted) {
                $done++
                if (-not $p.Done) { Receive-Test $p $found }
            }
        }
        if ($script:GuiWriter -and ($sw.Elapsed.TotalSeconds - $lastSent) -ge 1) { $lastSent = $sw.Elapsed.TotalSeconds; Send-Gui 'prog' $done }
        if ($done -ge $pairs.Count) { break }
        if ($stopNow -or (Test-StopKey)) {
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
    foreach ($pair in $pairs) {
        if ($pair.Done) { continue }
        if ($pair.Async.IsCompleted) { Receive-Test $pair $found }
        else { try { [void]$pair.PS.BeginStop($null, $null) } catch {} }
    }
    try { $pool.Close() } catch {}
    return @($found.ToArray() | Sort-Object Score)
}

# one finished test: keep its result and count it (every 100 the file is saved)
function Receive-Test($pair, $found) {
    $pair.Done = $true
    $out = $null
    try { $out = @($pair.PS.EndInvoke($pair.Async)) } catch {}
    try { $pair.PS.Dispose() } catch {}
    if (-not $out -or $out.Count -eq 0 -or -not $out[0] -or [string]$out[0] -eq 'SKIP') { return }
    $script:LastBatchDone[($pair.C.Proto + '://' + $pair.C.Addr).ToLower()] = $true
    $r = ConvertTo-TestResult $pair.C ([string]$out[0])
    if ($r) { [void]$found.Add($r) }
    if ($r -and $script:GuiWriter -and (Is-Proven $r)) { Send-GuiOk $r }
    Add-Tested $r
}

# the text printed by one test -> result object ($null: no usable answer)
function ConvertTo-TestResult($c, [string]$line) {
    $f = $line.Split('|')
    if ($f.Count -lt 6) { return $null }
    $code = $f[0]
    if (-not (@('200','204','301','302','303','307','308','403') -contains $code)) { return $null }
    # it answers, but a page never gets through: not usable in a browser
    if ($f.Count -ge 10 -and $f[9] -eq '1') { $script:Stalled[($c.Proto + '://' + $c.Addr).ToLower()] = $true; return $null }
    $secs = 99.0
    try { $secs = [double]::Parse($f[1], $Invariant) } catch {}
    if ($c.Proto -eq 'xray' -and $secs -lt 99) {
        $vi = Get-XrayItem ([string]$c.Addr)
        if ($vi -and $vi.Udp) { $c.TcpMs = [Math]::Max(1, [int]($secs * 1000)) }
    }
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
    $tooSlow = ($f.Count -ge 9 -and $f[8] -eq '1')
    if ($tooSlow) { $score += 3.0 }
    $exitCc = ''; $exitCn = ''
    if ($f.Count -ge 8) { $exitCc = $f[6]; $exitCn = $f[7] }
    if ($c.Proto -eq 'xray' -and -not (Test-ExitCountry $exitCc)) { return $null }
    return (New-Object PSObject -Property @{
            ExitCc        = $exitCc
            ExitCountry   = $exitCn
            Proto         = $c.Proto
            Addr          = $c.Addr
            Url           = ($c.Proto + '://' + $c.Addr)
            Code          = $code
            TimeSec       = $secs
            Verified      = $isVerified
            RootCode      = $f[3]
            RootClean     = $rootClean
            RootChallenge = $rootChal
            Score         = $score
            TcpMs         = $c.TcpMs
            TooSlow       = $tooSlow
        })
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
    if ($dom.Length -gt 3000 -and (Test-SitePage $dom $site)) {
        # the full YouTube page is about 1 MB: a few KB of it means it broke off
        if ($site.Name -eq 'YouTube' -and $dom.Length -lt 30000) { return @($false, 'partial page, only the first KBs loaded') }
        return @($true, ('real ' + $site.Name + ' page rendered'))
    }
    return @($false, ('page loaded but the ' + $site.Name + ' page did not render'))
}

# a helper process of the browser can outlive it and still hold the redirected
# output file: read it in shared mode (ReadAllText fails with "in use")
function Read-Shared([string]$path) {
    $fs = New-Object System.IO.FileStream($path, 'Open', 'Read', ([System.IO.FileShare]'ReadWrite, Delete'))
    try { return (New-Object System.IO.StreamReader($fs)).ReadToEnd() } finally { $fs.Close() }
}

# Does the hidden-browser test work on this PC at all? Asked once, with a page
# that needs no network. When it does not, it gives no verdicts, so that good
# servers are not thrown away because of it.
function Test-HeadlessWorks {
    if ($null -ne $script:HeadlessOk) { return $script:HeadlessOk }
    if (-not $Browser -or -not (Test-Path $Browser)) { return $false }
    $id = [Guid]::NewGuid().ToString('N').Substring(0, 8)
    $tp = Join-Path $WorkDir ('TestProfile_' + $id)
    $domFile = Join-Path $WorkDir ('dom_' + $id + '.html')
    $errFile = Join-Path $WorkDir ('dom_' + $id + '.err')
    $ok = $false
    try {
        New-Item -ItemType Directory -Path $tp -Force | Out-Null
        $argsStr = '--headless --disable-gpu --no-first-run --user-data-dir="' + $tp + '" --timeout=10000 --dump-dom "data:text/html,<title>arena-selftest</title>"'
        $proc = Start-Process -FilePath $Browser -ArgumentList $argsStr -PassThru -NoNewWindow -RedirectStandardOutput $domFile -RedirectStandardError $errFile
        if (-not $proc.WaitForExit(30000)) { try { $proc.Kill() } catch {} }
        $ok = ((Read-Shared $domFile) -match 'arena-selftest')
    } catch {}
    Stop-TestBrowser $tp
    Start-Sleep -Milliseconds 400
    Remove-Item $tp, $domFile, $errFile -Recurse -Force -ErrorAction SilentlyContinue
    $script:HeadlessOk = [bool]$ok
    if (-not $ok) { Info '[!] The hidden-browser test does not work on this PC - servers are judged by the page download only.' 'Yellow' }
    return $script:HeadlessOk
}

# $true = the page opened, $false = it did not, $null = the test cannot tell
# (not tested, a Cloudflare challenge that a visible window may pass, or a
# partial page: never preferred over a full one, but not thrown away)
function Get-Verdict($verdicts, [string]$url) {
    if (-not $verdicts.ContainsKey($url)) { return $null }
    if ($verdicts[$url].Ok) { return $true }
    if ([string]$verdicts[$url].Reason -match 'Cloudflare challenge|partial page') { return $null }
    return $false
}

# REAL-BROWSER check: opens the site in a hidden (headless) browser through each
# proxy, 4 at a time. curl can succeed where a browser fails (speed, blocking,
# dropped connections) - this is the truth test. Press S to stop it.
# Returns: url -> @{ Ok = $true/$false; Reason = text }   (only for finished proxies)
function Verify-InBrowser {
    param([array]$Items, [int]$Parallel = 4, [int]$TimeoutSec = 55)
    $verdict = @{}
    if (-not $Browser -or -not (Test-Path $Browser) -or $Items.Count -eq 0) { return $verdict }
    if (-not (Test-HeadlessWorks)) { return $verdict }
    $xids = @($Items | Where-Object { [string]$_.Url -like 'xray://*' } | ForEach-Object { ([string]$_.Url).Substring(7) })
    if ($xids.Count -gt 0) { Confirm-XrayPool $xids }
    $queue = New-Object System.Collections.Queue
    foreach ($it in $Items) { foreach ($site in $Sites) { $queue.Enqueue((New-Object PSObject -Property @{ Item = $it; Site = $site })) } }
    $running = New-Object System.Collections.ArrayList
    $agg = @{}
    $cleanup = New-Object System.Collections.ArrayList
    $prevStop = $script:StopEnabled
    $script:StopEnabled = $true
    $script:StopRequested = $false
    $script:BrowserCheckStopped = $false
    $total = $queue.Count; $finishedN = 0
    $sw = [Diagnostics.Stopwatch]::StartNew(); $lastShown = 0; $lastSent = -1
    while ($queue.Count -gt 0 -or $running.Count -gt 0) {
        if (Test-StopKey) {
            foreach ($j in $running) { try { $j.Proc.Kill() } catch {}; Stop-TestBrowser $j.Tp; [void]$cleanup.Add($j) }
            $running.Clear()
            $script:BrowserCheckStopped = $true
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
            $argsStr = '--headless --disable-gpu --no-first-run --disable-quic --hide-scrollbars --mute-audio --window-size=1280,900 --user-data-dir="' + $tp + '" --proxy-server="' + (Get-BrowserProxy $job.Item) + '" --virtual-time-budget=20000 --timeout=25000 --dump-dom "' + $job.Site.Root + '"'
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
                    try { if (Test-Path $j.Dom) { $dom = Read-Shared $j.Dom } } catch {}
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
        if ($script:GuiWriter -and ($sw.Elapsed.TotalSeconds - $lastSent) -ge 1) {
            $lastSent = $sw.Elapsed.TotalSeconds
            Send-Gui 'browser' $finishedN $total (@($verdict.Values | Where-Object { $_.Ok }).Count)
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
    if (-not (Test-HeadlessWorks)) { return $false }
    Save-Found $false
    $v = Verify-InBrowser @($r) 1 45
    $ok = $false; $reason = 'no result'
    if ($v.ContainsKey($r.Url)) { $ok = [bool]$v[$r.Url].Ok; $reason = [string]$v[$r.Url].Reason }
    if ($ok) { Info ("    [PASS] " + (Get-ShowName $r) + " -> " + $reason) 'Green' }
    else { Write-Host ("    [fail] " + (Get-ShowName $r) + " -> " + $reason) -ForegroundColor DarkYellow }
    return $ok
}

# Try to pick a verified proxy from a pool.
# Order of confidence:
#  1) BROWSER_VERIFIED - the hidden browser really rendered the site
#  2) ROOT_VERIFIED    - the site's real home-page HTML arrived through it and
#     the hidden browser could not tell (a Cloudflare challenge, which a visible
#     window may pass, or the test does not work on this PC).
# A server that FAILED the browser is not used: the next ones are tried, and if
# none opens the page, the search goes on.
function Select-Verified {
    param([array]$Pool)
    if (@($Pool | Where-Object { $_.RootClean -and -not $script:BrowserFailed.ContainsKey($_.Url) -and (Test-Fast $_) }).Count -eq 0) {
        # the newly found ones first: a fast server is not always a quick one to
        # answer, so it must not wait behind older ones
        $un = @($Pool | Where-Object { $_.RootClean -and $null -eq (Get-SpeedKB $_) } | Sort-Object -Property $TimeOrder)
        Measure-Speed @(@(@($un | Where-Object { -not $script:Offered.ContainsKey($_.Url) }) + @($un | Where-Object { $script:Offered.ContainsKey($_.Url) })) | Select-Object -First 16)
        foreach ($r in $un) { $script:Offered[$r.Url] = $true }
    }
    if (Test-KeepLooking $Pool) { return $null }
    Invoke-SpeedRace @(Get-Finalists $Pool)
    $sorted = @($Pool | Sort-Object -Property $Ranking)
    # real page received: those with a measured speed first. Without any, a
    # browser pass is the only other strong proof
    $todo = @(@($sorted | Where-Object { $_.RootClean -and $null -ne (Get-SpeedKB $_) }) +
        @($sorted | Where-Object { $_.RootClean -and $null -eq (Get-SpeedKB $_) }))
    if ($todo.Count -eq 0) { $todo = $sorted }
    $todo = @($todo | Where-Object { -not $script:BrowserFailed.ContainsKey($_.Url) })
    # it passed the browser earlier (while looking for faster) and still leads
    if ($todo.Count -gt 0 -and $script:BrowserPassed.ContainsKey($todo[0].Url)) {
        return New-Object PSObject -Property @{ Pick = $todo[0]; Grade = 'BROWSER_VERIFIED' }
    }

    $unsure = @()
    $queue = $todo
    while ($queue.Count -gt 0 -and $script:BrowserTestsDone -lt $script:BrowserTestCap -and (Test-HeadlessWorks)) {
        $part = @($queue | Select-Object -First ([Math]::Min(3, $script:BrowserTestCap - $script:BrowserTestsDone)))
        # fast ones are not checked together with slow ones (see Run-Quick)
        if (Test-Fast $part[0]) { $part = @($part | Where-Object { Test-Fast $_ }) }
        $queue = @($queue | Where-Object { $part -notcontains $_ })
        $n = $part.Count
        $script:BrowserTestsDone += $n
        Info ('[*] Real-browser test of ' + $n + ' server(s), ' + $script:BrowserTestsDone + '/' + $script:BrowserTestCap + ' (up to ~45s)...')
        Save-Found $false
        $bv = Verify-InBrowser $part $n 45
        $pass = $null
        foreach ($r in $part) {
            $v = Get-Verdict $bv $r.Url
            if ($true -eq $v) {
                Info ('    [PASS] ' + (Get-ShowName $r) + ' -> ' + $bv[$r.Url].Reason) 'Green'
                $script:BrowserPassed[$r.Url] = $true
                if (-not $pass) { $pass = $r }
            } elseif ($false -eq $v) {
                $script:BrowserFailed[$r.Url] = $true
                Info ('    [fail] ' + (Get-ShowName $r) + ' -> ' + $bv[$r.Url].Reason) 'DarkYellow'
            } else { $unsure += $r }
        }
        if ($pass) {
            Measure-Speed @($pass)
            # only a slow one passed (the faster ones failed): look further first
            if (-not (Test-Fast $pass) -and (Test-KeepLooking $Pool)) { return $null }
            return New-Object PSObject -Property @{ Pick = $pass; Grade = 'BROWSER_VERIFIED' }
        }
        if ($script:BrowserCheckStopped) { break }
    }
    # not confirmed by the browser now: one that passed before, else the best one
    # that did not fail it
    $ok = @($todo | Where-Object { $script:BrowserPassed.ContainsKey($_.Url) } | Select-Object -First 1)
    if ($ok.Count -gt 0) { return New-Object PSObject -Property @{ Pick = $ok[0]; Grade = 'BROWSER_VERIFIED' } }
    $left = @(@($unsure) + @($queue))
    if ($left.Count -eq 0 -or -not $left[0].RootClean) { return $null }
    return New-Object PSObject -Property @{ Pick = $left[0]; Grade = 'ROOT_VERIFIED' }
}

function Finish-With {
    param($Pick, [array]$Pool, [string]$Grade)
    $sorted = @($Pool | Sort-Object -Property $Ranking)
    Write-Host ''
    Info '=== Candidate proxies (best first) ===' 'Green'
    if ($script:GuiWriter -and -not $script:GuiListDone) { Write-GuiList $sorted $Pick $Grade }
    $n = 0
    foreach ($r in $sorted) {
        $n++
        if ($n -gt 5) { break }
        if ($r.RootClean) { $rs = 'real-page OK' }
        elseif ($r.RootChallenge) { $rs = 'Cloudflare challenge' }
        else { $rs = 'page unknown' }
        $k = Get-SpeedKB $r
        if ($null -ne $k -and $k -ge 0) { $rs = $rs + ', ' + (Format-Speed $k) }
        $m = Get-Replies $r
        if ($null -ne $m -and $m -lt 3) { $rs = $rs + ', answered ' + $m + ' of 3' }
        Write-Host ("  {0}  {1}s  page: {2} (HTTP {3})" -f (Get-ShowName $r), $r.TimeSec.ToString('0.00', $Invariant), $rs, $r.RootCode)
    }
    if ($Grade -eq 'BROWSER_VERIFIED') { $gtxt = ('PASSED the real-Chrome ' + $SiteHost + ' test') }
    elseif ($Grade -eq 'ROOT_VERIFIED') { $gtxt = ('real ' + $SiteHost + ' home-page HTML received through it') }
    else { $gtxt = 'BEST EFFORT only (not fully verified - see note in launcher)' }
    Info ("[*] Selected: " + (Get-ShowName $Pick)) 'Green'
    Info ("[*] Verification: " + $gtxt) 'Green'
    $k = Get-SpeedKB $Pick
    $m = Get-Replies $Pick
    if ($null -ne $k -and $k -ge 0 -and $k -lt $ComfortKBs) { Info '[!] This one is slow - give pages a little time. N in the launcher tries the next one.' 'Yellow' }
    elseif ($null -ne $m -and $m -lt 3) { Info '[!] This one missed some requests - if pages break, press N for the next one.' 'Yellow' }

    $newLines = @($Pick.Url) + @($sorted | Where-Object { -not $script:BrowserFailed.ContainsKey($_.Url) } | ForEach-Object { $_.Url })
    $oldLines = @()
    if (Test-Path $CacheFile) { $oldLines = @(Get-Content $CacheFile | Where-Object { $_ -match '^\s*(http|socks5|xray)://' } | ForEach-Object { $_.Trim() }) }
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
    $rest = @($sorted | Where-Object { $_.Url -ne $Pick.Url -and -not $script:BrowserFailed.ContainsKey($_.Url) })
    # confirmed pages first, then unsure ones - V2Ray before HTTP/SOCKS in each
    foreach ($part in @(@($rest | Where-Object { $_.RootClean }), @($rest | Where-Object { -not $_.RootClean -and -not $_.RootChallenge }))) {
        $candGroups += @($part | Where-Object { $_.Proto -eq 'xray' })
        $candGroups += @($part | Where-Object { $_.Proto -ne 'xray' })
    }
    $candGroups += @($rest | Where-Object { $_.RootChallenge })
    $candUrls = @(@($candGroups | ForEach-Object { $_.Url }) | Select-Object -Unique | Select-Object -First 8)
    Set-Content -Path (Join-Path $dir1 'candidates.txt') -Value $candUrls -Encoding ASCII
    Save-XrayRegistry @(@($Pick.Url) + $merged + $candUrls)
    Info ("[*] " + $candUrls.Count + " candidate(s) ready - if the site does not open, the launcher can try the next one instantly.")
    # v1 failover files are no longer used (IP must stay stable for Cloudflare)
    try { Remove-Item (Join-Path $dir1 'proxy.pac'), (Join-Path $dir1 'proxy_pac_url.txt') -Force -ErrorAction SilentlyContinue } catch {}
    Update-SavedFile -Good @($Pool | Where-Object { (Is-Proven $_) -and ($_.Tier -eq $null -or $_.Tier -ge 1) -and $_.BrowserOK -ne $false -and -not $script:BrowserFailed.ContainsKey($_.Url) })
    # the pool is handled now (the ones that failed in the browser stay out)
    $inPool = @{}
    foreach ($r in $Pool) { $inPool[[string]$r.Url] = $true }
    $left = @($script:Unsaved.ToArray() | Where-Object { -not $inPool.ContainsKey([string]$_.Url) })
    $script:Unsaved.Clear()
    foreach ($r in $left) { [void]$script:Unsaved.Add($r) }
    Exit-Search 0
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
    $ip = [regex]::Match($ProxyUrl, '(\d{1,3}(?:\.\d{1,3}){3})').Value
    if ($ip -like '127.*') {
        $ip = ''
        $up = Join-Path $WorkDir 'xray_session.upstream'
        if (Test-Path $up) { $ip = [string](@(Get-Content $up)[0]) }
    }
    if ($ip) {
        try {
            $raw = & $CurlExe -s --max-time 10 ('http://ip-api.com/json/' + $ip + '?fields=' + $fields) 2>$null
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
    $nm = [string]$Item.Url
    if ($Item.Proto -eq 'xray') { $nm = (Get-ShowName $Item) -replace '^V2Ray ', 'V2 '
        $vi = Get-XrayItem ([string]$Item.Url).Substring(7)
        if ($vi -and $vi.Udp) { $pingTxt = 'UDP' }
    }
    return ("{0,3}. {1} {2} {3} {4} {5}" -f $Number, (Fit-Text $Item.Cat 9), (Fit-Text $pingTxt 8), (Fit-Text $ct 22), (Fit-Text $nm 38), $Item.Status)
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
    $v2 = @($good | Where-Object { $_.Proto -eq 'xray' }).Count
    Write-Host ('  Working: V2Ray ' + $v2 + '   HTTP ' + $h + '   SOCKS5 ' + $s5 + '   Top countries: ' + ($top -join ', ')) -ForegroundColor White
}

function Pick-FromTopList {
    param([array]$Items, [int]$DefaultNumber, [bool]$Grouped = $false)
    # in the window the user picks from the table after the search
    if ($script:GuiWriter) { return $Items[$DefaultNumber - 1] }
    $pageSize = 20
    $page = [int][Math]::Floor(($DefaultNumber - 1) / $pageSize)
    if ($Grouped) { $page = 0 }
    $titleTxt = 'TOP ' + $Items.Count + ' BY PING'
    if ($Grouped) { $titleTxt = [string]$Items.Count + ' PROXIES BY CATEGORY' }
    elseif (@($Items | Where-Object { $_.Proto -eq 'xray' }).Count -gt 0) { $titleTxt = [string]$Items.Count + ' SERVERS - V2Ray first' }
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
        Write-Host ("{0,3}  {1} {2} {3} {4} {5}" -f 'No.', (Fit-Text 'CLASS' 9), (Fit-Text 'PING' 8), (Fit-Text 'COUNTRY' 22), (Fit-Text 'PROXY' 38), 'STATUS') -ForegroundColor White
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
    # V2Ray servers (Iran lists first) are tested before the classic lists
    $resultsByUrl = @{}
    if ($Deep) { $v2Top = @(Find-V2Ray -Results $resultsByUrl -ListCap 0 -PingCap 0 -TestCap 0 -Batch 60) }
    else { $v2Top = @(Find-V2Ray -Results $resultsByUrl -ListCap 600 -PingCap 600 -TestCap 240 -Batch 30 -Enough 90) }
    $v2Top = @($v2Top | Where-Object { $resultsByUrl.ContainsKey('xray://' + $_.Addr) })
    $v2Ok = @($resultsByUrl.Values | Where-Object { Is-Proven $_ }).Count
    $script:StopRequested = $false
    Write-Host ''
    # HTTP/SOCKS only when no V2Ray server works (or when asked with P, or always
    # when ticked so in the search settings)
    if (-not $ScanProxies) {
        $Sources = @()
        Info '[*] HTTP/SOCKS proxies are switched off in the search settings.' 'Gray'
    } elseif (-not (Test-Scan 'v2ray')) {
        Info '[*] V2Ray is switched off in the search settings: the HTTP/SOCKS proxy lists...' 'White'
    } elseif ($v2Ok -gt 0) {
        $too = ($ScanClassic -eq 'ALWAYS')
        if ($too) { Info ('[*] V2Ray: ' + $v2Ok + ' working servers - testing the HTTP/SOCKS proxies too (ticked in the search settings).') 'Green' }
        else {
            Info ('[*] V2Ray: ' + $v2Ok + ' working servers - the HTTP/SOCKS proxies are not needed.') 'Green'
            $too = Wait-ClassicKey 10
        }
        if (-not $too) { $Sources = @(); Info '    HTTP/SOCKS proxy lists skipped.' 'Gray' }
        elseif (-not $Deep) {
            $script:StopEnabled = $true
            Info '    Press S to stop them and use what was found.' 'Yellow'
        }
    } else {
        Info '[*] No V2Ray server works right now. Now the classic HTTP/SOCKS proxy lists...' 'White'
    }
    if ($script:GuiStop) { $Sources = @() }
    if ($Sources.Count -gt 0) {
        Info '[*] Downloading all proxy lists in parallel...'
        Send-Gui 'lists'
        Prefetch-Lists $Sources $Deep
    }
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
            Send-Gui 'ping' ($end + 1) $all.Count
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
    if ($aliveAll.Count -eq 0 -and $v2Top.Count -eq 0) {
        Write-Host ''
        Info '[X] No reachable proxy found this time.' 'Red'
        Exit-Search 1
    }

    if (-not $Deep -and $v2Ok -gt 0 -and $script:StopRequested) { $aliveAll = @(); Info '    Classic proxy lists skipped.' 'Yellow' }
    $script:StopRequested = $false
    $top = @($aliveAll | Sort-Object TcpMs)
    if ($topN -gt 0) { $top = @($top | Select-Object -First $topN) }
    if ($Deep -and $top.Count -gt 0) { Info '    (press S to skip the ping check)' 'DarkGray' }
    $top = @(Refine-Ping $top)
    $script:StopRequested = $false
    if ($Deep -and $top.Count -gt 0) {
        Info ("[*] DEEP TEST: " + $top.Count + " reachable proxies, tested on " + $SiteHost + " " + $threads + " at a time (this can take a long time)...") 'White'
        Info '    Press S at any time to stop testing and show the results found so far.' 'Yellow'
        $testedSet = @{}
        $roundSize = 1200
        $rounds = [int][Math]::Ceiling($top.Count / $roundSize)
        for ($ri = 0; $ri -lt $rounds; $ri++) {
            $chunk = @($top | Select-Object -Skip ($ri * $roundSize) -First $roundSize)
            Info ("[*] Round " + ($ri + 1) + " of " + $rounds + ": proxies " + (($ri * $roundSize) + 1) + " to " + (($ri * $roundSize) + $chunk.Count) + " of " + $top.Count) 'White'
            Send-Gui 'test' ($ri * $roundSize) $top.Count
            $rr = @(Test-Batch $chunk $threads $maxSec $true)
            foreach ($r in $rr) { $resultsByUrl[$r.Url] = $r }
            foreach ($u in @($script:LastBatchDone.Keys)) { $testedSet[$u] = $true }
            $okTotal = @($resultsByUrl.Values | Where-Object { Is-Proven $_ }).Count
            Info ("    Working so far: " + $okTotal + "   (saved to your list after every 100 tested)") 'Green'
            if ($script:StopRequested) { break }
        }
        if ($script:StopRequested) {
            $top = @($top | Where-Object { $testedSet.ContainsKey(($_.Proto + '://' + $_.Addr).ToLower()) })
            Info ('[!] Stopped by you: ' + $top.Count + ' proxies were tested - showing the results so far.') 'Yellow'
            if ($top.Count -eq 0 -and $v2Top.Count -eq 0) { Info '[X] Stopped before any proxy was tested.' 'Red'; Exit-Search 1 }
        }
    } elseif ($top.Count -gt 0) {
        Info ("[*] Testing the TOP " + $top.Count + " (lowest ping) against " + $SiteHost + " - " + $threads + " at a time...") 'White'
        Send-Gui 'test' 0 $top.Count
        foreach ($r in @(Test-Batch $top $threads $maxSec $true)) { $resultsByUrl[$r.Url] = $r }
        if ($script:GuiStop) { $top = @($top | Where-Object { $script:LastBatchDone.ContainsKey(($_.Proto + '://' + $_.Addr).ToLower()) }) }
    }
    $script:StopEnabled = $false
    $script:StopRequested = $false
    Save-Found $false
    $top = @($v2Top) + @($top)
    Finish-TopList $top $resultsByUrl $Deep
}

# Shared by the search (TOP 100) and the saved-list mode: country lookup,
# ping-sorted list, pick, last browser check.
function Finish-TopList {
    param([array]$top, $resultsByUrl, [bool]$Grouped = $false)
    Info '[*] Looking up countries...'
    Send-Gui 'rank'
    $geoTop = $top
    if ($Grouped) {
        # deep scan: thousands were tested - only look up the working ones
        $geoTop = @($top | Where-Object { $k = $_.Proto + '://' + $_.Addr; $resultsByUrl.ContainsKey($k) -and -not $resultsByUrl[$k].RootChallenge })
    }
    $ips = @($geoTop | Where-Object { $_.Proto -ne 'xray' } | ForEach-Object { $_.Addr.Split(':')[0] })
    Ensure-Geo $ips
    $geo = $script:GeoCache

    $display = @()
    foreach ($pingItem in $top) {
        $url = $pingItem.Proto + '://' + $pingItem.Addr
        $ip = $pingItem.Addr.Split(':')[0]
        $country = 'Unknown'; $ccode = ''
        if ($geo.ContainsKey($ip)) { $country = $geo[$ip].Country; $ccode = $geo[$ip].Code }
        if ($pingItem.Proto -eq 'xray' -and $resultsByUrl.ContainsKey($url) -and $resultsByUrl[$url].ExitCc) {
            $country = $resultsByUrl[$url].ExitCountry; $ccode = $resultsByUrl[$url].ExitCc
        }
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
        } elseif ($script:Stalled.ContainsKey($url.ToLower())) { $status = 'Stalls after a few KB (throttled)' }
        $unfinished = [bool]($r -and $r.TooSlow)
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
            IsSuggested = $suggested; Status = $status; Cat = $cat; CatRank = $catRank; BrowserOK = $null; BrowserNote = ''; TooSlow = $unfinished
        })
    }

    # ---- time a real download on the best working ones ----
    Measure-Speed @($display | Where-Object { $_.CatRank -le 2 } | Sort-Object -Property $TimeOrder | Select-Object -First 16)
    Invoke-SpeedRace @(Get-Finalists @($display | Where-Object { $_.CatRank -le 2 }))
    foreach ($it in $display) {
        $k = Get-SpeedKB $it
        $m = Get-Replies $it
        if ($null -ne $k -and $k -ge 0) { $it.Status = $it.Status + ', ' + (Format-Speed $k) }
        elseif ($it.TooSlow -and $it.CatRank -le 2) { $it.Status = $it.Status + ', slow page' }
        if ($null -ne $m -and $m -lt 3) { $it.Status = $it.Status + ', unstable' }
        # still listed, saved and selectable - a slow or unstable one is just not EXCELLENT
        if ($it.CatRank -eq 1 -and (Get-Health $it) -ge 2) { $it.Cat = 'GOOD'; $it.CatRank = 2 }
    }

    # ---- real-browser check of the best candidates (curl success does not always mean a browser works) ----
    if ($script:GuiStop) {
        Info '    (real-browser check skipped: the search was stopped)' 'DarkGray'
    } elseif ($Browser -and (Test-Path $Browser)) {
        $nCheck = 12; if ($Grouped) { $nCheck = 60 }
        $cands = @($display | Where-Object { $_.CatRank -le 3 } | Sort-Object -Property $ByHealth, $V2First, @{ Expression = { $_.Tier }; Descending = $true }, @{ Expression = { $_.Score }; Descending = $false } | Select-Object -First $nCheck)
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
                        $k = Get-SpeedKB $it
                        if ($null -ne $k -and $k -ge 0) { $it.Status = ('VERIFIED in a browser, ' + (Format-Speed $k)) }
                        $m = Get-Replies $it
                        if ($null -ne $m -and $m -lt 3) { $it.Status = $it.Status + ', unstable' }
                    } else {
                        $it.Cat = 'USABLE'; $it.CatRank = 3
                        $it.Status = ('Browser test failed - ' + $it.BrowserNote)
                        if ($false -eq (Get-Verdict $bv $it.Url)) { $script:BrowserFailed[$it.Url] = $true }
                    }
                }
            }
            $okN = @($display | Where-Object { $_.BrowserOK -eq $true }).Count
            if ($okN -gt 0) { Info ('[*] ' + $okN + ' proxies really opened ' + $SiteHost + ' in a browser - they are marked VERIFIED.') 'Green' }
            elseif (-not $script:BrowserCheckStopped -and $bv.Count -gt 0) {
                Info ('[!] NONE of the ' + $cands.Count + ' best proxies could open ' + $SiteHost + ' in a real browser.') 'Red'
                Info '    Free proxies are often too slow or blocked by these sites. The list below is curl-tested only:' 'Yellow'
                Info '    try another scan later, switch the site with the T key, or use a paid proxy / VPN.' 'Yellow'
            }
        }
    } else {
        Info '    (real-browser check skipped: no Chromium browser was found)' 'DarkGray'
    }

    if ($Grouped) { $display = @($display | Sort-Object -Property CatRank, $V2First, $ByHealth, $SlowFastest, $ByBand, $FastFirst, TcpMs) }
    else {
        $display = @(@($display | Where-Object { $_.Proto -eq 'xray' } | Sort-Object -Property $V2First, CatRank, $ByHealth, $SlowFastest, $ByBand, $FastFirst, TcpMs) +
            @($display | Where-Object { $_.Proto -ne 'xray' } | Sort-Object -Property CatRank, $ByHealth, $SlowFastest, $ByBand, $FastFirst, TcpMs))
    }
    Update-SavedFile -Good @($display | Where-Object { (Is-Proven $_) -and $_.BrowserOK -ne $false })
    if ($SaveFile -and ($script:LastAdded + $script:LastUpdated) -gt 0) {
        Info ('[*] Registered as OK in your saved list: ' + ($script:LastAdded + $script:LastUpdated) + ' proxies (' + $script:LastAdded + ' new) - ' + $SiteHost + ' really opened through them.') 'Green'
    }
    $allDisplay = $display
    if (@($display | Where-Object { $_.Tier -ge 1 }).Count -eq 0) {
        Show-Summary $allDisplay
        Show-StallNote
        Info ('[X] No proxy in this list could open ' + $SiteHost + ' - not offering any of them.') 'Red'
        Exit-Search 1
    }
    if ($Grouped) {
        # deep scan: the list shows the working proxies; the summary counts everything
        $display = @($display | Where-Object { $_.CatRank -le 3 })
        if ($display.Count -eq 0) {
            Show-Summary $allDisplay
            Info '[X] No working proxy was found in this deep scan.' 'Red'
            Exit-Search 1
        }
    }

    # My suggestion: best score among the strongest tier available
    $defaultItem = $null
    $verOnes = @($display | Where-Object { $_.Proto -eq 'xray' -and (Get-OwnServers).ContainsKey([string]$_.Addr) -and $_.Tier -ge 2 -and $_.BrowserOK -ne $false -and (Get-Health $_) -le 1 } | Sort-Object -Property $Ranking | Select-Object -First 1)
    if ($verOnes.Count -eq 0) { $verOnes = @($display | Where-Object { $_.BrowserOK -eq $true } | Sort-Object -Property $Ranking | Select-Object -First 1) }
    if ($verOnes.Count -gt 0) { $defaultItem = $verOnes[0] }
    if (-not $defaultItem) {
        # page quality first among stable ones, then the rest (tier, worst health allowed)
        foreach ($pass in @(@(3, 1), @(2, 1), @(3, 3), @(2, 3), @(1, 3), @(0, 3))) {
            $cand = @($display | Where-Object { $_.Tier -eq $pass[0] -and $_.BrowserOK -ne $false -and (Get-Health $_) -le $pass[1] } | Sort-Object -Property $Ranking | Select-Object -First 1)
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
        $lines += ("No.  " + (Fit-Text 'CLASS' 9) + " " + (Fit-Text 'PING' 8) + " " + (Fit-Text 'COUNTRY' 22) + " " + (Fit-Text 'PROXY' 38) + " STATUS")
        for ($i = 0; $i -lt $display.Count; $i++) { $lines += (Format-TopLine $display[$i] ($i + 1)) }
        Set-Content -Path (Join-Path $WorkDir 'top100.txt') -Value $lines -Encoding UTF8
    } catch {}

    Write-GuiList $display
    Show-Summary $allDisplay
    $pick = Pick-FromTopList $display $defaultNumber $Grouped
    $pickNumber = 0
    for ($i = 0; $i -lt $display.Count; $i++) {
        if ($display[$i].Url -eq $pick.Url) { $pickNumber = $i + 1; break }
    }
    $who = 'You selected'; if ($script:GuiWriter) { $who = 'Best pick:' }
    Info ("[*] " + $who + " #" + $pickNumber + ": " + (Get-ShowName $pick) + "  (" + $pick.Country + ", ping " + $pick.TcpMs + " ms)") 'Green'
    $script:FallbackPool = @($display | Where-Object { $_.Tier -gt 0 })

    $grade = 'FALLBACK'
    if ($pick.BrowserOK -eq $true) { $grade = 'BROWSER_VERIFIED' }
    elseif ($pick.RootClean) { $grade = 'ROOT_VERIFIED' }
    if ($pick.Tier -ge 1 -and $Browser -and (Test-Path $Browser) -and -not $script:GuiWriter) {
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
                # (not in a window that was kept for another server: its pages stay as they are)
                if ($type -eq 'page' -and -not $NoReload -and -not $m.params.waitingForDebugger -and ([string]$ti.url) -match '^https?://') {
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
    $script:SavedReadOk = $true
    if (-not $SaveFile -or -not (Test-Path $SaveFile)) { return $map }
    $rows = @()
    try { $rows = @(Get-Content $SaveFile -ErrorAction Stop) } catch { $script:SavedReadOk = $false }
    foreach ($ln in $rows) {
        $t = ([string]$ln).Trim()
        if ($t -notmatch '^(http|socks5|xray)://') { continue }
        $f = $t.Split('|')
        $url = $f[0].Trim().ToLower()
        $ping = 99999
        if ($f.Count -ge 2 -and $f[1].Trim() -match '^\d+$') { $ping = [int]$f[1].Trim() }
        $cc = '-'; if ($f.Count -ge 3 -and $f[2].Trim()) { $cc = $f[2].Trim() }
        $dt = '-'; if ($f.Count -ge 4 -and $f[3].Trim()) { $dt = $f[3].Trim() }
        $link = ''; if ($f.Count -ge 5) { $link = $f[4].Trim() }
        if ($url.StartsWith('xray:') -and -not $link) { continue }
        $map[$url] = New-Object PSObject -Property @{ Url = $url; Ping = $ping; Cc = $cc; Date = $dt; Link = $link }
    }
    return $map
}

function Write-SavedMap($map) {
    $items = @($map.Values | Sort-Object Ping, Url | Select-Object -First 3000)
    $lines = @('# Arena proxy list - saved by My-Proxy-v8.8.bat, best ping first',
               '# proxy | ping in ms (99999 = did not work at the last check) | country | last time it worked | V2Ray link')
    foreach ($i in $items) {
        $ln = $i.Url + '|' + $i.Ping + '|' + $i.Cc + '|' + $i.Date
        if ($i.Link) { $ln = $ln + '|' + $i.Link }
        $lines += $ln
    }
    # another program (antivirus, editor) may hold the file for a moment
    for ($try = 1; ; $try++) {
        try { Set-Content -Path $SaveFile -Value $lines -Encoding ASCII -ErrorAction Stop; return }
        catch { if ($try -ge 3) { throw }; Start-Sleep -Milliseconds 300 }
    }
}

# Good = items with Url/Addr/TcpMs (working now). BadUrls = proxies that failed:
# deleted when $DeleteBad, otherwise kept at the end of the list (ping 99999).
function Update-SavedFile {
    param([array]$Good = @(), [array]$BadUrls = @(), [bool]$DeleteBad = $false)
    $script:SaveOk = $false
    if (-not $SaveFile) { return }
    try {
        $map = Read-SavedMap
        # never write a list that could not be read: it would lose the entries
        if (-not $script:SavedReadOk) { throw 'the file could not be read' }
        $now = Get-Date -Format 'yyyy-MM-dd HH:mm'
        $add = 0; $upd = 0
        foreach ($g in $Good) {
            if (-not $g -or -not $g.Url) { continue }
            $url = ([string]$g.Url).ToLower()
            $cc = '-'
            if ($map.ContainsKey($url)) { $cc = $map[$url].Cc }
            $ip = ([string]$g.Addr).Split(':')[0]
            if ($g.CountryCode) { $cc = [string]$g.CountryCode }
            elseif ($g.ExitCc) { $cc = [string]$g.ExitCc }
            elseif ($script:GeoCache.ContainsKey($ip) -and $script:GeoCache[$ip].Code) { $cc = $script:GeoCache[$ip].Code }
            $link = ''
            if ($url.StartsWith('xray:')) {
                $vi = Get-XrayItem $url.Substring(7)
                if ($vi) { $link = $vi.Link } elseif ($map.ContainsKey($url)) { $link = $map[$url].Link }
                if (-not $link) { continue }
            }
            $ping = 99998
            try { $ping = [Math]::Max(1, [int][Math]::Round([double]$g.TcpMs)) } catch {}
            if ($map.ContainsKey($url)) { $upd++ } else { $add++ }
            $map[$url] = New-Object PSObject -Property @{ Url = $url; Ping = $ping; Cc = $cc; Date = $now; Link = $link }
        }
        foreach ($u in $BadUrls) {
            $k = ([string]$u).ToLower()
            if (-not $map.ContainsKey($k)) { continue }
            if ($DeleteBad) { $map.Remove($k) } else { $map[$k].Ping = 99999 }
        }
        Write-SavedMap $map
        $script:SaveOk = $true
        $script:LastAdded = $add; $script:LastUpdated = $upd
        if (($add + $upd) -gt 0) { $script:SavedToFile = $true }
    } catch { Info ('[!] Could not update the saved list: ' + $_) 'Yellow' }
}

# ---------------- Save while searching ----------------
# After every 100 tested servers the new working ones are written to the saved
# list file at once: nothing is lost when a long search is stopped or closed.
$SaveEvery = 100
$script:TestedCount = 0
$script:Unsaved = New-Object System.Collections.ArrayList
$script:SavedToFile = $false

function Add-Tested($r) {
    $script:TestedCount++
    if ($r -and (Is-Proven $r)) { [void]$script:Unsaved.Add($r) }
    if (($script:TestedCount % $SaveEvery) -eq 0) { Save-Found $true }
}

# $report: also say when there is nothing new
function Save-Found([bool]$report) {
    if (-not $SaveFile) { return }
    if ($script:Unsaved.Count -eq 0) {
        if ($report) { Info ('    ' + $script:TestedCount + ' tested - no new working one to save.') 'DarkGray' }
        return
    }
    $script:LastAdded = 0; $script:LastUpdated = 0
    Update-SavedFile -Good @($script:Unsaved.ToArray())
    if (-not $script:SaveOk) { return }   # kept: tried again at the next save
    $script:Unsaved.Clear()
    Send-Gui 'autosave' $script:TestedCount $script:LastAdded
    Info ('[+] ' + $script:TestedCount + ' tested - saved to ' + (Split-Path $SaveFile -Leaf) + ': ' + $script:LastAdded + ' new, ' + $script:LastUpdated + ' already in it') 'Green'
}

# saved and last working HTTP/SOCKS proxies, best ping first
function Get-SavedClassic([int]$max) {
    $urls = @()
    if (-not $WantCountry -and $CacheFile -and (Test-Path $CacheFile)) {
        $urls += @(Get-Content $CacheFile | Where-Object { $_ -match '^\s*(http|socks5)://' } | ForEach-Object { $_.Trim().ToLower() })
    }
    $map = Read-SavedMap
    $entries = @($map.Values | Where-Object { $_.Ping -lt 99999 -and $_.Url -notlike 'xray:*' } | Sort-Object Ping)
    if ($WantCountry) { $entries = @($entries | Where-Object { $_.Cc -eq $WantCountry }) }
    if ($ExcludeList.Count -gt 0) { $entries = @($entries | Where-Object { $ExcludeList -notcontains $_.Cc }) }
    $urls += @($entries | ForEach-Object { $_.Url })
    $urls = @($urls | Where-Object { $_ -and (Test-ScanUrl $_ '') } | Select-Object -Unique | Select-Object -First $max)
    $cands = @()
    foreach ($u in $urls) { $c = New-Cand $u; if ($c) { $cands += $c } }
    if ($ExcludeList.Count -gt 0 -and $cands.Count -gt 0) {
        Ensure-Geo @($cands | ForEach-Object { $_.Addr.Split(':')[0] })
        $cands = @($cands | Where-Object { $g = $script:GeoCache[$_.Addr.Split(':')[0]]; -not ($g -and ($ExcludeList -contains $g.Code)) })
    }
    return $cands
}

# a V2Ray server already works: the HTTP/SOCKS lists are tested only on request
function Wait-ClassicKey([int]$seconds) {
    if ($script:GuiWriter) {
        if ($script:GuiStop) { return $false }
        Send-Gui 'waitp' $seconds
        $sw = [Diagnostics.Stopwatch]::StartNew()
        $yes = $false
        while (-not $yes -and $sw.Elapsed.TotalSeconds -lt $seconds) {
            if (Test-Path ($GuiLog + '.classic')) { $yes = $true }
            elseif (Test-GuiStop) { break }
            else { Start-Sleep -Milliseconds 200 }
        }
        $script:StopRequested = $false
        Send-Gui 'waitpend'
        return $yes
    }
    try { while ([Console]::KeyAvailable) { [void][Console]::ReadKey($true) } } catch { return $false }
    Info ('    Press P within ' + $seconds + ' seconds to test the HTTP/SOCKS proxies too - otherwise they are skipped.') 'Yellow'
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($sw.Elapsed.TotalSeconds -lt $seconds) {
        try {
            if ([Console]::KeyAvailable) {
                $key = [Console]::ReadKey($true).Key
                if ($key -eq [ConsoleKey]::P) { return $true }
                if ($key -eq [ConsoleKey]::Enter) { return $false }
            }
        } catch { return $false }
        Start-Sleep -Milliseconds 100
    }
    return $false
}

# Menu [7]: test the saved proxies first, offer to delete the bad ones.
function Run-Saved {
    Show-DirectCheck
    $map = Read-SavedMap
    $entries = @($map.Values | Sort-Object Ping)
    if ($WantCountry) { $entries = @($entries | Where-Object { $_.Cc -eq $WantCountry }) }
    if ($ExcludeList.Count -gt 0) { $entries = @($entries | Where-Object { $ExcludeList -notcontains $_.Cc }) }
    if ($ScanOffList.Count -gt 0) { $entries = @($entries | Where-Object { Test-ScanUrl $_.Url $_.Link }) }
    if ($entries.Count -eq 0) {
        if ($map.Count -gt 0) { Info '[X] No saved server matches the search settings (types and country).' 'Yellow' }
        else { Info '[X] No saved proxies to test yet (a normal search saves the working ones).' 'Yellow' }
        Exit-Search 3
    }
    Info ('[*] Testing ' + $entries.Count + ' saved proxies (V2Ray first, best ping first)...') 'White'
    Send-Gui 'saved' $entries.Count
    $cands = @()
    Import-SavedXray $entries
    foreach ($e in $entries) { $c = New-Cand $e.Url; if ($c) { $cands += $c } }
    $cands = @(@($cands | Where-Object { $_.Proto -eq 'xray' }) + @($cands | Where-Object { $_.Proto -ne 'xray' }))
    $alive = @()
    for ($start = 0; $start -lt $cands.Count; $start += 500) {
        $end = [Math]::Min($start + 499, $cands.Count - 1)
        $alive += @(Tcp-Filter @($cands[$start..$end]) 3500)
        if ($script:StopRequested) { break }
    }
    $pingStopped = $script:StopRequested
    $alive = @(@($alive | Where-Object { $_.Proto -eq 'xray' }) + @($alive | Where-Object { $_.Proto -ne 'xray' }))
    Info ('    Reachable: ' + $alive.Count + ' of ' + $cands.Count)
    $resultsByUrl = @{}
    $tested = @{}
    if ($alive.Count -gt 0) {
        Info ('[*] Testing the reachable ones against ' + $SiteHost + ' - V2Ray first, 30 at a time...') 'White'
        # 100 per group, each with its own time limit
        for ($start = 0; $start -lt $alive.Count; $start += 100) {
            $chunk = @($alive[$start..([Math]::Min($start + 99, $alive.Count - 1))])
            Send-Gui 'test' $start $alive.Count
            foreach ($r in @(Test-Batch $chunk 30 200 $true)) { $resultsByUrl[$r.Url] = $r }
            foreach ($u in @($script:LastBatchDone.Keys)) { $tested[$u] = $true }
            if ($script:StopRequested) { break }
        }
    }
    $aliveByUrl = @{}
    foreach ($a in $alive) { $aliveByUrl[($a.Proto + '://' + $a.Addr).ToLower()] = $a }
    $goodItems = @(); $badUrls = @()
    foreach ($c in $cands) {
        $u = ($c.Proto + '://' + $c.Addr).ToLower()
        $r = $null
        if ($resultsByUrl.ContainsKey($u)) { $r = $resultsByUrl[$u] }
        if ($aliveByUrl.ContainsKey($u) -and $r -and (Is-Proven $r)) { $goodItems += $aliveByUrl[$u] }
        # bad = no ping, or tested and not working (never one that was not tested)
        elseif ((-not $pingStopped -and -not $aliveByUrl.ContainsKey($u)) -or $tested.ContainsKey($u)) { $badUrls += $u }
    }
    Write-Host ''
    Info ('[*] Working: ' + $goodItems.Count + '     Dead or blocked: ' + $badUrls.Count) 'White'
    Show-StallNote
    $del = $false
    if ($badUrls.Count -gt 0 -and $script:GuiWriter) {
        Set-Content -Path ($GuiLog + '.bad') -Value $badUrls -Encoding ASCII
        Send-Gui 'bad' $badUrls.Count
    } elseif ($badUrls.Count -gt 0) {
        $ans = Read-Host ('Delete the ' + $badUrls.Count + ' bad proxies from the saved list? [Y/n]')
        if ($ans -notmatch '^\s*[nN]') { $del = $true }
    }
    Update-SavedFile -Good $goodItems -BadUrls $badUrls -DeleteBad $del
    if ($del) { Info '    Bad proxies deleted. The saved list is updated and sorted by ping.' 'Green' }
    elseif ($badUrls.Count -gt 0) { Info '    Bad proxies kept at the end of the saved list.' 'DarkYellow' }
    else { Info '    The saved list is updated and sorted by ping.' 'Green' }
    if ($goodItems.Count -eq 0) {
        Info '[X] None of the saved proxies works right now.' 'Red'
        Exit-Search 1
    }
    Finish-TopList @($goodItems | Sort-Object TcpMs) $resultsByUrl
}

# Menu [1]: QUICK CONNECT - test the saved V2Ray servers at once, take the best.
# HTTP/SOCKS proxies come only after the fresh V2Ray lists: when this finds
# nothing the launcher runs a fresh search, which keeps that order.
function Run-Quick {
    if (-not (Test-Scan 'v2ray')) { Info '[!] V2Ray is switched off in the search settings.' 'Yellow'; Exit-Search 3 }
    Show-DirectCheck
    $map = Read-SavedMap
    $entries = @($map.Values | Where-Object { $_.Ping -lt 99999 -and $_.Url -like 'xray://*' } | Sort-Object Ping)
    if ($WantCountry) { $entries = @($entries | Where-Object { $_.Cc -eq $WantCountry }) }
    if ($ScanSkipRx) { $entries = @($entries | Where-Object { Test-ScanUrl $_.Url $_.Link }) }
    # the ones timed fast before go first: a fast server is not always one of
    # the quickest to answer
    $memo = Read-SpeedMemo
    $want = Get-WantKBs
    $byMemo = @{ Expression = { $memo[[string]$_.Url] }; Descending = $true }
    $first = @($entries | Where-Object { $memo[[string]$_.Url] -ge $want } | Sort-Object -Property $byMemo | Select-Object -First 10)
    $entries = @(@(@($first) + @($entries | Where-Object { $first -notcontains $_ })) | Select-Object -First 30)
    $urls = @((Get-OwnServers).get_Keys() | Select-Object -First 12 | ForEach-Object { 'xray://' + $_ })
    $urls += @($first | ForEach-Object { $_.Url })
    if (-not $WantCountry -and (Test-Path $CacheFile)) {
        $urls += @(Get-Content $CacheFile | Where-Object { $_ -match '^\s*xray://' } | ForEach-Object { $_.Trim().ToLower() } | Where-Object { Test-ScanUrl $_ '' } | Select-Object -First 8)
    }
    Import-SavedXray $entries
    $urls += @($entries | ForEach-Object { $_.Url })
    $urls = @($urls | Select-Object -Unique | Select-Object -First 30)
    if ($urls.Count -eq 0) { Info '[!] No V2Ray server saved yet.' 'Yellow'; Exit-Search 3 }
    Info ('[*] QUICK CONNECT: testing ' + $urls.Count + ' saved V2Ray servers at once...') 'White'
    Send-Gui 'quick'
    $cands = @()
    foreach ($u in $urls) { $c = New-Cand $u; if ($c) { $cands += $c } }
    $alive = @(Tcp-Filter $cands 2500)
    Info ('    Reachable: ' + $alive.Count + ' of ' + $cands.Count)
    $res = @()
    $script:LastBatchDone = @{}
    Send-Gui 'test' 0 $alive.Count
    if ($alive.Count -gt 0) { $res = @(Test-Batch $alive 30 60 $false) }
    $good = @($res | Where-Object { Is-Proven $_ })
    $goodUrls = @{}
    foreach ($g in $good) { $goodUrls[([string]$g.Url).ToLower()] = $true }
    $up = @{}
    foreach ($a in $alive) { $up[($a.Proto + '://' + $a.Addr).ToLower()] = $true }
    $bad = @()
    foreach ($c in $cands) {
        $k = ($c.Proto + '://' + $c.Addr).ToLower()
        if ($goodUrls.ContainsKey($k) -or ($up.ContainsKey($k) -and -not $script:LastBatchDone.ContainsKey($k))) { continue }
        $bad += $k
    }
    # failures are not deleted here: they move to the end of the saved list
    if ($script:GuiStop) { $bad = @() }
    Update-SavedFile -Good $good -BadUrls $bad -DeleteBad $false
    Show-StallNote
    if ($good.Count -eq 0) { Info '[!] No saved V2Ray server works right now.' 'Yellow'; Exit-Search 1 }
    # the ones that were fast before alone first: they answer the question soonest
    $known = @($good | Where-Object { $memo[[string]$_.Url] -ge $want } | Sort-Object -Property $byMemo | Select-Object -First 3)
    Measure-Speed $known
    $order = @($good | Where-Object { $known -notcontains $_ } | Sort-Object -Property $TimeOrder)
    for ($k = 0; $k -lt $order.Count -and $k -lt 16; $k += 8) {
        if (@($good | Where-Object { Test-Fast $_ }).Count -gt 0) { break }
        Measure-Speed @($order[$k..([Math]::Min($k + 8, $order.Count) - 1)])
    }
    if (@($good | Where-Object { Test-Fast $_ }).Count -eq 0 -and -not $script:GuiStop) {
        # all saved ones are slow right now: look in the V2Ray lists for a faster
        # one. The saved ones stay in - they are used if nothing beats them
        Info '[*] The saved V2Ray servers are slow right now - looking for a faster one...' 'Yellow'
        Send-Gui 'faster'
        $script:FallbackPool += $good
        $script:Deferred = $true
        $script:LookUntil = (Get-Date).AddSeconds($LookSeconds)
        return
    }
    Invoke-SpeedRace @(Get-Finalists $good)
    # checked ones first, the others after them
    $ranked = @(@($good | Where-Object { $null -ne (Get-SpeedKB $_) } | Sort-Object -Property $Ranking) + @($good | Where-Object { $null -eq (Get-SpeedKB $_) } | Sort-Object -Property $Ranking))
    $pick = $ranked[0]
    if ($Browser -and (Test-Path $Browser)) {
        # the best 4, then 4 more: a server that fails here is never used
        $bv = @{}
        $pick = $null
        $queue = @($ranked | Select-Object -First 8)
        while ($queue.Count -gt 0 -and -not $pick) {
            $part = @($queue | Select-Object -First 4)
            # fast ones are not checked together with slow ones, whose pages
            # take long to load and keep the computer busy
            if (Test-Fast $part[0]) { $part = @($part | Where-Object { Test-Fast $_ }) }
            $queue = @($queue | Where-Object { $part -notcontains $_ })
            Info ('[*] Checking ' + $part.Count + ' of the best in a real browser (' + $SiteHost + ')...') 'White'
            $one = Verify-InBrowser $part 4 50
            foreach ($u in @($one.Keys)) { $bv[$u] = $one[$u] }
            $pick = $part | Where-Object { $true -eq (Get-Verdict $bv $_.Url) } | Select-Object -First 1
            if ($script:BrowserCheckStopped) { break }
        }
        $grade = 'BROWSER_VERIFIED'
        if (-not $pick) {
            $grade = ''
            $failed = @($ranked | Where-Object { $false -eq (Get-Verdict $bv $_.Url) })
            foreach ($f in $failed) { $script:BrowserFailed[$f.Url] = $true }
            # the test could not tell (or could not run): the best one that did not fail
            $unsure = @($ranked | Where-Object { $bv.ContainsKey($_.Url) -and $null -eq (Get-Verdict $bv $_.Url) })
            if ($unsure.Count -gt 0) { $pick = $unsure[0] }
            elseif ($bv.Count -eq 0) { $pick = $ranked[0] }
            if (-not $pick) {
                Update-SavedFile -BadUrls @($failed | ForEach-Object { $_.Url })
                Info ('[!] None of the best saved servers opens ' + $SiteHost + ' in a real browser.') 'Yellow'
                Exit-Search 1
            }
        }
    } else { $grade = '' }
    if (-not $grade) { if ($pick.RootClean) { $grade = 'ROOT_VERIFIED' } else { $grade = 'FALLBACK' } }
    Info ('[*] Connecting through ' + (Get-ShowName $pick) + '   (ping ' + $pick.TcpMs + ' ms, ' + $good.Count + ' saved V2Ray servers work)') 'Green'
    Finish-With $pick $good $grade
}

# ---------------- DIAGNOSE (key D after a launch) ----------------
function Diag-Fetch([string]$url, [string]$px) {
    $tmp = Join-Path $WorkDir 'diag_body.tmp'
    $cargs = @('-sL', '-o', $tmp, '-w', '%{http_code}|%{time_total}|%{size_download}|%{url_effective}', '--connect-timeout', '7', '--max-time', '18', '--range', '0-65535', '-A', $UA)
    if ($px) { $cargs += @('-x', $px) }
    $cargs += $url
    $out = ''; $rc = 0
    try { $out = [string](& $CurlExe @cargs 2>$null); $rc = $LASTEXITCODE } catch {}
    $f = $out.Split('|')
    $code = '000'; $secs = ''; $eff = ''; $got = 0
    if ($f.Count -ge 2) { $code = $f[0]; $secs = $f[1] }
    if ($f.Count -ge 3) { try { $got = [long]$f[2] } catch {} }
    if ($f.Count -ge 4) { $eff = $f[3] }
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
        if ($rc -eq 28) { $text = 'SLOW (18s+ to load)'; $color = 'Yellow'; $kind = 'slow' }
        # broke off after a few KB: the browser would show nothing
        if ($got -lt $StallBytes -and @(18, 28, 52, 55, 56, 92) -contains $rc) {
            $text = 'STALLS after ' + [int]($got / 1024) + ' KB'; $color = 'Red'; $kind = 'stall'
        }
    }
    return @{ Text = $text; Color = $color; Kind = $kind }
}

function Run-Diag {
    Write-Host ''
    Info '==================== DIAGNOSIS ====================' 'White'
    $shown = $Proxy
    if ($Source -match '^(http|socks5)://') { $shown = $Source }
    Info ('Proxy under test : ' + $shown) 'Cyan'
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
    $slowSeen = (@($via.Values | Where-Object { $_.Kind -eq 'slow' }).Count -gt 0)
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
    if (@('ok', 'slow') -notcontains $via['Google connectivity'].Kind) {
        Info '  * This proxy cannot reach normal HTTPS sites at all (dead, or HTTP-only). Press N for the next one.' 'Red'
    } elseif (@($via.Values | Where-Object { $_.Kind -eq 'stall' }).Count -gt 0) {
        Info '  * The data stops after the first few KB: this server is throttled on your line. Press N for the next one.' 'Red'
    } elseif ($via['YouTube home page'].Kind -eq 'blocked' -or $via['YouTube quick check'].Kind -eq 'blocked') {
        Info '  * YouTube / Google blocks this proxy IP (very common for free proxies). Press N for the next one.' 'Red'
    } elseif ($via['Arena home page'].Kind -eq 'blocked') {
        Info '  * Arena (Cloudflare) blocks this proxy IP. Press N for the next one.' 'Red'
    } elseif ($brOk -eq $false) {
        Info '  * The proxy answers simple requests, but a real browser cannot open the page (too slow, drops connections or blocks browsers).' 'Yellow'
        Info '    Press N for the next one.' 'Yellow'
    } elseif ($brOk -eq $true) {
        Info '  * Everything works through this proxy. If the visible browser still shows an error, tell me the exact error text.' 'Green'
    } elseif (-not $slowSeen) {
        Info '  * The proxy answers. If the visible browser still fails, tell me the exact error text shown in the browser.' 'Yellow'
    }
    if ($slowSeen) { Info '  * It is slow: pages can take a minute or more. Wait for them, or press N to try another one.' 'Yellow' }
    if ($direct['YouTube quick check'].Kind -eq 'ok') { Info '  * Note: your own connection already reaches YouTube without a proxy.' 'DarkGray' }
    if ($direct['Arena home page'].Kind -eq 'ok') { Info '  * Note: your own connection already reaches Arena without a proxy.' 'DarkGray' }
    $xlog = @(Get-Content (Join-Path $WorkDir 'xray_session.log') -ErrorAction SilentlyContinue | Select-Object -Last 5)
    if ($xlog.Count -gt 0) {
        Write-Host ''
        Info 'Last messages of the V2Ray engine (xray_session.log):' 'White'
        foreach ($l in $xlog) { Write-Host ('  ' + $l) -ForegroundColor DarkGray }
    }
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
    # $Proxy may be our local tunnel: show and ping the real HTTP/SOCKS proxy
    $shown = $Proxy
    if ($Source -match '^(http|socks5)://') { $shown = $Source }
    $addr = $shown -replace '^[A-Za-z0-9]+://', ''
    $v2 = $null
    if ($Source -match '^xray://(.+)$') { $v2 = Get-XrayItem $matches[1] }
    Write-Host ''
    Info '==================== PROXY CONNECTION INFO ====================' 'White'
    if ($v2) { Info ('Proxy      : V2Ray ' + $v2.Label + '   (local ' + ($Proxy -replace '^[A-Za-z0-9]+://', '') + ')') 'Cyan' }
    else { Info ('Proxy      : ' + $shown + '   (' + $protoName + ')') 'Cyan' }

    # does it carry HTTPS traffic at all?
    $net = Diag-Fetch 'https://www.gstatic.com/generate_204' $px
    $alive = $true; $slowPage = $false; $stalled = $false
    foreach ($st in $Sites) {
        $sr = Diag-Fetch $st.Root $px
        Write-Host ('Opens      : ' + (Fit-Text $st.Name 10)) -NoNewline
        Write-Host $sr.Text -ForegroundColor $sr.Color
        if ($sr.Kind -eq 'slow') { $slowPage = $true }
        elseif ($sr.Kind -ne 'ok') { $alive = $false; if ($sr.Kind -eq 'stall') { $stalled = $true } }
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

    # latency to the proxy (V2Ray: to the real server, not to 127.0.0.1)
    $pm = $null
    if (-not $v2) { $pm = Measure-TcpPing $proto $addr }
    elseif (-not $v2.Udp) { $pm = Measure-TcpPing 'xray' $v2.Id }
    $pmTxt = 'no answer'
    if ($v2 -and $v2.Udp) { $pmTxt = 'n/a (UDP)'; Info ('Ping       : ' + $pmTxt) 'Gray' }
    elseif ($pm -ne $null) {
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
            $rc = 0
            try { $o = [string](& $CurlExe -s -o NUL -w '%{speed_download}|%{size_download}|%{time_starttransfer}|%{http_code}' --connect-timeout 6 --max-time 9 -x $px -A $UA $u 2>$null); $rc = $LASTEXITCODE } catch {}
            $f = $o.Split('|')
            if ($f.Count -ge 4 -and $f[3] -eq '200') {
                try {
                    $bytes = [double]::Parse($f[1], $Invariant)
                    $bps = [double]::Parse($f[0], $Invariant)
                    if ($bps -gt 0 -and ($bytes -gt 50000 -or $rc -eq 28)) {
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
        if ($stalled) { Info '[X] RESULT: the page stops after a few KB - this server is throttled on your line, nothing would load.' 'Red' }
        elseif ($net.Kind -eq 'ok') { Info ('[X] RESULT: this proxy reaches the internet but NOT ' + $SiteHost + ' (filtered or blocked through it) - useless for you.') 'Red' }
        else { Info '[X] RESULT: this proxy did not carry an HTTPS request (it cannot even reach Google). Dead or blocked.' 'Red' }
        exit 1
    }
    if ($cc -and ($ExcludeList -contains $cc)) {
        Info ('[X] RESULT: this proxy is located in ' + $g.Country + ' - the sites are filtered there too, it will not help.') 'Red'
        exit 1
    }
    if ($slowPage -or ($mbit -ne $null -and $mbit -lt 0.5)) { Info '[!] RESULT: it works but is slow - pages may take a while to appear.' 'Yellow' }
    elseif ($mbit -eq $null) { Info '[!] RESULT: the page answers but the download test failed - if pages do not load, try the next one.' 'Yellow' }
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
        Send-Gui 'direct'
    } else {
        Info ('[OK] ' + $SiteName + ' is blocked on your own connection, so a proxy that reaches it really bypasses the filter.') 'Green'
    }
}

# ================================================================================
# V2RAY ENGINE (Xray-core). Free V2Ray share links (VLESS Reality, Trojan, VMess,
# Shadowsocks, Hysteria2 Salamander/Gecko and ECH) from lists made for users in Iran are tested BEFORE the
# classic HTTP/SOCKS proxies. The official xray.exe (downloaded once, SHA-256
# checked) listens only on 127.0.0.1 and gives every server its own local SOCKS5
# port, so the same tests and the same browser work for them.
# Public links are untrusted: every setting is rebuilt from a checked whitelist.
# Raw JSON from a link is never copied into the Xray config (it can carry scripts).
# ================================================================================
$XrayVersion = '26.11.9'
# SHA-256 of the official release files (github.com/XTLS/Xray-core)
$XrayZips = @{
    'windows-64'        = '1262522266337b824f07beb8e1375786b437683b3890105469088f8e17e0a69d'
    'windows-32'        = 'a5b6d456688612b678d2d528626d192972c96e645ae4e1e7fbb2566421f60bce'
    'windows-arm64-v8a' = '9fdd48ff890e54ffdc37f92df9037c940fe4d4f914755b70cc644b97e9678a83'
    'win7-64'           = 'df87ef380c58d3e2286b4e49834f4b6a4819a8155ebf9124b4610b0d8148af7e'
    'win7-32'           = '48a8b160a0f45d21bd56aa81d74c2420758fa72abac75b4b6faf45767c5ef48f'
}
$XrayDir = Join-Path $WorkDir 'xray'
$script:XrayExe = ''; $script:XrayFailed = $false
$script:XrayMap = @{}; $script:XrayPorts = @{}; $script:XrayProc = $null
$script:Own = $null
# sort key: your own V2Ray servers, then other V2Ray servers, then classic proxies
function Get-Kind($r) {
    if ($r.Proto -ne 'xray') { return 2 }
    if ((Get-OwnServers).ContainsKey([string]$r.Addr)) { return 0 }
    return 1
}
$V2First = @{ Expression = { Get-Kind $_ } }

# ---------------- Which server is best ----------------
# A slow server is NEVER thrown away: it often still gets the job done, and on a
# slow connection every server looks slow. These checks only decide the ORDER:
#  - stability: 3 small requests - a server that misses them goes down the list
#  - your own V2Ray servers first, then other V2Ray, then classic proxies
#  - speed: a short download; a clearly faster server goes first, and the
#    fastest few are timed once more (longer) before one is chosen
# While nothing fast is found, more servers are tested (for a limited time).
$ComfortKBs = 60            # below this a server is called slow
$FastKBs = 250              # look further until a server is this fast (see Get-WantKBs)
$LookSeconds = 120          # ... but at most this long after the first slow ones
if ($Mode -eq 'quick') { $FastKBs = 150; $LookSeconds = 75 }
$script:SpeedKB = @{}       # url -> KB/s (-1 = could not be measured)
$script:RaceKB = @{}        # url -> KB/s of the second, longer download
$script:Offered = @{}       # url -> it was up for measuring before
$script:Replies = @{}       # url -> small requests answered (of 3)
$script:BestKB = 0          # the fastest one measured on this connection
$script:LineKB = $null      # your own connection without a proxy (-1 = unknown)
$script:LookUntil = $null; $script:ChooseNow = $false
$script:Deferred = $false; $script:NothingLeft = $false

function Get-SpeedKB($r) { if (-not $r) { return $null }; return $script:SpeedKB[[string]$r.Url] }
function Get-Replies($r) { if (-not $r) { return $null }; return $script:Replies[[string]$r.Url] }

# speeds measured before (url|KB/s), so quick connect can try the fast ones first
function Read-SpeedMemo {
    $m = [ordered]@{}
    $f = Join-Path $WorkDir 'speeds.txt'
    try {
        if (Test-Path $f) {
            foreach ($ln in @(Get-Content $f)) { if ($ln -match '^([^|]+)\|(\d+)$') { $m[$matches[1]] = [int]$matches[2] } }
        }
    } catch {}
    return $m
}

function Save-SpeedMemo {
    try {
        $m = Read-SpeedMemo
        foreach ($u in @($script:SpeedKB.Keys)) {
            if ($script:SpeedKB[$u] -lt 0) { continue }
            # the newest go to the end, the oldest fall off
            if ($m.Contains($u)) { $m.Remove($u) }
            $m.Add($u, [int]$script:SpeedKB[$u])
        }
        $lines = @($m.Keys | ForEach-Object { $_ + '|' + $m[$_] } | Select-Object -Last 500)
        Set-Content -Path (Join-Path $WorkDir 'speeds.txt') -Value $lines -Encoding ASCII
    } catch {}
}

function Format-Speed([double]$kb) {
    if ($kb -le 0) { return 'speed test failed' }
    if ($kb -ge 1024) { return (($kb / 1024).ToString('0.0', $Invariant) + ' MB/s') }
    return (([int]$kb).ToString() + ' KB/s')
}

# "code size first-byte-time total-time" from curl -> KB/s
function ConvertTo-KBs([string]$curlOut) {
    $f = $curlOut.Trim().Split(' ')
    if ($f.Count -lt 4) { return -1 }
    try {
        $secs = [Math]::Max(0.2, [double]::Parse($f[3], $Invariant) - [double]::Parse($f[2], $Invariant))
        return [int]([double]::Parse($f[1], $Invariant) / 1024 / $secs)
    } catch { return -1 }
}

# 0 = close to the fastest one (or plenty: 250+ KB/s), 1 = usable,
# 2 = not measured, 3 = much slower than the others (or nothing downloaded)
function Get-SpeedBand($r) {
    $k = Get-SpeedKB $r
    if ($null -eq $k) { if ($r.TooSlow) { return 3 }; return 2 }
    if ($k -gt 0 -and $k -ge [Math]::Min($script:BestKB * 0.5, 250)) { return 0 }
    if ($k -gt 0 -and $k -ge [Math]::Min($script:BestKB * 0.2, 60)) { return 1 }
    return 3
}

# 0 = stable, 1 = missed one request, 2 = much slower than the others,
# 3 = mostly not answering. Lower goes first - nothing is removed.
function Get-Health($r) {
    $n = Get-Replies $r
    if ($null -ne $n -and $n -le 1) { return 3 }
    if ((Get-SpeedBand $r) -eq 3) { return 2 }
    if ($null -ne $n -and $n -eq 2) { return 1 }
    return 0
}

$ByHealth = @{ Expression = { Get-Health $_ } }
$SlowFastest = @{ Expression = { if ((Get-Health $_) -ge 2) { -1 * [int](Get-SpeedKB $_) } else { 0 } } }
$ByBand = @{ Expression = { Get-SpeedBand $_ } }
# among stable servers of one kind a clearly faster one goes first (within about
# 30% they count as equal - then the one that answers quicker)
$FastFirst = @{ Expression = { $k = Get-SpeedKB $_; if ($k -gt 0) { [int][Math]::Floor([Math]::Log($k) / [Math]::Log(1.3)) } else { 0 } }; Descending = $true }
$Ranking = @($ByHealth, $SlowFastest, $V2First, $ByBand, $FastFirst, 'Score')
# which ones to check first: your own, then those whose page finished, V2Ray first
$TimeOrder = @(@{ Expression = { if ($_.Proto -eq 'xray' -and (Get-OwnServers).ContainsKey([string]$_.Addr)) { 0 } elseif ($_.TooSlow) { 2 } else { 1 } } }, $V2First, 'Score')

# the speed worth looking for: $FastKBs, or a quarter of your own line when that
# is slower (three are timed at once: a server as fast as your line shows a third)
function Get-WantKBs {
    if ($null -eq $script:LineKB) { $script:LineKB = Measure-Line }
    if ($script:LineKB -gt 0) { return [Math]::Min($FastKBs, [Math]::Max(20, [int]($script:LineKB / 4))) }
    return $FastKBs
}

# stable and fast enough that looking further is not needed
function Test-Fast($r) {
    $k = Get-SpeedKB $r
    return ($null -ne $k -and $k -gt 0 -and (Get-Health $r) -le 1 -and $k -ge (Get-WantKBs))
}

# the best few of one kind (own V2Ray, V2Ray or classic), stable and measured
function Get-Finalists([array]$Pool) {
    $ok = @($Pool | Where-Object { $_.RootClean -and $null -ne (Get-SpeedKB $_) -and -not $script:BrowserFailed.ContainsKey($_.Url) } | Sort-Object -Property $Ranking)
    if ($ok.Count -eq 0 -or (Get-Health $ok[0]) -gt 1) { return @() }
    $kind = Get-Kind $ok[0]
    $same = @($ok | Where-Object { (Get-Health $_) -le 1 -and (Get-Kind $_) -eq $kind })
    # one far slower than the fastest cannot win: not worth timing again
    $top = 0
    foreach ($r in $same) { if ((Get-SpeedKB $r) -gt $top) { $top = Get-SpeedKB $r } }
    return @($same | Where-Object { (Get-SpeedKB $_) -ge $top / 4 } | Select-Object -First 4)
}

# The finalists once more, one at a time (so they do not share your line) and
# with a longer download: the choice then rests on real speed, not on a burst.
function Invoke-SpeedRace([array]$Items) {
    if ($Items.Count -lt 2 -or $script:GuiStop -or $script:StopRequested) { return }
    $todo = @($Items | Where-Object { -not $script:RaceKB.ContainsKey([string]$_.Url) })
    if ($todo.Count -eq 0) { return }
    Send-Gui 'speed'
    $xids = @($todo | Where-Object { [string]$_.Url -like 'xray://*' } | ForEach-Object { ([string]$_.Url).Substring(7) })
    if ($xids.Count -gt 0) { Confirm-XrayPool $xids }
    Info ('[*] Timing the fastest ' + $Items.Count + ' once more, one at a time...') 'White'
    foreach ($it in $todo) {
        if (Test-StopKey) { break }
        $url = [string]$it.Url
        if ($url -like 'xray://*') {
            $id = $url.Substring(7)
            if (-not $script:XrayPorts.ContainsKey($id)) { continue }
            $px = 'socks5h://127.0.0.1:' + $script:XrayPorts[$id]
        } else { $px = $url -replace '^socks5://', 'socks5h://' }
        $o = [string](& $CurlExe -s -o NUL -w '%{http_code} %{size_download} %{time_starttransfer} %{time_total}' --connect-timeout 6 --max-time 7 -x $px -A $UA 'https://speed.cloudflare.com/__down?bytes=2000000' 2>$null)
        # no answer from the speed site: the first measurement stays
        if ($o -notmatch '^200 ') { continue }
        $kb = ConvertTo-KBs $o
        if ($kb -lt 0) { continue }
        $script:RaceKB[$url] = $kb
        $script:SpeedKB[$url] = $kb
        if ($kb -gt $script:BestKB) { $script:BestKB = $kb }
        $col = 'Green'; if ($kb -lt $ComfortKBs) { $col = 'DarkYellow' }
        Write-Host ('    ' + (Get-ShowName $it) + '  ->  ' + (Format-Speed $kb)) -ForegroundColor $col
    }
    Save-SpeedMemo
}

# stability + speed of each proxy, three at a time (results are kept)
function Measure-Speed([array]$Items) {
    $todo = @($Items | Where-Object { $_ -and -not $script:SpeedKB.ContainsKey([string]$_.Url) })
    if ($todo.Count -eq 0 -or $script:GuiStop) { return }
    Send-Gui 'speed'
    $xids = @($todo | Where-Object { [string]$_.Url -like 'xray://*' } | ForEach-Object { ([string]$_.Url).Substring(7) })
    if ($xids.Count -gt 0) { Confirm-XrayPool $xids }
    Info ('[*] Checking stability and speed of the best ' + $todo.Count + '...') 'White'
    $job = {
        param($curl, $px, $ua)
        $replies = 0
        for ($i = 0; $i -lt 3; $i++) {
            $c = [string](& $curl -s -o NUL -w "%{http_code}" --connect-timeout 5 --max-time 6 -x $px -A $ua 'https://www.gstatic.com/generate_204' 2>$null)
            if ($c -eq '204') { $replies++ }
        }
        # two download sites, then the first one again: a single miss is often a fluke
        foreach ($u in @('https://speed.cloudflare.com/__down?bytes=400000', 'https://proof.ovh.net/files/1Mb.dat', 'https://speed.cloudflare.com/__down?bytes=400000')) {
            $o = [string](& $curl -s -o NUL -w "%{http_code} %{size_download} %{time_starttransfer} %{time_total}" --connect-timeout 6 --max-time 8 -x $px -A $ua $u 2>$null)
            $rc = $LASTEXITCODE
            $f = $o.Split(' ')
            if ($f.Count -lt 4) { continue }
            if ($f[0] -eq '200' -and (($rc -eq 28 -and [double]$f[1] -gt 0) -or [double]$f[1] -ge 100000)) { return ('' + $replies + '|' + $o) }
        }
        # nothing could be downloaded: 0 KB/s, never ahead of a measured server
        return ('' + $replies + '|200 0 0 8')
    }
    $pool = [RunspaceFactory]::CreateRunspacePool(1, 3)
    $pool.Open()
    $runs = @()
    foreach ($it in $todo) {
        $url = [string]$it.Url
        if ($url -like 'xray://*') {
            $id = $url.Substring(7)
            if (-not $script:XrayPorts.ContainsKey($id)) { continue }
            $px = 'socks5h://127.0.0.1:' + $script:XrayPorts[$id]
        } else { $px = $url -replace '^socks5://', 'socks5h://' }
        $ps = [PowerShell]::Create()
        $ps.RunspacePool = $pool
        [void]$ps.AddScript($job.ToString()).AddArgument($CurlExe).AddArgument($px).AddArgument($UA)
        $runs += New-Object PSObject -Property @{ PS = $ps; Async = $ps.BeginInvoke(); Item = $it }
    }
    foreach ($run in $runs) {
        $out = ''
        try { $out = [string](@($run.PS.EndInvoke($run.Async)) | Select-Object -First 1) } catch {}
        try { $run.PS.Dispose() } catch {}
        $part = $out.Split('|')
        $n = $null
        if ($part[0] -match '^[0-3]$') { $n = [int]$part[0] }
        $kb = -1
        if ($part.Count -ge 2) { $kb = ConvertTo-KBs $part[1] }
        $url = [string]$run.Item.Url
        $script:SpeedKB[$url] = $kb
        if ($null -ne $n) { $script:Replies[$url] = $n }
        if ($kb -gt $script:BestKB) { $script:BestKB = $kb }
        $txt = 'speed unknown'; $col = 'Gray'
        if ($kb -ge 0) { $txt = Format-Speed $kb; $col = 'Green' }
        if ($kb -eq 0) { $col = 'DarkYellow' }
        if ($kb -ge 0 -and $kb -lt $ComfortKBs) { $col = 'DarkYellow' }
        if ($null -ne $n -and $n -lt 3) { $txt = $txt + ', answered ' + $n + ' of 3'; $col = 'DarkYellow' }
        Write-Host ('    ' + (Get-ShowName $run.Item) + '  ->  ' + $txt) -ForegroundColor $col
    }
    try { $pool.Close() } catch {}
    Save-SpeedMemo
}

# your own speed without a proxy, so "slow" is judged against your own line
function Measure-Line {
    $kb = -1
    try {
        $o = [string](& $CurlExe -s -o NUL -w '%{http_code} %{size_download} %{time_starttransfer} %{time_total}' --noproxy '*' --connect-timeout 5 --max-time 6 -A $UA 'https://speed.cloudflare.com/__down?bytes=400000' 2>$null)
        if ($o -match '^200 [1-9]') { $kb = ConvertTo-KBs $o }
    } catch {}
    if ($kb -gt 0) { Info ('    Your own connection without a proxy: about ' + (Format-Speed $kb)) 'Gray' }
    return $kb
}

# Nothing fast found yet? Then test more servers before choosing - for a limited
# time. Nothing is thrown away: then the best of everything found is used.
function Test-KeepLooking([array]$Pool) {
    if ($script:NothingLeft -or $script:ChooseNow -or $script:GuiStop) { return $false }
    if ($script:LookUntil -and (Get-Date) -ge $script:LookUntil) { return $false }
    $checked = @($Pool | Where-Object { $_.RootClean -and $null -ne (Get-SpeedKB $_) -and -not $script:BrowserFailed.ContainsKey($_.Url) })
    if ($checked.Count -eq 0) { return $false }
    if (@($checked | Where-Object { Test-Fast $_ }).Count -gt 0) { return $false }
    if (-not $script:LookUntil) { $script:LookUntil = (Get-Date).AddSeconds($LookSeconds) }
    $script:Deferred = $true
    Send-Gui 'faster'
    Info '[*] No fast server yet - testing more before choosing (nothing is thrown away)...' 'Yellow'
    return $true
}

# everything found so far, newest result of each server
function Get-Found {
    $seenU = @{}; $all = @()
    for ($i = $script:FallbackPool.Count - 1; $i -ge 0; $i--) {
        $r = $script:FallbackPool[$i]
        if (-not $seenU.ContainsKey($r.Url)) { $seenU[$r.Url] = $true; $all += $r }
    }
    return $all
}

# after looking further: connect to the best of everything found
function Select-BestFound {
    $script:ChooseNow = $true
    $all = @(Get-Found)
    if (@($all | Where-Object { $_.RootClean }).Count -eq 0) { return }
    Info '[*] Choosing the best of all the servers found...' 'White'
    $sel = Select-Verified $all
    if ($sel) { Finish-With $sel.Pick $all $sel.Grade }
}

# V2Ray share-link lists. Tier 1 = published for users inside Iran (MahsaNet for
# Hamrah-e Aval and Irancell, KoBaBi). Tier 2 = big lists that are checked from
# OUTSIDE Iran. Tier 1 is tested first. All are refreshed by their owners.
$V2Sources = @(
    @{ Tier = 1; Url = 'https://raw.githubusercontent.com/mahsanet/MahsaFreeConfig/main/mci/sub_1.txt' },
    @{ Tier = 1; Url = 'https://raw.githubusercontent.com/mahsanet/MahsaFreeConfig/main/mtn/sub_1.txt' },
    @{ Tier = 1; Url = 'https://raw.githubusercontent.com/mahsanet/MahsaFreeConfig/main/mci/sub_2.txt' },
    @{ Tier = 1; Url = 'https://raw.githubusercontent.com/mahsanet/MahsaFreeConfig/main/mtn/sub_2.txt' },
    @{ Tier = 1; Url = 'https://raw.githubusercontent.com/mahsanet/MahsaFreeConfig/main/mci/sub_3.txt' },
    @{ Tier = 1; Url = 'https://raw.githubusercontent.com/mahsanet/MahsaFreeConfig/main/mtn/sub_3.txt' },
    @{ Tier = 1; Url = 'https://raw.githubusercontent.com/mahsanet/MahsaFreeConfig/main/mci/sub_4.txt' },
    @{ Tier = 1; Url = 'https://raw.githubusercontent.com/mahsanet/MahsaFreeConfig/main/mtn/sub_4.txt' },
    @{ Tier = 1; Url = 'https://raw.githubusercontent.com/liketolivefree/kobabi/main/sub.txt' },
    @{ Tier = 2; Url = 'https://raw.githubusercontent.com/0xRadikal/Free-v2ray-Configs/main/verified/configs.txt' },
    @{ Tier = 2; Url = 'https://raw.githubusercontent.com/morpheusadam/v2ray-config/main/subs/bundles/iran.txt' }
)

function ConvertFrom-B64Text([string]$s) {
    $t = ($s -replace '\s', '').Replace('-', '+').Replace('_', '/').TrimEnd('=')
    $m = $t.Length % 4
    if ($t.Length -eq 0 -or $m -eq 1) { return '' }
    if ($m -gt 0) { $t = $t + ('=' * (4 - $m)) }
    try { return [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($t)) } catch { return '' }
}

# All share links in a list file (plain text or one base64 block)
function Get-ShareLinks([string]$text) {
    if (-not $text) { return @() }
    if ($text -notmatch '(vless|vmess|trojan|ss|hysteria2|hy2)://') { $text = ConvertFrom-B64Text $text }
    $text = $text.Replace('&amp;', '&').Replace('\u0026', '&')
    $out = New-Object System.Collections.ArrayList
    foreach ($line in ($text -split '[\r\n]+')) {
        $l = $line.Trim()
        if ($l -match '^(vless|vmess|trojan|ss|hysteria2|hy2)://') { [void]$out.Add($l) }
    }
    return $out.ToArray()
}

# Same link without its name (#...), with odd characters encoded: safe to save
function Get-CleanLink([string]$link) {
    $i = $link.IndexOf('#'); if ($i -ge 0) { $link = $link.Substring(0, $i) }
    return [regex]::Replace($link.Trim(), '[^\x21-\x7B\x7D\x7E]+', [Text.RegularExpressions.MatchEvaluator] { param($e) [uri]::EscapeDataString($e.Value) })
}

function Get-ShortHash([string]$s) {
    $sha = [Security.Cryptography.SHA1]::Create()
    return [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($s))).Replace('-', '').Substring(0, 16).ToLower()
}

# Public servers only: a public list must never point this PC at itself or the LAN
function Test-V2Host([string]$h) {
    if (-not $h -or $h.Length -gt 253) { return $false }
    if ($h.Contains(':')) { return ($h -match '^[0-9A-Fa-f:.]+$' -and $h -notmatch '^(::|f[cd]|fe[89ab])') }
    if ($h -notmatch '^[A-Za-z0-9_][A-Za-z0-9._-]*$') { return $false }
    return ($h -notmatch '^(localhost|127\.|10\.|0\.|192\.168\.|169\.254\.|172\.(1[6-9]|2[0-9]|3[01])\.)')
}

function Get-LinkQuery([string]$query) {
    $h = @{}
    foreach ($kv in $query.Split('&')) {
        $i = $kv.IndexOf('=')
        if ($i -lt 1) { continue }
        $k = $kv.Substring(0, $i).ToLower()
        $v = $kv.Substring($i + 1)
        try { $v = [uri]::UnescapeDataString($v) } catch {}
        if (-not $h.ContainsKey($k)) { $h[$k] = $v }
    }
    return $h
}

# one value out of the small JSON of a vmess:// link
function Get-JsonText([string]$json, [string]$name) {
    $m = [regex]::Match($json, '"' + $name + '"\s*:\s*(?:"((?:[^"\\]|\\.)*)"|([A-Za-z0-9._+-]+))')
    if (-not $m.Success) { return '' }
    if ($m.Groups[2].Success) { if ($m.Groups[2].Value -eq 'null') { return '' }; return $m.Groups[2].Value }
    return [regex]::Replace($m.Groups[1].Value, '\\(u([0-9a-fA-F]{4})|.)', [Text.RegularExpressions.MatchEvaluator] {
            param($e)
            if ($e.Groups[2].Success) { return [string][char][Convert]::ToInt32($e.Groups[2].Value, 16) }
            return $e.Groups[1].Value
        })
}

function Get-JsonValue([string]$json, [string]$name) {
    $m = [regex]::Match($json, '"' + $name + '"\s*:\s*(?:"([^"\\\r\n]*)"|(-?\d{1,12}|true|false)(?![\w.]))')
    if (-not $m.Success) { return $null }
    if ($m.Groups[1].Success) { return $m.Groups[1].Value }
    if ($m.Groups[2].Value -eq 'true') { return $true }
    if ($m.Groups[2].Value -eq 'false') { return $false }
    return [long]$m.Groups[2].Value
}

# Copies only known XHTTP options out of the link's "extra" JSON
function Add-XhttpExtra([hashtable]$x, [string]$extra) {
    if (-not $extra.Trim()) { return $true }
    if ($extra -notmatch '(?s)^\s*\{.*\}\s*$' -or $extra -match '"downloadSettings"') { return $false }
    $xm = [regex]::Match($extra, '"xmux"\s*:\s*\{([^{}]*)\}')
    if ($xm.Success) {
        $mux = @{}
        foreach ($k in @('maxConcurrency', 'maxConnections', 'cMaxReuseTimes', 'hMaxRequestTimes', 'hMaxReusableSecs', 'hKeepAlivePeriod')) {
            $v = Get-JsonValue $xm.Groups[1].Value $k
            if ($null -ne $v) { $mux[$k] = $v }
        }
        if ($mux.Count -gt 0) { $x['xmux'] = $mux }
        $extra = $extra.Remove($xm.Index, $xm.Length)
    }
    $hm = [regex]::Match($extra, '"headers"\s*:\s*\{([^{}]*)\}')
    if ($hm.Success) {
        $hd = @{}
        foreach ($p in [regex]::Matches($hm.Groups[1].Value, '"([A-Za-z0-9-]+)"\s*:\s*"([^"\\\r\n]*)"')) {
            if ($p.Groups[1].Value -ne 'host') { $hd[$p.Groups[1].Value] = $p.Groups[2].Value }
        }
        if ($hd.Count -gt 0) { $x['headers'] = $hd }
        $extra = $extra.Remove($hm.Index, $hm.Length)
    }
    foreach ($k in @('xPaddingBytes', 'xPaddingObfsMode', 'xPaddingKey', 'xPaddingHeader', 'xPaddingPlacement', 'xPaddingMethod',
            'uplinkHTTPMethod', 'sessionIDPlacement', 'sessionIDKey', 'sessionIDTable', 'sessionIDLength', 'seqPlacement', 'seqKey',
            'uplinkDataPlacement', 'uplinkDataKey', 'uplinkChunkSize', 'noGRPCHeader', 'noSSEHeader', 'scMaxEachPostBytes',
            'scMinPostsIntervalMs', 'scStreamUpServerSecs', 'scMaxBufferedPosts', 'serverMaxHeaderBytes')) {
        $v = Get-JsonValue $extra $k
        if ($null -ne $v) { $x[$k] = $v }
    }
    return $true
}

# ECH is part of the standard VLESS/Trojan/VMess link format.  Keep the
# value in the form Xray expects: base64, or [name+]udp/https/h2c://...
# DNS endpoints are restricted to public hosts; no arbitrary URL is passed on.
# $null means that a non-empty ECH value was invalid; '' means not requested.
function Get-LinkECH([hashtable]$q, [string]$addr) {
    $e = ([string]$q['ech']).Trim()
    if (-not $e) { $e = ([string]$q['echconfiglist']).Trim() }
    if (-not $e -or @('0', 'false', 'none') -contains $e.ToLower()) { return '' }
    if ($e.Contains('://')) {
        $m = [regex]::Match($e, '^(?:(?<name>[A-Za-z0-9._-]+)\+)?(?<scheme>udp|https|h2c)://(?<host>\[[0-9A-Fa-f:.]+\]|[A-Za-z0-9._-]+)(?::(?<port>\d{1,5}))?(?<path>/dns-query)?$', 'IgnoreCase')
        if (-not $m.Success) { return $null }
        $hostName = $m.Groups['host'].Value.Trim('[', ']')
        if (-not (Test-V2Host $hostName)) { return $null }
        if ($m.Groups['name'].Success -and -not (Test-V2Host $m.Groups['name'].Value)) { return $null }
        $port = $m.Groups['port'].Value
        if ($port -and ([int]$port -lt 1 -or [int]$port -gt 65535)) { return $null }
        $scheme = $m.Groups['scheme'].Value.ToLower()
        $path = $m.Groups['path'].Value
        if ($path -and $scheme -eq 'udp') { return $null }
        if (-not $m.Groups['name'].Success) {
            # Xray needs a domain to query when no explicit name+ prefix is
            # present.  An IP-only server cannot supply that name by itself.
            $target = ([string]$q['sni']).Trim()
            if (-not $target) { $target = ([string]$q['peer']).Trim() }
            if ($target -notmatch '^[A-Za-z0-9._-]*$') { $target = '' }
            if (-not $target) { $target = (([string]$q['host']).Split(',')[0].Trim() -replace ':\d+$', '') }
            if ($target -notmatch '^[A-Za-z0-9._-]*$') { $target = '' }
            if (-not $target -and $addr -match '^[A-Za-z]' -and -not $addr.Contains(':')) { $target = $addr }
            if ($target -notmatch '^[A-Za-z0-9._-]+$') { return $null }
        }
        $canonical = ''
        if ($m.Groups['name'].Success) { $canonical += $m.Groups['name'].Value + '+' }
        $canonical += $scheme + '://' + $m.Groups['host'].Value
        if ($port) { $canonical += ':' + $port }
        if ($path) { $canonical += '/dns-query' }
        return $canonical
    }
    # Accept URL-safe base64 as well, but always emit standard padded base64
    # because Xray uses StdEncoding.DecodeString for a fixed ECH config.
    $t = $e.Replace('-', '+').Replace('_', '/').TrimEnd('=')
    if ($t.Length -eq 0 -or ($t.Length % 4) -eq 1 -or $t -notmatch '^[A-Za-z0-9+/]+$') { return $null }
    $r = $t.Length % 4
    if ($r -gt 0) { $t += ('=' * (4 - $r)) }
    try {
        $bytes = [Convert]::FromBase64String($t)
        if ($bytes.Length -lt 2 -or $bytes.Length -gt 65535) { return $null }
    } catch { return $null }
    return $t
}

function Get-V2Fingerprint([string]$fp, [bool]$reality) {
    $f = $fp.Trim().ToLower()
    if (@('chrome', 'firefox', 'safari', 'ios', 'android', 'edge', '360', 'qq', 'random', 'randomized', 'randomizednoalpn') -contains $f) { return $f }
    # These are the native uTLS names in Xray 26.11.9.  Older hello names
    # are useful for TLS, but REALITY requires a current browser profile.
    $native = @(
        'hellogolang', 'hellorandomized', 'hellorandomizedalpn', 'hellorandomizednoalpn',
        'hellofirefox_auto', 'hellofirefox_55', 'hellofirefox_56', 'hellofirefox_63', 'hellofirefox_65', 'hellofirefox_99', 'hellofirefox_102', 'hellofirefox_105', 'hellofirefox_120', 'hellofirefox_148',
        'hellochrome_auto', 'hellochrome_58', 'hellochrome_62', 'hellochrome_70', 'hellochrome_72', 'hellochrome_83', 'hellochrome_87', 'hellochrome_96', 'hellochrome_100', 'hellochrome_102', 'hellochrome_106_shuffle', 'hellochrome_120', 'hellochrome_131', 'hellochrome_133', 'hellochrome_155',
        'helloios_auto', 'helloios_11_1', 'helloios_12_1', 'helloios_13', 'helloios_14', 'helloandroid_11_okhttp',
        'helloedge_85', 'helloedge_106', 'helloedge_auto', 'hellosafari_16_0', 'hellosafari_26_3', 'hellosafari_auto',
        'hello360_auto', 'hello360_7_5', 'hello360_11_0', 'helloqq_auto', 'helloqq_11_1',
        'hellochrome_100_psk', 'hellochrome_112_psk_shuf', 'hellochrome_114_padding_psk_shuf', 'hellochrome_115_pq', 'hellochrome_115_pq_psk', 'hellochrome_120_pq'
    )
    $realityNative = @('hellofirefox_120', 'hellofirefox_148', 'hellochrome_120', 'hellochrome_131', 'hellochrome_133', 'hellochrome_155', 'helloios_13', 'helloios_14', 'helloedge_106', 'hellosafari_26_3', 'hello360_11_0', 'helloqq_11_1')
    if ($native -contains $f -and (-not $reality -or $realityNative -contains $f)) { return $f }
    if ($f -eq 'unsafe' -and -not $reality) { return 'unsafe' }
    return 'chrome'
}

# ClientHello fragmentation: it hides the server name from the filter.
# Two-stage preset used by Iranian V2Ray users for servers behind Cloudflare. It
# begins with an empty TLS record: Cloudflare accepts that, many servers do not.
$IranCiphers = 'TLS_AES_256_GCM_SHA384:TLS_CHACHA20_POLY1305_SHA256:TLS_AES_128_GCM_SHA256:TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384:TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384:TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256:TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256:TLS_ECDHE_ECDSA_WITH_CHACHA20_POLY1305_SHA256:TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256:TLS_ECDHE_ECDSA_WITH_AES_256_CBC_SHA:TLS_ECDHE_RSA_WITH_AES_256_CBC_SHA:TLS_ECDHE_ECDSA_WITH_AES_128_CBC_SHA256:TLS_ECDHE_RSA_WITH_AES_128_CBC_SHA256'
function New-IranFragment {
    return @{ tcp = @(
            @{ type = 'fragment'; settings = @{ packets = 'tlshello'; lengths = @('0', '104', '1'); delays = @('0'); maxSplit = '0' } },
            @{ type = 'fragment'; settings = @{ packets = '1-1'; lengths = @('114', '1'); delays = @('1'); maxSplit = '11' } }
        ) }
}
function New-SimpleFragment {
    return @{ tcp = @( @{ type = 'fragment'; settings = @{ packets = 'tlshello'; length = '100-200'; delay = '10-20' } } ) }
}

# The TCP fragment layers of a link's own "fm" value, rebuilt number by number
# (nothing else of the link's JSON is used). $null when there is nothing usable.
function Get-LinkFragment([string]$fm) {
    $tcp = [regex]::Match($fm, '"tcp"\s*:\s*\[((?:[^\[\]]|\[[^\[\]]*\])*)\]')
    if (-not $tcp.Success -or $tcp.Groups[1].Value -notmatch '"fragment"') { return $null }
    $num = '^\d{1,4}(-\d{1,4})?$'
    $layers = @()
    foreach ($m in [regex]::Matches($tcp.Groups[1].Value, '"settings"\s*:\s*\{([^{}]*)\}')) {
        $body = $m.Groups[1].Value
        $set = @{ packets = 'tlshello' }
        $p = [regex]::Match($body, '"packets"\s*:\s*"(tlshello|[1-9]\d{0,2}(-\d{1,3})?)"')
        if ($p.Success) { $set['packets'] = $p.Groups[1].Value }
        foreach ($k in @('lengths', 'delays')) {
            $a = [regex]::Match($body, '"' + $k + '"\s*:\s*\[([^\[\]]*)\]')
            if (-not $a.Success) { continue }
            $v = @($a.Groups[1].Value.Split(',') | ForEach-Object { $_.Trim().Trim('"') })
            if (@($v | Where-Object { $_ -notmatch $num }).Count -gt 0) { return $null }
            $set[$k] = $v
        }
        foreach ($k in @('length', 'delay', 'interval', 'maxSplit')) {
            $o = [regex]::Match($body, '"' + $k + '"\s*:\s*"?(\d{1,4}(-\d{1,4})?)(?![\w-])')
            if ($o.Success) { $n = $k; if ($k -eq 'interval') { $n = 'delay' }; $set[$n] = $o.Groups[1].Value }
        }
        # Xray refuses a split whose last length can be zero
        if ($set['lengths']) { $last = $set['lengths'][-1] } else { $last = $set['length'] }
        if (-not $last -or $last -match '^0') { return $null }
        $layers += @{ type = 'fragment'; settings = $set }
    }
    if ($layers.Count -eq 0 -or $layers.Count -gt 3) { return $null }
    return @{ tcp = $layers }
}

# Cloudflare edge addresses (cloudflare.com/ips) and the host names it serves
function Test-Cloudflare([string]$addr, [string]$names) {
    if ($names -match '\.(workers\.dev|pages\.dev|trycloudflare\.com)\b') { return $true }
    if ($addr -match '^(2606:4700|2803:f800|2405:b500|2405:8100|2a06:98c[0-7]|2c0f:f248|2400:cb00):') { return $true }
    return ($addr -match '^(104\.(1[6-9]|2[0-7])|172\.(6[4-9]|7[01])|162\.15[89]|188\.114\.(9[6-9]|10\d|11[01])|141\.101\.(6[4-9]|[7-9]\d|1[01]\d|12[0-7])|108\.162\.(19[2-9]|2\d\d)|190\.93\.(24\d|25[0-5])|198\.41\.(12[89]|1[3-9]\d|2\d\d)|197\.234\.24[0-3]|173\.245\.(4[89]|5\d|6[0-3])|103\.21\.24[4-7]|103\.22\.20[0-3]|103\.31\.[4-7]|131\.0\.7[2-5])\.')
}

# "streamSettings" from the link parameters; $null when Xray cannot run it
function New-V2Stream([hashtable]$q, [string]$addr, [bool]$frag) {
    $net = ([string]$q['type']).Trim().ToLower()
    if (@('', 'tcp', 'raw', 'none') -contains $net) { $net = 'raw' } elseif ($net -eq 'splithttp') { $net = 'xhttp' }
    if (@('raw', 'ws', 'grpc', 'xhttp', 'httpupgrade') -notcontains $net) { return $null }
    $sec = ([string]$q['security']).Trim().ToLower()
    if (@('', 'none', 'false') -contains $sec) { $sec = 'none' }
    if (@('none', 'tls', 'reality') -notcontains $sec) { return $null }
    $s = @{ network = $net; security = $sec }
    $path = [string]$q['path']
    $hostHdr = ([string]$q['host']).Split(',')[0].Trim()
    if ($hostHdr -notmatch '^[A-Za-z0-9._:\[\]-]*$') { $hostHdr = '' }

    if ($net -eq 'raw' -and ([string]$q['headertype']) -eq 'http') {
        $hl = @(([string]$q['host']).Split(',') | ForEach-Object { $_.Trim() } | Where-Object { $_ -match '^[A-Za-z0-9._:-]+$' })
        $pl = @($path.Split(',') | Where-Object { $_ })
        if ($pl.Count -eq 0) { $pl = @('/') }
        $req = @{ version = '1.1'; method = 'GET'; path = $pl }
        if ($hl.Count -gt 0) { $req['headers'] = @{ Host = $hl } }
        $s['rawSettings'] = @{ header = @{ type = 'http'; request = $req } }
    }
    elseif ($net -eq 'ws') { $s['wsSettings'] = @{ path = $path; host = $hostHdr } }
    elseif ($net -eq 'httpupgrade') { $s['httpupgradeSettings'] = @{ path = $path; host = $hostHdr } }
    elseif ($net -eq 'grpc') {
        $s['grpcSettings'] = @{ serviceName = [string]$q['servicename']; authority = [string]$q['authority']; multiMode = (([string]$q['mode']) -like '*multi*') }
    }
    elseif ($net -eq 'xhttp') {
        $mode = ([string]$q['mode']).ToLower()
        if (@('auto', 'packet-up', 'stream-up', 'stream-one') -notcontains $mode) { $mode = 'auto' }
        $x = @{ path = $path; host = $hostHdr; mode = $mode }
        if (-not (Add-XhttpExtra $x ([string]$q['extra']))) { return $null }
        $s['xhttpSettings'] = $x
    }

    # FinalMask is also valid after REALITY, not only after ordinary TLS.
    # Parse the link's fragment layers before choosing the security branch.
    $fm = [string]$q['fm']
    $own = $null
    if ($fm) { $own = Get-LinkFragment $fm }
    if ($sec -eq 'none') { return $s }
    $sni = ([string]$q['sni']).Trim()
    if (-not $sni) { $sni = ([string]$q['peer']).Trim() }
    if (-not $sni) { $sni = $hostHdr -replace ':\d+$', '' }
    if ($sni -notmatch '^[A-Za-z0-9._-]*$') { $sni = '' }
    if (-not $sni -and $addr -match '[A-Za-z]' -and -not $addr.Contains(':')) { $sni = $addr }

    if ($sec -eq 'reality') {
        if (@('raw', 'xhttp', 'grpc') -notcontains $net) { return $null }
        $pbk = ([string]$q['pbk']).Trim().Replace('+', '-').Replace('/', '_').TrimEnd('=')
        $sid = ([string]$q['sid']).Trim()
        if (-not $sni -or $pbk -notmatch '^[A-Za-z0-9_-]{43}$' -or $sid -notmatch '^([0-9A-Fa-f]{2}){0,8}$') { return $null }
        $r = @{ serverName = $sni; publicKey = $pbk; shortId = $sid; fingerprint = (Get-V2Fingerprint ([string]$q['fp']) $true) }
        $spx = [string]$q['spx']
        if ($spx) { if (-not $spx.StartsWith('/')) { $spx = '/' + $spx }; $r['spiderX'] = $spx }
        if (([string]$q['pqv']) -match '^[A-Za-z0-9_-]{2603}$') { $r['mldsa65Verify'] = [string]$q['pqv'] }
        $s['realitySettings'] = $r
        if ($own) { $s['finalmask'] = $own }
        # Use the conservative split for REALITY.  The empty-record Iran
        # preset below is specifically for Cloudflare TLS, not every peer.
        elseif ($frag -or $fm -match '"fragment"') { $s['finalmask'] = New-SimpleFragment }
        return $s
    }

    $t = @{ serverName = $sni }
    $fp = Get-V2Fingerprint ([string]$q['fp']) $false
    $alpn = @(([string]$q['alpn']).Split(',') | ForEach-Object { $_.Trim() } | Where-Object { @('h3', 'h2', 'http/1.1') -contains $_ })
    $pins = @((([string]$q['pcs']) + ',' + ([string]$q['pinsha256'])).Split(',') | ForEach-Object { $_.Replace(':', '').Trim() } | Where-Object { $_ -match '^[0-9A-Fa-f]{64}$' })
    if ($pins.Count -gt 0) { $t['pinnedPeerCertSha256'] = ($pins -join ',') }
    $vcn = ([string]$q['vcn']).Trim()
    if ($vcn -match '^[A-Za-z0-9._,*-]+$') { $t['verifyPeerCertByName'] = $vcn }
    $ech = Get-LinkECH $q $addr
    if ($null -eq $ech) { return $null }
    if ($ech) { $t['echConfigList'] = $ech }
    $cs = ([string]$q['cs']).Trim()
    if ($cs -notmatch '^[A-Z0-9_:]+$') { $cs = '' }
    if ($own) { $s['finalmask'] = $own }
    elseif ($frag -and @('ws', 'httpupgrade') -contains $net -and (Test-Cloudflare $addr ($sni + ' ' + $hostHdr))) {
        $fp = 'unsafe'
        if (-not $cs) { $cs = $IranCiphers }
        if ($alpn.Count -eq 0) { $alpn = @('http/1.1') }
        $s['finalmask'] = New-IranFragment
    }
    elseif ($frag -or $fm -match '"fragment"') { $s['finalmask'] = New-SimpleFragment }
    if ($fp -eq 'unsafe' -and $cs) { $t['cipherSuites'] = $cs }
    $t['fingerprint'] = $fp
    if ($alpn.Count -gt 0) { $t['alpn'] = $alpn }
    $s['tlsSettings'] = $t
    return $s
}

function Test-V2Id([string]$id) {
    if ($id.Length -ge 1 -and $id.Length -le 30) { return $true }
    return ($id -match '^[0-9A-Fa-f]{8}-?[0-9A-Fa-f]{4}-?[0-9A-Fa-f]{4}-?[0-9A-Fa-f]{4}-?[0-9A-Fa-f]{12}$')
}

# One share link -> a server entry, or $null when Xray cannot use it.
# $frag = the variant of a TLS server with a split ClientHello.
function ConvertFrom-ShareLink([string]$link, [bool]$frag) {
    $clean = Get-CleanLink $link
    $i = $clean.IndexOf('://')
    if ($i -lt 2 -or $clean.Length -gt 6000) { return $null }
    $proto = $clean.Substring(0, $i).ToLower()
    if ($proto -eq 'hy2') { $proto = 'hysteria2' }
    $addr = ''; $port = 0; $user = ''; $method = ''; $q = @{}
    $m = [regex]::Match($clean, '^(vless|vmess|trojan|hysteria2|hy2)://([^/?#]*)@(\[[^\]]*\]|[^:/?#@\[\]]+)(?::(\d{1,5})(?:[,-]\d+)*)?(?:/[^?#]*)?(?:\?(.*))?$', 'IgnoreCase')

    if ($proto -eq 'ss') {
        $b = $clean.Substring($i + 3)
        if ($b -match '[?&]plugin=') { return $null }
        $b = $b.Split('?')[0].TrimEnd('/')
        if ($b.LastIndexOf('@') -lt 1) {
            $b = ConvertFrom-B64Text $b
            $at = $b.LastIndexOf('@')
            if ($at -lt 1) { return $null }
            $info = $b.Substring(0, $at)
        } else {
            $at = $b.LastIndexOf('@')
            $info = $b.Substring(0, $at)
            try { $info = [uri]::UnescapeDataString($info) } catch {}
            if (-not $info.Contains(':')) { $info = ConvertFrom-B64Text $info }
        }
        $hp = [regex]::Match($b.Substring($at + 1), '^(\[[^\]]*\]|[^:\[\]/]+):(\d{1,5})')
        $c = $info.IndexOf(':')
        if (-not $hp.Success -or $c -lt 1) { return $null }
        $addr = $hp.Groups[1].Value.Trim('[', ']'); $port = [int]$hp.Groups[2].Value
        $method = $info.Substring(0, $c).ToLower(); $user = $info.Substring($c + 1)
    }
    elseif ($proto -eq 'vmess' -and -not $m.Success) {
        $j = ConvertFrom-B64Text ($clean.Substring($i + 3).Split('?')[0])
        if (-not $j.TrimStart().StartsWith('{')) { return $null }
        $addr = (Get-JsonText $j 'add').Trim().Trim('[', ']')
        $pt = Get-JsonText $j 'port'
        if ($pt -notmatch '^\d{1,5}$') { return $null }
        $port = [int]$pt
        $user = (Get-JsonText $j 'id').Trim()
        $net = (Get-JsonText $j 'net').ToLower(); $type = (Get-JsonText $j 'type').ToLower()
        $q = @{ type = $net; security = (Get-JsonText $j 'tls'); host = (Get-JsonText $j 'host'); path = (Get-JsonText $j 'path')
            sni = (Get-JsonText $j 'sni'); alpn = (Get-JsonText $j 'alpn'); fp = (Get-JsonText $j 'fp'); scy = (Get-JsonText $j 'scy')
            ech = (Get-JsonText $j 'ech'); echconfiglist = (Get-JsonText $j 'echConfigList'); fm = (Get-JsonText $j 'fm')
            pcs = (Get-JsonText $j 'pcs'); vcn = (Get-JsonText $j 'vcn'); pinsha256 = (Get-JsonText $j 'pinSHA256') }
        if (($net -eq '' -or $net -eq 'tcp') -and $type -eq 'http') { $q['headertype'] = 'http' }
        elseif ($net -eq 'grpc') { $q['servicename'] = $q['path']; $q['authority'] = $q['host']; $q['mode'] = $type }
        elseif ($net -eq 'xhttp' -or $net -eq 'splithttp') { $q['mode'] = $type }
    }
    else {
        if (-not $m.Success) { return $null }
        $user = $m.Groups[2].Value
        try { $user = [uri]::UnescapeDataString($user) } catch {}
        $addr = $m.Groups[3].Value.Trim('[', ']')
        $port = 0
        if ($m.Groups[4].Success) { $port = [int]$m.Groups[4].Value }
        elseif ($proto -eq 'hysteria2') { $port = 443 }
        $q = Get-LinkQuery $m.Groups[5].Value
    }
    if (-not (Test-V2Host $addr) -or $port -lt 1 -or $port -gt 65535 -or -not $user) { return $null }

    $udp = $false
    if ($proto -eq 'vless') {
        $enc = ([string]$q['encryption']).Trim()
        if (-not $enc) { $enc = 'none' }
        $flow = ([string]$q['flow']).Trim().ToLower()
        if (-not (Test-V2Id $user) -or ($enc -ne 'none' -and $enc -notmatch '^mlkem768x25519plus\.[A-Za-z0-9._-]+$')) { return $null }
        if (@('', 'xtls-rprx-vision', 'xtls-rprx-vision-udp443') -notcontains $flow) { return $null }
        $s = New-V2Stream $q $addr $frag
        if (-not $s -or ($s['security'] -eq 'none' -and $enc -eq 'none')) { return $null }
        if ($s['network'] -ne 'raw' -and $enc -eq 'none') { $flow = '' }
        $ob = @{ protocol = 'vless'; settings = @{ address = $addr; port = $port; id = $user; encryption = $enc; flow = $flow }; streamSettings = $s }
    }
    elseif ($proto -eq 'trojan') {
        if (-not $q['security']) { $q['security'] = 'tls' }
        $s = New-V2Stream $q $addr $frag
        if (-not $s -or $s['security'] -eq 'none') { return $null }
        $ob = @{ protocol = 'trojan'; settings = @{ address = $addr; port = $port; password = $user }; streamSettings = $s }
    }
    elseif ($proto -eq 'vmess') {
        $scy = ([string]$q['scy']).ToLower()
        if (@('aes-128-gcm', 'chacha20-poly1305', 'auto', 'none', 'zero') -notcontains $scy) { $scy = 'auto' }
        $s = New-V2Stream $q $addr $frag
        if (-not $s -or -not (Test-V2Id $user)) { return $null }
        $ob = @{ protocol = 'vmess'; settings = @{ address = $addr; port = $port; id = $user; security = $scy }; streamSettings = $s }
    }
    elseif ($proto -eq 'ss') {
        if (@('aes-128-gcm', 'aes-256-gcm', 'chacha20-poly1305', 'chacha20-ietf-poly1305', 'xchacha20-poly1305', 'xchacha20-ietf-poly1305') -notcontains $method) {
            if ($method -notmatch '^2022-blake3-(aes-128-gcm|aes-256-gcm|chacha20-poly1305)$') { return $null }
            $len = 32; if ($method -eq '2022-blake3-aes-128-gcm') { $len = 16 }
            $keys = $user.Split(':')
            if ($method -eq '2022-blake3-chacha20-poly1305' -and $keys.Count -gt 1) { return $null }
            foreach ($k in $keys) {
                $kb = $null; try { $kb = [Convert]::FromBase64String($k) } catch {}
                if ($null -eq $kb -or $kb.Length -ne $len) { return $null }
            }
        }
        $ob = @{ protocol = 'shadowsocks'; settings = @{ address = $addr; port = $port; method = $method; password = $user } }
    }
    elseif ($proto -eq 'hysteria2') {
        $sni = ([string]$q['sni']).Trim()
        if (-not $sni) { $sni = ([string]$q['peer']).Trim() }
        if ($sni -notmatch '^[A-Za-z0-9._-]*$') { $sni = '' }
        $t = @{ serverName = $sni; alpn = @('h3') }
        # Hysteria2 links use pinSHA256; pcs is the Xray/VLESS alias.
        $pins = @((([string]$q['pcs']) + ',' + ([string]$q['pinsha256'])).Split(',') | ForEach-Object { $_.Replace(':', '').Trim() } | Where-Object { $_ -match '^[0-9A-Fa-f]{64}$' })
        if ($pins.Count -gt 0) { $t['pinnedPeerCertSha256'] = ($pins -join ',') }
        $vcn = ([string]$q['vcn']).Trim()
        if ($vcn -match '^[A-Za-z0-9._,*-]+$') { $t['verifyPeerCertByName'] = $vcn }
        $ech = Get-LinkECH $q $addr
        if ($null -eq $ech) { return $null }
        if ($ech) { $t['echConfigList'] = $ech }
        $s = @{ network = 'hysteria'; security = 'tls'; tlsSettings = $t; hysteriaSettings = @{ version = 2; auth = $user } }
        $obfs = ([string]$q['obfs']).ToLower()
        $mask = @{}
        if ($obfs -and $obfs -ne 'none') {
            if (@('salamander', 'gecko') -notcontains $obfs -or -not $q['obfs-password']) { return $null }
            $settings = @{ password = [string]$q['obfs-password'] }
            if ($obfs -eq 'gecko') {
                # Gecko is Xray's Salamander UDP mask with packetSize set.
                # The URI default is Hysteria's 512..1200 byte handshake range.
                $min = 512; $max = 1200
                $minText = ([string]$q['minpacketsize']).Trim()
                $maxText = ([string]$q['maxpacketsize']).Trim()
                if ($minText -or $maxText) {
                    if (-not $minText -or -not $maxText -or $minText -notmatch '^\d{1,4}$' -or $maxText -notmatch '^\d{1,4}$') { return $null }
                    $min = [int]$minText; $max = [int]$maxText
                    if ($min -lt 1 -or $max -gt 2048 -or $min -gt $max) { return $null }
                }
                $settings['packetSize'] = $min.ToString($Invariant) + '-' + $max.ToString($Invariant)
            }
            $mask['udp'] = @( @{ type = 'salamander'; settings = $settings } )
        }
        if ($mask.Count -gt 0) { $s['finalmask'] = $mask }
        $ob = @{ protocol = 'hysteria'; settings = @{ version = 2; address = $addr; port = $port }; streamSettings = $s }
        $udp = $true
    }
    else { return $null }

    # class: 1 = best technology against the Iranian filter ... 6 = weakest
    $sec = 'none'; $net = 'raw'; $sni = ''
    if ($ob['streamSettings']) {
        $sec = $ob['streamSettings']['security']; $net = $ob['streamSettings']['network']
        if ($ob['streamSettings']['realitySettings']) { $sni = $ob['streamSettings']['realitySettings']['serverName'] }
        elseif ($ob['streamSettings']['tlsSettings']) { $sni = $ob['streamSettings']['tlsSettings']['serverName'] }
    }
    $netName = $net; if ($net -eq 'raw') { $netName = 'tcp' }
    if ($proto -eq 'vless' -and $sec -eq 'reality') { $class = 2; $kind = 'reality-' + $netName; if ($ob['settings']['flow']) { $class = 1; $kind = 'reality' } }
    elseif ($sec -eq 'reality') { $class = 2; $kind = $proto + '-reality' }
    elseif ($proto -eq 'vless' -and $sec -eq 'none') { $class = 2; $kind = 'vless-pq' }
    elseif ($proto -eq 'vless') { $class = 4; if ($net -ne 'raw') { $class = 3 }; $kind = $netName + '-tls' }
    elseif ($proto -eq 'trojan') { $class = 4; if ($net -ne 'raw') { $class = 3 }; $kind = 'trojan-' + $netName }
    elseif ($proto -eq 'hysteria2') {
        $class = 3; $kind = 'hy2'
        if ($obfs -eq 'gecko') { $kind = 'hy2-gecko' }
        if ($ech) { $kind = $kind + '+ech' }
    }
    elseif ($proto -eq 'vmess') { $class = 6; if ($sec -eq 'tls') { $class = 4 }; $kind = 'vmess-' + $netName }
    else { $class = 5; $kind = 'ss' }
    # Xray 26.11.9 removed allowInsecure. Insecure-only links remain low-priority
    # best-effort entries; pinSHA256/pcs and vcn are the supported verification settings.
    if ($sec -eq 'tls' -and (([string]$q['insecure']) -eq '1' -or ([string]$q['allowinsecure']) -eq '1')) { $class = 6 }
    $show = $kind -replace '^httpupgrade', 'upgrade'
    if ($frag) { $show = $show + '+frag' }
    $label = $show + ' ' + $addr + ':' + $port
    $id = Get-ShortHash $clean
    if ($frag) { $id = $id + '-f' }
    $key = [string]::Join('|', [string[]]@($proto, $addr, [string]$port, $user, $method, $net, [string]$q['path'], $sni, [string]$q['host'], [string]$q['pbk'], [string]$q['servicename']))
    return (New-Object PSObject -Property @{ Id = $id; Link = $clean; Host = $addr; Port = $port; Udp = $udp; Class = $class; Label = $label
            CanFrag = (($sec -eq 'reality' -or ($sec -eq 'tls' -and $proto -ne 'hysteria2')) -and -not $q['fm']); Key = $key.ToLower(); Server = ($addr + ':' + $port + '|' + $sni).ToLower()
            Outbound = $ob; Order = 0; Rand = 0 })
}

# Your own links (Arena-My-Configs.txt next to the .bat), read once: id -> entry.
# They are tested first and used whenever they work.
function Get-OwnServers {
    if ($null -ne $script:Own) { return $script:Own }
    $script:Own = @{}
    if (-not (Test-Scan 'own')) { return $script:Own }
    $dir = ''
    if ($env:ARENA_SELF) { $dir = Split-Path $env:ARENA_SELF -Parent } elseif ($SaveFile) { $dir = Split-Path $SaveFile -Parent }
    if (-not $dir) { return $script:Own }
    $file = Join-Path $dir 'Arena-My-Configs.txt'
    if (-not (Test-Path $file)) { return $script:Own }
    foreach ($l in @(Get-ShareLinks ([IO.File]::ReadAllText($file)))) {
        if ($ScanSkipRx -and $l -match $ScanSkipRx) { continue }
        foreach ($frag in @($false, $true)) {
            $it = ConvertFrom-ShareLink $l $frag
            if (-not $it -or ($frag -and -not $it.CanFrag)) { continue }
            $script:Own[$it.Id] = $it
            $script:XrayMap[$it.Id] = $it
        }
    }
    return $script:Own
}

# All links of the V2Ray lists (and your own Arena-My-Configs.txt), parsed, without
# duplicates, ordered: your own first, then Iran lists and best protocols first.
function Get-V2Candidates([int]$cap) {
    $oldCache = $script:ListCache; $oldOk = $script:PrefetchOk
    $script:ListCache = @{}; $script:PrefetchOk = $false
    $wanted = @($V2Sources | Where-Object { if ($_.Tier -eq 1) { Test-Scan 'iran' } else { Test-Scan 'big' } })
    if ($wanted.Count -gt 0) {
        $first = ''; if (Test-Scan 'iran') { $first = ' (Iran lists first)' }
        Info ('[*] Downloading the V2Ray lists' + $first + '...') 'White'
        Prefetch-Lists $wanted
    }
    $texts = @()
    foreach ($src in $wanted) {
        if ($script:ListCache.ContainsKey($src.Url)) { $texts += New-Object PSObject -Property @{ Tier = $src.Tier; Text = $script:ListCache[$src.Url] } }
    }
    $script:ListCache = $oldCache; $script:PrefetchOk = $oldOk
    $seen = @{}; $perServer = @{}
    $items = New-Object System.Collections.ArrayList
    $own = Get-OwnServers
    if ($own.Count -gt 0) {
        Info '    Using your own configs from Arena-My-Configs.txt first.' 'Green'
        foreach ($it in $own.Values) { $it.Order = 0; $seen[$it.Key] = $true; [void]$items.Add($it) }
    }
    foreach ($t in $texts) {
        $links = @(Get-ShareLinks $t.Text)
        if ($ScanSkipRx) { $links = @($links -notmatch $ScanSkipRx) }
        if ($cap -gt 0 -and $t.Tier -gt 1 -and $links.Count -gt $cap) {
            # very big list: a random sample, mostly REALITY servers
            $re = @($links | Where-Object { $_ -match 'security=reality' })
            $other = @($links | Where-Object { $_ -notmatch 'security=reality' })
            $nRe = [Math]::Min($re.Count, [int]($cap * 2 / 3))
            $links = @(Sample-Shuffle $re $nRe) + @(Sample-Shuffle $other ($cap - $nRe))
        }
        foreach ($l in $links) {
            $it = ConvertFrom-ShareLink $l $false
            if (-not $it -or $seen.ContainsKey($it.Key)) { continue }
            $seen[$it.Key] = $true
            if ($perServer[$it.Server] -ge 3) { continue }
            $perServer[$it.Server]++
            $it.Order = $it.Class + 2 * ($t.Tier - 1)
            [void]$items.Add($it)
            if ($it.CanFrag) {
                $f = ConvertFrom-ShareLink $l $true
                if ($f) { $f.Order = $it.Order; [void]$items.Add($f) }
            }
        }
    }
    $rnd = New-Object System.Random
    foreach ($it in $items) { $it.Rand = $rnd.Next(); $script:XrayMap[$it.Id] = $it }
    return @($items.ToArray() | Sort-Object Order, Rand)
}

# ---------------- Xray download / check ----------------
function Get-XrayAsset {
    $ver = ''
    try { $ver = [string](Get-WmiObject Win32_OperatingSystem).Version } catch {}
    if (-not $ver) { $ver = [Environment]::OSVersion.Version.ToString() }
    $arch = $env:PROCESSOR_ARCHITEW6432
    if (-not $arch) { $arch = $env:PROCESSOR_ARCHITECTURE }
    $bits = '32'; if ($arch -eq 'AMD64') { $bits = '64' }
    # Windows 7 / 8 need the special win7 builds
    if ([int]($ver.Split('.')[0]) -lt 10) { return ('win7-' + $bits) }
    if ($arch -eq 'ARM64') { return 'windows-arm64-v8a' }
    return ('windows-' + $bits)
}

function Get-Sha256Hex([string]$path) {
    try {
        $fs = [IO.File]::OpenRead($path)
        try { return [BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash($fs)).Replace('-', '').ToLower() }
        finally { $fs.Close() }
    } catch { return '' }
}

function Test-XrayExe([string]$exe) {
    if (-not (Test-Path $exe)) { return $false }
    $o = ''
    try { $o = [string](& $exe version 2>$null) } catch {}
    return ($o -match ('Xray ' + [regex]::Escape($XrayVersion) + ' '))
}

function Expand-XrayZip([string]$zip, [string]$dir) {
    try {
        Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction Stop
        $z = [IO.Compression.ZipFile]::OpenRead($zip)
        try {
            foreach ($e in $z.Entries) {
                if ($e.FullName -eq 'xray.exe') { [IO.Compression.ZipFileExtensions]::ExtractToFile($e, (Join-Path $dir 'xray.exe'), $true) }
            }
        } finally { $z.Dispose() }
    } catch {
        # Windows 7 without .NET 4.5: use the zip support of Explorer
        try {
            $sh = New-Object -ComObject Shell.Application
            $item = $sh.NameSpace($zip).ParseName('xray.exe')
            if ($item) { $sh.NameSpace($dir).CopyHere($item, 20) }
            for ($i = 0; $i -lt 120 -and -not (Test-Path (Join-Path $dir 'xray.exe')); $i++) { Start-Sleep -Milliseconds 500 }
            Start-Sleep -Seconds 3
        } catch {}
    }
}

function Get-SavedProxyUrls([int]$max) {
    $u = @()
    foreach ($f in @($CacheFile, $SaveFile)) {
        if ($f -and (Test-Path $f)) { $u += @(Get-Content $f | ForEach-Object { ([string]$_).Split('|')[0].Trim() } | Where-Object { $_ -match '^(http|socks5)://' }) }
    }
    return @($u | Select-Object -Unique | Select-Object -First $max)
}

# $true when the official xray.exe is ready (downloaded once and verified)
function Install-Xray {
    if ($script:XrayExe) { return $true }
    if ($script:XrayFailed) { return $false }
    $exe = Join-Path $XrayDir 'xray.exe'
    if (Test-XrayExe $exe) { $script:XrayExe = $exe; return $true }
    $asset = Get-XrayAsset
    $sha = $XrayZips[$asset]
    $name = 'Xray-' + $asset + '.zip'
    if (-not (Test-Path $XrayDir)) { New-Item -ItemType Directory -Path $XrayDir -Force | Out-Null }
    $zip = Join-Path $XrayDir $name
    # a copy downloaded by hand can be put next to the .bat file
    $byHand = ''
    if ($env:ARENA_SELF) { $byHand = Join-Path (Split-Path $env:ARENA_SELF -Parent) $name }
    if ($byHand -and (Test-Path $byHand)) { Copy-Item $byHand $zip -Force }
    if ((Get-Sha256Hex $zip) -ne $sha) {
        Info ('[*] One-time download of the V2Ray engine (Xray ' + $XrayVersion + ', about 16 MB)...') 'White'
        Send-Gui 'xraydl'
        $url = 'https://github.com/XTLS/Xray-core/releases/download/v' + $XrayVersion + '/' + $name
        Remove-Item $zip -Force -ErrorAction SilentlyContinue
        & $CurlExe -fL -# --connect-timeout 20 --max-time 900 -o $zip $url
        if ((Get-Sha256Hex $zip) -ne $sha) {
            # GitHub blocked? try through proxies that worked before (the SHA-256 check protects the file)
            foreach ($px in @(Get-SavedProxyUrls 4)) {
                Info ('    Direct download failed - trying through ' + $px + '...') 'Yellow'
                Remove-Item $zip -Force -ErrorAction SilentlyContinue
                & $CurlExe -fL -# --connect-timeout 10 --max-time 600 -x ($px -replace '^socks5://', 'socks5h://') -o $zip $url
                if ((Get-Sha256Hex $zip) -eq $sha) { break }
            }
        }
    }
    if ((Get-Sha256Hex $zip) -ne $sha) {
        $script:XrayFailed = $true
        Remove-Item $zip -Force -ErrorAction SilentlyContinue
        Info '[!] Could not download the V2Ray engine - using the classic proxies only.' 'Yellow'
        Info ('    You can download it yourself (any way you like) and put ' + $name + ' next to this .bat file.') 'Yellow'
        Info ('    https://github.com/XTLS/Xray-core/releases/tag/v' + $XrayVersion) 'Yellow'
        return $false
    }
    Info '    Download verified (SHA-256). Extracting...' 'Gray'
    Expand-XrayZip $zip $XrayDir
    if (Test-XrayExe $exe) { $script:XrayExe = $exe; Remove-Item $zip -Force -ErrorAction SilentlyContinue; return $true }
    $script:XrayFailed = $true
    Info '[!] xray.exe does not run (an antivirus may have blocked or removed it). Using classic proxies only.' 'Yellow'
    Info '    Fix: in the window open the Settings tab and use the exclusion button (or add this folder and xray.exe under Windows Security, Exclusions).' 'Yellow'
    return $false
}

# ---------------- Xray config files and processes ----------------
function ConvertTo-XJson($v) {
    if ($null -eq $v) { return 'null' }
    if ($v -is [string]) {
        $sb = New-Object Text.StringBuilder
        [void]$sb.Append('"')
        foreach ($ch in $v.ToCharArray()) {
            $n = [int]$ch
            if ($n -eq 34) { [void]$sb.Append('\"') }
            elseif ($n -eq 92) { [void]$sb.Append('\\') }
            elseif ($n -lt 32 -or $n -gt 126) { [void]$sb.Append(('\u{0:x4}' -f $n)) }
            else { [void]$sb.Append($ch) }
        }
        [void]$sb.Append('"')
        return $sb.ToString()
    }
    if ($v -is [bool]) { if ($v) { return 'true' } else { return 'false' } }
    if ($v -is [int] -or $v -is [long]) { return $v.ToString($Invariant) }
    if ($v -is [System.Collections.IDictionary]) {
        $parts = @()
        foreach ($k in $v.get_Keys()) { $parts += ((ConvertTo-XJson ([string]$k)) + ':' + (ConvertTo-XJson $v[$k])) }
        return ('{' + ($parts -join ',') + '}')
    }
    if ($v -is [System.Collections.IEnumerable]) {
        $parts = @()
        foreach ($x in $v) { $parts += (ConvertTo-XJson $x) }
        return ('[' + ($parts -join ',') + ']')
    }
    return (ConvertTo-XJson ([string]$v))
}

# one local SOCKS5 port per server, routed to that server only
function New-XrayConfigText([array]$Items, [array]$Ports) {
    $ins = @(); $outs = @(); $rules = @()
    for ($i = 0; $i -lt $Items.Count; $i++) {
        $ins += @{ tag = ('in' + $i); listen = '127.0.0.1'; port = [int]$Ports[$i]; protocol = 'socks'; settings = @{ auth = 'noauth'; udp = $false } }
        $ob = @{ tag = ('out' + $i) }
        foreach ($k in $Items[$i].Outbound.get_Keys()) { $ob[$k] = $Items[$i].Outbound[$k] }
        $outs += $ob
        $rules += @{ type = 'field'; inboundTag = @('in' + $i); outboundTag = ('out' + $i) }
    }
    return (ConvertTo-XJson @{ log = @{ loglevel = 'warning'; access = 'none' }; inbounds = $ins; outbounds = $outs; routing = @{ domainStrategy = 'AsIs'; rules = $rules } })
}

function Test-XrayItems([array]$Items) {
    $ports = @(0..($Items.Count - 1) | ForEach-Object { 30000 + $_ })
    $f = Join-Path $WorkDir 'xray_check.json'
    [IO.File]::WriteAllText($f, (New-XrayConfigText $Items $ports))
    $null = & $script:XrayExe run -test -c $f 2>&1
    return ($LASTEXITCODE -eq 0)
}

# Xray refuses the whole config when one entry is bad: split to find the bad ones
function Select-XrayGood([array]$Items) {
    if ($Items.Count -eq 0) { return @() }
    if (Test-XrayItems $Items) { return $Items }
    if ($Items.Count -eq 1) { return @() }
    $mid = [int][Math]::Floor($Items.Count / 2)
    return @(@(Select-XrayGood @($Items[0..($mid - 1)])) + @(Select-XrayGood @($Items[$mid..($Items.Count - 1)])))
}

function Get-FreePorts([int]$n) {
    $ls = New-Object System.Collections.ArrayList
    $ports = @()
    for ($i = 0; $i -lt $n; $i++) {
        $l = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Loopback, 0)
        $l.Start()
        [void]$ls.Add($l)
        $ports += [int]$l.LocalEndpoint.Port
    }
    foreach ($l in $ls) { $l.Stop() }
    return $ports
}

function Get-ListenPorts {
    $h = @{}
    foreach ($e in [Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners()) { $h[[int]$e.Port] = $true }
    return $h
}

function Wait-XrayPorts([array]$Ports, $Proc) {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($sw.Elapsed.TotalSeconds -lt 15) {
        if ($Proc -and $Proc.HasExited) { return $false }
        $l = Get-ListenPorts
        if (@($Ports | Where-Object { -not $l.ContainsKey([int]$_) }).Count -eq 0) { return $true }
        Start-Sleep -Milliseconds 150
    }
    return $false
}

function Stop-XrayByConfig([string]$name) {
    try {
        Get-WmiObject Win32_Process -Filter "Name='xray.exe'" | Where-Object { $_.CommandLine -like ('*' + $name + '*') } |
            ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
    } catch {}
}

function Stop-XrayPool {
    if ($script:XrayProc) {
        try { if (-not $script:XrayProc.HasExited) { $script:XrayProc.Kill(); [void]$script:XrayProc.WaitForExit(3000) } } catch {}
        $script:XrayProc = $null
    }
    $script:XrayPorts = @{}
}

# end of a search: stop the test engine, then exit
function Exit-Search([int]$code) {
    Save-Found $false
    if ($script:SavedToFile) { Info ('[*] Working servers are saved in: ' + $SaveFile) 'Gray' }
    Stop-XrayPool
    exit $code
}

# one xray.exe for the current test batch (runs inside this window)
function Start-XrayPool([array]$Ids) {
    Stop-XrayPool
    if (-not (Install-Xray)) { return }
    $items = @()
    foreach ($id in $Ids) { $it = Get-XrayItem $id; if ($it) { $items += $it } }
    for ($try = 1; $try -le 2 -and $items.Count -gt 0; $try++) {
        $ports = @(Get-FreePorts $items.Count)
        $cfg = Join-Path $WorkDir 'xray_test.json'
        [IO.File]::WriteAllText($cfg, (New-XrayConfigText $items $ports))
        try {
            $script:XrayProc = Start-Process -FilePath $script:XrayExe -ArgumentList ('run -c "' + $cfg + '"') -PassThru -NoNewWindow -RedirectStandardOutput (Join-Path $WorkDir 'xray_test.log') -RedirectStandardError (Join-Path $WorkDir 'xray_test.err')
        } catch { $script:XrayProc = $null }
        if ($script:XrayProc -and (Wait-XrayPorts $ports $script:XrayProc)) {
            for ($i = 0; $i -lt $items.Count; $i++) { $script:XrayPorts[$items[$i].Id] = [int]$ports[$i] }
            return
        }
        Stop-XrayPool
        if ($try -eq 1) { $items = @(Select-XrayGood $items) }
    }
    if ($items.Count -gt 0) { Info '[!] The V2Ray engine did not start.' 'Yellow' }
}

function Confirm-XrayPool([array]$Ids) {
    $ok = ($script:XrayProc -and -not $script:XrayProc.HasExited)
    foreach ($id in $Ids) { if (-not $script:XrayPorts.ContainsKey($id)) { $ok = $false } }
    if (-not $ok) { Start-XrayPool $Ids }
}

# ---------------- V2Ray servers by id (xray://<id> in all files) ----------------
function Get-XrayItem([string]$id) {
    if ($script:XrayMap.ContainsKey($id)) { return $script:XrayMap[$id] }
    foreach ($file in @((Join-Path $WorkDir 'xray_registry.txt'), $SaveFile)) {
        if (-not $file -or -not (Test-Path $file)) { continue }
        foreach ($ln in @(Get-Content $file)) {
            $f = ([string]$ln).Split('|')
            $link = ''
            if ($f.Count -eq 2 -and $f[0] -eq $id) { $link = $f[1] }
            elseif ($f.Count -ge 5 -and $f[0] -eq ('xray://' + $id)) { $link = $f[4] }
            if (-not $link) { continue }
            $it = ConvertFrom-ShareLink $link ($id.EndsWith('-f'))
            if ($it) { $it.Id = $id; $script:XrayMap[$id] = $it; return $it }
        }
    }
    return $null
}

function Save-XrayRegistry([array]$Urls) {
    $file = Join-Path $WorkDir 'xray_registry.txt'
    $lines = New-Object System.Collections.ArrayList
    $seen = @{}
    foreach ($u in $Urls) {
        if ($u -notmatch '^xray://(.+)$') { continue }
        $id = $matches[1]
        $it = Get-XrayItem $id
        if ($it -and -not $seen.ContainsKey($id)) { [void]$lines.Add($id + '|' + $it.Link); $seen[$id] = $true }
    }
    if (Test-Path $file) {
        foreach ($ln in @(Get-Content $file)) {
            $k = ([string]$ln).Split('|')[0]
            if ($k -and -not $seen.ContainsKey($k)) { [void]$lines.Add($ln); $seen[$k] = $true }
        }
    }
    if ($lines.Count -gt 0) { Set-Content -Path $file -Value @($lines.ToArray() | Select-Object -First 500) -Encoding ASCII }
}

# the address the browser uses for a tested entry
function Get-BrowserProxy($item) {
    if ($item.Proto -eq 'xray') { return ('socks5://127.0.0.1:' + $script:XrayPorts[$item.Addr]) }
    return $item.Url
}

function Get-ShowName($item) {
    if ([string]$item.Url -match '^xray://(.+)$') { $it = Get-XrayItem $matches[1]; if ($it) { return ('V2Ray ' + $it.Label) } }
    return [string]$item.Url
}

# exit country of a V2Ray result against the country settings
function Test-ExitCountry([string]$cc) {
    if ($cc -and ($ExcludeList -contains $cc)) { return $false }
    if ($WantCountry -and $cc -ne $WantCountry) { return $false }
    return $true
}

# a saved/cached url -> ping-scan entry ($null if unknown)
function New-Cand([string]$url) {
    if ($url -match '^(http|socks5)://(.+)$') { return (New-Object PSObject -Property @{ Proto = $matches[1]; Addr = $matches[2] }) }
    if ($url -match '^xray://(.+)$') {
        $id = $matches[1]
        if (Get-XrayItem $id) { return (New-Object PSObject -Property @{ Proto = 'xray'; Addr = $id }) }
    }
    return $null
}

# load many saved V2Ray entries at once (the list can be long)
function Import-SavedXray([array]$Entries) {
    foreach ($e in $Entries) {
        if ([string]$e.Url -like 'xray://*' -and $e.Link) {
            $id = ([string]$e.Url).Substring(7)
            if (-not $script:XrayMap.ContainsKey($id)) {
                $it = ConvertFrom-ShareLink $e.Link ($id.EndsWith('-f'))
                if ($it) { $it.Id = $id; $script:XrayMap[$id] = $it }
            }
        }
    }
}

# ---------------- V2Ray search (runs before the classic lists) ----------------
# Tests V2Ray servers, best first; results go into $Results (url -> result).
# Returns the tested servers as ping entries (Proto = xray, Addr = id).
# $auto: connect to the first verified one at once (AUTO PICK).
# $Enough: after that many tests, stop as soon as one works (0 = no early stop).
function Find-V2Ray {
    param([hashtable]$Results, [int]$ListCap, [int]$PingCap, [int]$TestCap, [int]$Batch, [bool]$auto = $false, [int]$Enough = 0)
    if ($script:GuiStop -or -not (Test-Scan 'v2ray')) { return @() }
    if (-not (Install-Xray)) { return @() }
    Stop-XrayByConfig 'xray_test.json'
    Send-Gui 'v2lists'
    $cands = @(Get-V2Candidates $ListCap)
    if ($cands.Count -eq 0) {
        if ($ScanOffList.Count -gt 0) { Info '[!] No V2Ray server of the ticked types and lists could be read.' 'Yellow' }
        else { Info '[!] No V2Ray server could be read (the lists may be unreachable right now).' 'Yellow' }
        return @()
    }
    Info ('    ' + $cands.Count + ' usable V2Ray configs.') 'Gray'
    if ($PingCap -gt 0) { $cands = @($cands | Select-Object -First $PingCap) }
    $ping = @($cands | ForEach-Object { New-Object PSObject -Property @{ Proto = 'xray'; Addr = $_.Id } })
    Info ('[*] Ping scan of ' + $ping.Count + ' V2Ray servers...') 'White'
    Send-Gui 'v2ping' $ping.Count
    $alive = @()
    for ($start = 0; $start -lt $ping.Count; $start += 400) {
        $end = [Math]::Min($start + 399, $ping.Count - 1)
        $alive += @(Tcp-Filter @($ping[$start..$end]) 3000)
        if ($script:StopRequested) { break }
    }
    $ordered = @($alive | Sort-Object @{ Expression = { $script:XrayMap[$_.Addr].Order } }, TcpMs)
    $limit = $ordered.Count
    if ($TestCap -gt 0) { $limit = [Math]::Min($limit, $TestCap) }
    if ($limit -eq 0) { Info '[!] No V2Ray server is reachable right now.' 'Yellow'; return @() }
    Info ('[*] Testing ' + $limit + ' reachable V2Ray servers on ' + $SiteHost + ', ' + $Batch + ' at a time...') 'White'
    $tested = @(); $pool = @()
    for ($b = 0; $b -lt $limit; $b += $Batch) {
        $part = @($ordered[$b..([Math]::Min($b + $Batch, $limit) - 1)])
        Send-Gui 'v2test' $b $limit (@($Results.Values | Where-Object { Is-Proven $_ }).Count)
        $res = @(Test-Batch $part $Batch 90 $false)
        $tested += $part
        foreach ($r in $res) { $Results[$r.Url] = $r }
        $n = @($Results.Values | Where-Object { Is-Proven $_ }).Count
        Send-Gui 'v2test' ($b + $part.Count) $limit $n
        $st = ''; if ($script:Stalled.Count -gt 0) { $st = '   (stalled after a few KB: ' + $script:Stalled.Count + ')' }
        Info ('    Tested ' + ($b + $part.Count) + ' of ' + $limit + ' - working V2Ray servers: ' + $n + $st) 'Gray'
        if ($auto -and $res.Count -gt 0) {
            $pool += $res
            $script:FallbackPool += $res
            $cur = $pool
            if ($script:Deferred) { $cur = @(Get-Found) }
            # no V2Ray server left to test: choose now, do not wait for more
            $script:NothingLeft = (($b + $Batch) -ge $limit)
            $sel = Select-Verified $cur
            $script:NothingLeft = $false
            if ($sel) { Finish-With $sel.Pick $cur $sel.Grade }
        } elseif ($auto -and $script:LookUntil -and (Get-Date) -ge $script:LookUntil) {
            # looked long enough for a faster one: take the best found so far
            Select-BestFound
        }
        if ($script:StopRequested) { Info '    V2Ray test stopped by you.' 'Yellow'; break }
        # many throttled ones and none that works yet: test the other reachable ones too
        if (($b + $Batch) -ge $limit -and $limit -lt $ordered.Count -and $script:Stalled.Count -ge 5 -and
            @($Results.Values | Where-Object { (Is-Proven $_) -and -not $script:BrowserFailed.ContainsKey($_.Url) }).Count -eq 0) {
            $limit = $ordered.Count
            Info ('[*] Many servers are throttled - testing the other reachable ones too (' + $limit + ' in all).') 'Yellow'
        }
        if ($Enough -gt 0 -and ($b + $part.Count) -ge $Enough -and $n -gt 0) { break }
    }
    # only slow ones in all the V2Ray lists: use the best of them
    if ($auto -and $script:Deferred) { Select-BestFound }
    # any V2Ray server that works comes before the HTTP/SOCKS proxies
    if ($auto) { Select-WorkingV2Ray }
    Save-Found $false
    return $tested
}

function Show-StallNote {
    if ($script:Stalled.Count -eq 0) { return }
    Info ('[!] ' + $script:Stalled.Count + ' server(s) answered but stopped after a few KB (throttled on this line) - not used.') 'Yellow'
}

function Select-WorkingV2Ray {
    $ok = @(Get-Found | Where-Object { $_.Proto -eq 'xray' -and (Is-Proven $_) -and -not $script:BrowserFailed.ContainsKey($_.Url) } | Sort-Object -Property $Ranking)
    if ($ok.Count -eq 0) { return }
    $grade = 'FALLBACK'
    if ($ok[0].RootClean) { $grade = 'ROOT_VERIFIED' }
    Info '[*] A V2Ray server works - using it (the HTTP/SOCKS proxies are not needed).' 'Green'
    Finish-With $ok[0] @(Get-Found) $grade
}

# ---------------- Session engine for the browser (keeps running) ----------------
function Stop-XraySession {
    $pidFile = Join-Path $WorkDir 'xray_session.pid'
    if (Test-Path $pidFile) {
        $old = 0
        try { $old = [int](@(Get-Content $pidFile)[0]) } catch {}
        if ($old -gt 0) {
            $p = Get-Process -Id $old -ErrorAction SilentlyContinue
            if ($p -and $p.ProcessName -eq 'xray') { try { $p.Kill(); [void]$p.WaitForExit(3000) } catch {} }
        }
        Remove-Item $pidFile -Force -ErrorAction SilentlyContinue
    }
    Stop-XrayByConfig 'xray_session.json'
    Remove-Item (Join-Path $WorkDir 'xray_session.stats'), (Join-Path $WorkDir 'xray_session.upstream') -Force -ErrorAction SilentlyContinue
}

# two local ports for one server (or one proxy): the first is the browser's - its
# traffic is counted for the live meter - the second is for our own checks
function New-SessionConfigText($item, [string]$ip, [int]$port, [array]$ports, [string]$via) {
    $ins = @()
    for ($i = 0; $i -lt 2; $i++) {
        $ib = @{ tag = ('in' + $i); listen = '127.0.0.1'; port = [int]$ports[$i] }
        if ($item -or $via) { $ib.protocol = 'socks'; $ib.settings = @{ auth = 'noauth'; udp = $false } }
        else { $ib.protocol = 'dokodemo-door'; $ib.settings = @{ address = $ip; port = $port; network = 'tcp' } }
        $ins += $ib
    }
    $ob = @{ tag = 'out0'; protocol = 'freedom' }
    if ($item) { $ob = @{ tag = 'out0' }; foreach ($k in $item.Outbound.get_Keys()) { $ob[$k] = $item.Outbound[$k] } }
    elseif ($via) {
        # the open window speaks one protocol, the proxy the other: the engine translates
        $ob = @{ tag = 'out0'; protocol = 'http'; settings = @{ address = $ip; port = $port } }
        if ($via -eq 'socks5') { $ob.protocol = 'socks' }
    }
    return (ConvertTo-XJson @{
        log = @{ loglevel = 'warning'; access = 'none'; error = (Join-Path $WorkDir 'xray_session.log') }
        stats = @{}
        policy = @{ system = @{ statsInboundUplink = $true; statsInboundDownlink = $true } }
        metrics = @{ listen = ('127.0.0.1:' + [int]$ports[2]) }
        inbounds = $ins
        outbounds = @($ob)
    })
}

# -Mode connect: start xray.exe for the chosen V2Ray server - or as a tunnel to an
# HTTP/SOCKS proxy - with traffic counters; write the local addresses.
# $keep = the local address of a browser window that stays open: the new session
# has to answer there, in the protocol that window speaks
function Start-XraySession([string]$url, [string]$keep) {
    Stop-XraySession
    Remove-Item (Join-Path $WorkDir 'xray_session.log') -Force -ErrorAction SilentlyContinue
    $it = $null; $ip = ''; $port = 0; $scheme = 'socks5'
    if ($url -match '^xray://') {
        $it = Get-XrayItem ($url -replace '^xray://', '')
        if (-not $it) { Info '[X] This V2Ray server is not saved any more - run a new search.' 'Red'; exit 1 }
        if (-not (Install-Xray)) { exit 1 }
    } else {
        if ($url -notmatch '^(http|socks5)://(\d{1,3}(?:\.\d{1,3}){3}):(\d{2,5})') { exit 1 }
        $scheme = $matches[1]; $ip = $matches[2]; $port = [int]$matches[3]
        # only an engine that is already here (no download just for the meter)
        $exe = Join-Path $XrayDir 'xray.exe'
        if (-not (Test-XrayExe $exe)) { Info '[*] No live traffic meter (the V2Ray engine is not downloaded) - connecting directly.' 'DarkGray'; exit 1 }
        $script:XrayExe = $exe
    }
    $front = $scheme; $local = 0; $via = ''
    if ($keep -match '^(http|socks5)://127\.0\.0\.1:(\d+)$') {
        $front = $matches[1]; $local = [int]$matches[2]
        # a V2Ray session understands both protocols, a plain tunnel only passes on the browser's own
        if (-not $it -and $front -ne $scheme) { $via = $scheme }
    }
    $ports = @(Get-FreePorts 3)
    if ($local) {
        # the old engine may still be letting go of the port
        $sw = [Diagnostics.Stopwatch]::StartNew()
        while ((Get-ListenPorts).ContainsKey($local) -and $sw.Elapsed.TotalSeconds -lt 5) { Start-Sleep -Milliseconds 200 }
        if ((Get-ListenPorts).ContainsKey($local)) { Info ('[X] Another program uses port ' + $local + ' of the open browser window.') 'Red'; exit 1 }
        while ($ports -contains $local) { $ports = @(Get-FreePorts 3) }
        $ports[0] = $local
    } elseif (-not (Get-ListenPorts).ContainsKey(10911)) { $ports[0] = 10911 }
    $cfg = Join-Path $WorkDir 'xray_session.json'
    [IO.File]::WriteAllText($cfg, (New-SessionConfigText $it $ip $port $ports $via))
    $null = & $script:XrayExe run -test -c $cfg 2>&1
    if ($LASTEXITCODE -ne 0) { Info '[X] Xray does not accept this server.' 'Red'; exit 1 }
    # started through the shell with its own hidden console, so it keeps running
    # after this black window is closed
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $script:XrayExe
    $psi.Arguments = 'run -c "' + $cfg + '"'
    $psi.UseShellExecute = $true
    $psi.WindowStyle = [System.Diagnostics.ProcessWindowStyle]::Hidden
    $p = $null
    try { $p = [System.Diagnostics.Process]::Start($psi) } catch {}
    if (-not $p -or -not (Wait-XrayPorts $ports $p)) { Info '[X] The V2Ray engine did not start (check your antivirus).' 'Red'; exit 1 }
    Set-Content -Path (Join-Path $WorkDir 'xray_session.pid') -Value $p.Id -Encoding ASCII
    Set-Content -Path (Join-Path $WorkDir 'xray_session.stats') -Value $ports[2] -Encoding ASCII
    if ($ip) { Set-Content -Path (Join-Path $WorkDir 'xray_session.upstream') -Value $ip -Encoding ASCII }
    Set-Content -Path (Join-Path $WorkDir 'connect_test.txt') -Value ($scheme + '://127.0.0.1:' + $ports[1]) -Encoding ASCII
    Set-Content -Path $ResultFile -Value ($front + '://127.0.0.1:' + $ports[0]) -Encoding ASCII
    if ($it) { Info ('[*] V2Ray started: ' + $it.Label + '   (local proxy 127.0.0.1:' + $ports[0] + ')') 'Green' }
    # hidden helper: stops xray.exe after the Arena browser window is closed
    $watch = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + $ScriptPath + '" -Mode xraywatch -XrayPid ' + $p.Id + ' -WorkDir "' + $WorkDir + '"'
    try { Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -ArgumentList $watch -WindowStyle Hidden } catch {}
    exit 0
}

function Watch-XraySession {
    $seen = $false; $gone = 0
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($true) {
        $p = Get-Process -Id $XrayPid -ErrorAction SilentlyContinue
        if (-not $p -or $p.ProcessName -ne 'xray') { return }
        $open = $false
        try {
            $open = (@(Get-WmiObject Win32_Process | Where-Object {
                        @('chrome.exe', 'msedge.exe', 'brave.exe', 'firefox.exe', 'opera.exe', 'vivaldi.exe') -contains $_.Name -and
                        $_.CommandLine -like '*ArenaProxyChrome*' -and $_.CommandLine -notlike '*TestProfile_*' }).Count -gt 0)
        } catch {}
        if ($open) { $seen = $true; $gone = 0 } elseif ($seen) { $gone++ }
        # the window keeps the tunnel alive so the browser can be reopened;
        # without a window the tunnel dies with the browser (as before)
        $gui = $false
        try {
            $made = $false
            $mx = New-Object System.Threading.Mutex($false, 'Local\ArenaProxyGui', [ref]$made)
            $gui = (-not $made)
            $mx.Close()
        } catch {}
        if (-not $gui) {
            if ($gone -ge 5 -or (-not $seen -and $sw.Elapsed.TotalMinutes -ge 30)) { break }
        } elseif (-not $seen -and $sw.Elapsed.TotalMinutes -ge 30) { break }
        Start-Sleep -Seconds 3
    }
    try { $p.Kill() } catch {}
}

# ---------------- Live traffic meter ----------------
# bytes the browser received / sent through its own local port (in0)
function Read-Traffic([int]$port) {
    $body = ''
    try {
        $req = [Net.WebRequest]::Create('http://127.0.0.1:' + $port + '/debug/vars')
        $req.Proxy = $null; $req.Timeout = 2000
        $resp = $req.GetResponse()
        try { $body = (New-Object IO.StreamReader($resp.GetResponseStream())).ReadToEnd() } finally { $resp.Close() }
    } catch { return $null }
    $t = @{ Down = [long]0; Up = [long]0 }
    $m = [regex]::Match($body, '"in0"\s*:\s*\{([^}]*)\}')
    if ($m.Success) {
        $d = [regex]::Match($m.Groups[1].Value, '"downlink"\s*:\s*(\d+)'); if ($d.Success) { $t.Down = [long]$d.Groups[1].Value }
        $u = [regex]::Match($m.Groups[1].Value, '"uplink"\s*:\s*(\d+)'); if ($u.Success) { $t.Up = [long]$u.Groups[1].Value }
    }
    return $t
}

function Format-Bits([double]$bytesPerSec) {
    $bits = $bytesPerSec * 8
    if ($bits -ge 1000000) { return (($bits / 1000000).ToString('0.00', $Invariant) + ' Mbit/s') }
    return (([long][Math]::Round($bits / 1000)).ToString() + ' kbit/s')
}

function Format-Bytes([double]$n) {
    if ($n -ge 1048576) { return (($n / 1048576).ToString('0.0', $Invariant) + ' MB') }
    return (([long][Math]::Round($n / 1024)).ToString() + ' KB')
}

# rate over the last 3 seconds and what it means (console meter and window)
function New-MeterState($first) {
    return @{ LastDown = [long]$first.Down; LastDataAt = $null; Samples = (New-Object System.Collections.Queue) }
}
function Update-MeterState($state, $now, [double]$t) {
    if ($now.Down -gt $state.LastDown) { $state.LastDataAt = $t }
    $state.LastDown = $now.Down
    $state.Samples.Enqueue(@($t, $now.Down, $now.Up))
    while ($state.Samples.Count -gt 4) { [void]$state.Samples.Dequeue() }
    $old = $state.Samples.Peek()
    $span = $t - $old[0]
    $rd = 0; $ru = 0
    if ($span -gt 0) { $rd = ($now.Down - $old[1]) / $span; $ru = ($now.Up - $old[2]) / $span }
    $kind = 'flow'; $quiet = $null
    if ($now.Down -lt 4096) { if ($t -lt 20) { $kind = 'wait' } else { $kind = 'nothing' } }
    elseif ($rd -lt 512) { $kind = 'quiet'; if ($null -ne $state.LastDataAt) { $quiet = [int]($t - $state.LastDataAt) } }
    return @{ Rd = $rd; Ru = $ru; Kind = $kind; QuietSec = $quiet }
}

# shows the browser's live bit rate until a key is pressed.
# asking (no -Browsing): exit 21 = Y, 22 = N, 23 = D, 24 = Q; 1 = no meter
function Run-Meter([bool]$browsing) {
    $statsPort = 0
    try { $statsPort = [int]@(Get-Content (Join-Path $WorkDir 'xray_session.stats'))[0] } catch {}
    if ($statsPort -le 0) { exit 1 }
    $now = $null
    for ($i = 0; $i -lt 5 -and -not $now; $i++) { $now = Read-Traffic $statsPort; if (-not $now) { Start-Sleep -Milliseconds 500 } }
    if (-not $now) { exit 1 }
    try { while ([Console]::KeyAvailable) { [void][Console]::ReadKey($true) } } catch { exit 1 }
    $title = ''
    try { $title = $Host.UI.RawUI.WindowTitle } catch {}
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $state = New-MeterState $now
    $warned = $false; $seen = $false
    $tickAt = 0; $browserAt = 3; $missed = 0; $rc = -1
    while ($rc -lt 0) {
        while ([Console]::KeyAvailable) {
            # the key itself, so it also works with a Persian keyboard layout
            $key = [string][Console]::ReadKey($true).Key
            if ($browsing) { if ($key -eq 'Q' -or $key -eq 'Escape') { $rc = 0 } }
            elseif ($key -eq 'Y') { $rc = 21 } elseif ($key -eq 'N') { $rc = 22 }
            elseif ($key -eq 'D') { $rc = 23 } elseif ($key -eq 'Q') { $rc = 24 }
        }
        if ($rc -ge 0) { break }
        $t = $sw.Elapsed.TotalSeconds
        if ($t -ge $tickAt) {
            $tickAt = $t + 1
            $now = Read-Traffic $statsPort
            if (-not $now) {
                $missed++
                if ($missed -ge 3) {
                    Write-Host ''
                    Info '[!] The local engine stopped - the connection is off.' 'Yellow'
                    if ($browsing) { $rc = 0 } else { $rc = 1 }
                }
                continue
            }
            $missed = 0
            $m = Update-MeterState $state $now $t
            $rd = $m.Rd; $ru = $m.Ru
            if ($m.Kind -eq 'wait') { $status = 'waiting for data...'; $color = 'Yellow' }
            elseif ($m.Kind -eq 'nothing') {
                $status = 'NOTHING RECEIVED'; $color = 'Red'
                if (-not $warned) {
                    $warned = $true
                    Write-Host ''
                    Info '[!] Nothing has come through yet - this proxy is probably dead or blocked (N = next).' 'Yellow'
                }
            } elseif ($m.Kind -eq 'flow') { $status = 'data is flowing'; $color = 'Green' }
            else {
                $status = 'quiet right now'; $color = 'Gray'
                if ($null -ne $m.QuietSec) { $status = 'quiet for ' + $m.QuietSec + ' s' }
            }
            $line = '  DOWN ' + (Format-Bits $rd).PadLeft(11) + '   UP ' + (Format-Bits $ru).PadLeft(11) + '   got ' + (Format-Bytes $now.Down).PadLeft(8) + '  ' + $status
            Write-Host ("`r" + $line.PadRight(78)) -NoNewline -ForegroundColor $color
            try { $Host.UI.RawUI.WindowTitle = 'DOWN ' + (Format-Bits $rd) + ' - Arena Proxy' } catch {}
        }
        if ($t -ge $browserAt) {
            $browserAt = $t + 5
            if (Test-ArenaBrowserRunning) { $seen = $true }
            elseif ($seen) {
                $seen = $false
                Write-Host ''
                Info '[*] The browser window was closed.' 'Gray'
                if ($browsing) { $rc = 0 }
            }
        }
        Start-Sleep -Milliseconds 100
    }
    Write-Host ''
    if ($title) { try { $Host.UI.RawUI.WindowTitle = $title } catch {} }
    exit $rc
}

# ============================================================================
#  v8.1 WINDOW INTERFACE (-Mode gui)
#  The buttons start the same engine modes as the text menu, each one as a
#  hidden child process; a timer reads what they print. Persian texts are
#  written as \uXXXX so this file stays plain ASCII.
# ============================================================================
function Tx([string]$s) { return [Text.RegularExpressions.Regex]::Unescape($s) }

function Initialize-UiText {
    $script:UiText = @{
        AppTitle    = 'Arena Proxy v8.8'
        VpnWarn     = Tx '\u0647\u0634\u062f\u0627\u0631: \u0633\u0627\u06cc\u062a \u0628\u062f\u0648\u0646 \u067e\u0631\u0648\u06a9\u0633\u06cc \u0647\u0645 \u0628\u0627\u0632 \u0645\u06cc\u200c\u0634\u0648\u062f (VPN \u0631\u0648\u0634\u0646 \u0627\u0633\u062a\u061f). \u062f\u0631 \u0627\u06cc\u0646 \u062d\u0627\u0644\u062a \u0646\u062a\u06cc\u062c\u0647\u200c\u06cc \u062a\u0633\u062a\u200c\u0647\u0627 \u0642\u0627\u0628\u0644 \u0627\u0639\u062a\u0645\u0627\u062f \u0646\u06cc\u0633\u062a.'  # VPN warning
        Quick       = Tx '\u0627\u062a\u0635\u0627\u0644 \u0633\u0631\u06cc\u0639'  # Quick connect
        QuickTip    = Tx '\u0628\u0647\u062a\u0631\u06cc\u0646 \u0633\u0631\u0648\u0631 V2Ray \u0630\u062e\u06cc\u0631\u0647\u200c\u0634\u062f\u0647 \u0631\u0627 \u0648\u0635\u0644 \u0645\u06cc\u200c\u06a9\u0646\u062f\u061b \u0627\u06af\u0631 \u0647\u06cc\u0686\u200c\u06a9\u062f\u0627\u0645 \u06a9\u0627\u0631 \u0646\u06a9\u0631\u062f \u06cc\u0627 \u0647\u0645\u0647 \u06a9\u0646\u062f \u0628\u0648\u062f\u0646\u062f\u060c \u062e\u0648\u062f\u0634 \u062f\u0646\u0628\u0627\u0644 \u0633\u0631\u0648\u0631 \u0633\u0631\u06cc\u0639\u200c\u062a\u0631 \u0645\u06cc\u200c\u06af\u0631\u062f\u062f.'
        Last        = Tx '\u0622\u062e\u0631\u06cc\u0646 \u0627\u062a\u0635\u0627\u0644'  # Reopen last (instant)
        LastTip     = Tx '\u0647\u0645\u0627\u0646 \u067e\u0631\u0648\u06a9\u0633\u06cc \u062f\u0641\u0639\u0647\u200c\u06cc \u0642\u0628\u0644 \u0631\u0627 \u0628\u062f\u0648\u0646 \u062a\u0633\u062a \u062f\u0648\u0628\u0627\u0631\u0647 \u0628\u0627\u0632 \u0645\u06cc\u200c\u06a9\u0646\u062f.'
        Auto        = Tx '\u0627\u0646\u062a\u062e\u0627\u0628 \u062e\u0648\u062f\u06a9\u0627\u0631'  # Auto pick
        AutoTip     = Tx '\u062c\u0633\u062a\u062c\u0648\u06cc \u062a\u0627\u0632\u0647 \u0648 \u0648\u0635\u0644 \u0634\u062f\u0646 \u0628\u0647 \u0627\u0648\u0644\u06cc\u0646 \u0633\u0631\u0648\u0631 \u062e\u0648\u0628 (\u0627\u0648\u0644 V2Ray).'
        Scan        = Tx '\u0627\u0633\u06a9\u0646'  # Scan (top 100)
        ScanTip     = Tx '\u062c\u0633\u062a\u062c\u0648 \u0648 \u0646\u0645\u0627\u06cc\u0634 \u0641\u0647\u0631\u0633\u062a\u061b \u062e\u0648\u062f\u062a\u0627\u0646 \u0627\u0646\u062a\u062e\u0627\u0628 \u0645\u06cc\u200c\u06a9\u0646\u06cc\u062f (\u062d\u062f\u0648\u062f \u06f1 \u062a\u0627 \u06f6 \u062f\u0642\u06cc\u0642\u0647).'
        Deep        = Tx '\u0627\u0633\u06a9\u0646 \u06a9\u0627\u0645\u0644'  # Deep scan
        DeepTip     = Tx '\u0647\u0645\u0647\u200c\u06cc \u067e\u0631\u0648\u06a9\u0633\u06cc\u200c\u0647\u0627 \u062a\u0633\u062a \u0645\u06cc\u200c\u0634\u0648\u0646\u062f\u061b \u0645\u0645\u06a9\u0646 \u0627\u0633\u062a \u06f2\u06f0 \u062a\u0627 \u06f6\u06f0 \u062f\u0642\u06cc\u0642\u0647 \u06cc\u0627 \u0628\u06cc\u0634\u062a\u0631 \u0637\u0648\u0644 \u0628\u06a9\u0634\u062f.'
        TestSaved   = Tx '\u062a\u0633\u062a \u0630\u062e\u06cc\u0631\u0647\u200c\u0634\u062f\u0647\u200c\u0647\u0627'  # Test saved
        TestSavedTip = Tx '\u0633\u0631\u0648\u0631\u0647\u0627\u06cc \u0630\u062e\u06cc\u0631\u0647\u200c\u0634\u062f\u0647 \u062f\u0648\u0628\u0627\u0631\u0647 \u062a\u0633\u062a \u0645\u06cc\u200c\u0634\u0648\u0646\u062f \u0648 \u0645\u06cc\u200c\u0634\u0648\u062f \u062e\u0631\u0627\u0628\u200c\u0647\u0627 \u0631\u0627 \u062d\u0630\u0641 \u06a9\u0631\u062f.'
        Site        = Tx '\u0633\u0627\u06cc\u062a'  # Site
        Browser     = Tx '\u0645\u0631\u0648\u0631\u06af\u0631'  # Browser
        Ready       = Tx '\u0622\u0645\u0627\u062f\u0647. \u0628\u0631\u0627\u06cc \u0634\u0631\u0648\u0639\u060c \u062f\u06a9\u0645\u0647\u200c\u06cc \u06af\u0631\u062f \u00ab\u0627\u062a\u0635\u0627\u0644 \u0633\u0631\u06cc\u0639\u00bb \u0631\u0627 \u0628\u0632\u0646\u06cc\u062f.'  # Ready
        ChipIdle    = Tx '\u0622\u0645\u0627\u062f\u0647'
        ChipSearch  = Tx '\u062f\u0631 \u062d\u0627\u0644 \u062c\u0633\u062a\u062c\u0648'
        ChipConnect = Tx '\u062f\u0631 \u062d\u0627\u0644 \u0627\u062a\u0635\u0627\u0644'
        ChipOn      = Tx '\u0645\u062a\u0635\u0644'
        CancelConn  = Tx '\u0644\u063a\u0648'
        StillConnected = Tx '\u0627\u062a\u0635\u0627\u0644 \u0642\u0628\u0644\u06cc \u0647\u0646\u0648\u0632 \u0628\u0631\u0642\u0631\u0627\u0631 \u0627\u0633\u062a.'
        SpeedTitle  = Tx '\u062f\u0627\u0646\u0644\u0648\u062f'
        MeterSub    = Tx '\u0622\u067e\u0644\u0648\u062f {0}    \u062f\u0631\u06cc\u0627\u0641\u062a\u200c\u0634\u062f\u0647 {1}'
        EmptyResults = Tx '\u0647\u0646\u0648\u0632 \u0646\u062a\u06cc\u062c\u0647\u200c\u0627\u06cc \u0646\u06cc\u0633\u062a.\n\u0628\u0631\u0627\u06cc \u062f\u06cc\u062f\u0646 \u0641\u0647\u0631\u0633\u062a \u0633\u0631\u0648\u0631\u0647\u0627 \u00ab\u0627\u0633\u06a9\u0646\u00bb \u0631\u0627 \u0628\u0632\u0646\u06cc\u062f.'
        EmptySaved  = Tx '\u0647\u0646\u0648\u0632 \u0633\u0631\u0648\u0631\u06cc \u0630\u062e\u06cc\u0631\u0647 \u0646\u0634\u062f\u0647 \u0627\u0633\u062a.\n\u0633\u0631\u0648\u0631\u0647\u0627\u06cc \u0633\u0627\u0644\u0645 \u0628\u0639\u062f \u0627\u0632 \u0647\u0631 \u062c\u0633\u062a\u062c\u0648 \u062e\u0648\u062f\u06a9\u0627\u0631 \u0627\u06cc\u0646\u062c\u0627 \u0630\u062e\u06cc\u0631\u0647 \u0645\u06cc\u200c\u0634\u0648\u0646\u062f.'
        Starting    = Tx '\u062f\u0631 \u062d\u0627\u0644 \u0634\u0631\u0648\u0639...'
        Stop        = Tx '\u062a\u0648\u0642\u0641'  # Stop
        StopTip     = Tx '\u062c\u0633\u062a\u062c\u0648 \u062a\u0645\u0627\u0645 \u0645\u06cc\u200c\u0634\u0648\u062f \u0648 \u0622\u0646\u0686\u0647 \u062a\u0627 \u062d\u0627\u0644\u0627 \u067e\u06cc\u062f\u0627 \u0634\u062f\u0647 \u0646\u0634\u0627\u0646 \u062f\u0627\u062f\u0647 \u0645\u06cc\u200c\u0634\u0648\u062f.'
        Cancel      = Tx '\u0644\u063a\u0648 \u06a9\u0627\u0645\u0644'  # Force cancel
        Skip        = Tx '\u0631\u062f \u06a9\u0631\u062f\u0646 \u0627\u06cc\u0646 \u0645\u0631\u062d\u0644\u0647'  # Skip this stage (S)
        SkipTip     = Tx '\u0647\u0645\u06cc\u0646 \u0645\u0631\u062d\u0644\u0647 \u0631\u0627 \u0631\u0647\u0627 \u0645\u06cc\u200c\u06a9\u0646\u062f \u0648 \u0628\u0627 \u0622\u0646\u0686\u0647 \u062f\u0627\u0631\u062f \u0627\u062f\u0627\u0645\u0647 \u0645\u06cc\u200c\u062f\u0647\u062f (\u0645\u062b\u0644 \u06a9\u0644\u06cc\u062f S).'
        Classic     = Tx 'HTTP/SOCKS \u0647\u0645 \u062a\u0633\u062a \u0634\u0648\u062f ({0})'  # Also test HTTP/SOCKS
        ClassicAsk  = Tx '\u0633\u0631\u0648\u0631 V2Ray \u0633\u0627\u0644\u0645 \u067e\u06cc\u062f\u0627 \u0634\u062f. \u067e\u0631\u0648\u06a9\u0633\u06cc\u200c\u0647\u0627\u06cc HTTP/SOCKS \u062a\u0633\u062a \u0646\u0645\u06cc\u200c\u0634\u0648\u0646\u062f\u060c \u0645\u06af\u0631 \u062f\u06a9\u0645\u0647 \u0631\u0627 \u0628\u0632\u0646\u06cc\u062f.'
        Stopping    = Tx '\u062f\u0631 \u062d\u0627\u0644 \u062a\u0648\u0642\u0641... (\u0628\u0631\u0627\u06cc \u0644\u063a\u0648 \u0641\u0648\u0631\u06cc \u062f\u0648\u0628\u0627\u0631\u0647 \u0628\u0632\u0646\u06cc\u062f)'
        StXray      = Tx '\u062f\u0627\u0646\u0644\u0648\u062f \u0645\u0648\u062a\u0648\u0631 V2Ray (\u0641\u0642\u0637 \u0628\u0627\u0631 \u0627\u0648\u0644\u060c \u062d\u062f\u0648\u062f \u06f1\u06f6 \u0645\u06af\u0627\u0628\u0627\u06cc\u062a)...'
        StV2Lists   = Tx '\u062f\u0627\u0646\u0644\u0648\u062f \u0641\u0647\u0631\u0633\u062a\u200c\u0647\u0627\u06cc V2Ray...'
        StV2Ping    = Tx '\u067e\u06cc\u0646\u06af \u06af\u0631\u0641\u062a\u0646 \u0627\u0632 {0} \u0633\u0631\u0648\u0631 V2Ray...'
        StV2Test    = Tx '\u062a\u0633\u062a \u0633\u0631\u0648\u0631\u0647\u0627\u06cc V2Ray: {0} \u0627\u0632 {1} - \u0633\u0627\u0644\u0645: {2}'
        StLists     = Tx '\u062f\u0627\u0646\u0644\u0648\u062f \u0641\u0647\u0631\u0633\u062a\u200c\u0647\u0627\u06cc HTTP/SOCKS...'
        StPing      = Tx '\u067e\u06cc\u0646\u06af \u067e\u0631\u0648\u06a9\u0633\u06cc\u200c\u0647\u0627\u06cc HTTP/SOCKS: {0} \u0627\u0632 {1}'
        StTest      = Tx '\u062a\u0633\u062a \u0627\u062a\u0635\u0627\u0644: {0} \u0627\u0632 {1}'
        StSpeed     = Tx '\u0633\u0646\u062c\u0634 \u0633\u0631\u0639\u062a \u0648 \u067e\u0627\u06cc\u062f\u0627\u0631\u06cc \u0628\u0647\u062a\u0631\u06cc\u0646\u200c\u0647\u0627...'
        StFaster    = Tx '\u062a\u0627 \u0627\u06cc\u0646\u062c\u0627 \u0641\u0642\u0637 \u0633\u0631\u0648\u0631\u0647\u0627\u06cc \u06a9\u0646\u062f\u061b \u062f\u0646\u0628\u0627\u0644 \u0633\u0631\u0648\u0631 \u0633\u0631\u06cc\u0639\u200c\u062a\u0631 \u0645\u06cc\u200c\u06af\u0631\u062f\u06cc\u0645...'
        StFasterTest = Tx '\u062f\u0646\u0628\u0627\u0644 \u0633\u0631\u0648\u0631 \u0633\u0631\u06cc\u0639\u200c\u062a\u0631: {0} \u0627\u0632 {1} - \u0633\u0627\u0644\u0645: {2}  (\u062a\u0648\u0642\u0641 = \u0627\u062a\u0635\u0627\u0644 \u0628\u0647 \u0628\u0647\u062a\u0631\u06cc\u0646)'
        StopBestTip = Tx '\u062c\u0633\u062a\u062c\u0648 \u062a\u0645\u0627\u0645 \u0645\u06cc\u200c\u0634\u0648\u062f \u0648 \u0628\u0647 \u0633\u0631\u06cc\u0639\u200c\u062a\u0631\u06cc\u0646 \u0633\u0631\u0648\u0631\u06cc \u06a9\u0647 \u062a\u0627 \u0627\u06cc\u0646\u062c\u0627 \u067e\u06cc\u062f\u0627 \u0634\u062f\u0647 \u0648\u0635\u0644 \u0645\u06cc\u200c\u0634\u0648\u062f.'
        StBrowser   = Tx '\u062a\u0623\u06cc\u06cc\u062f \u062f\u0631 \u0645\u0631\u0648\u0631\u06af\u0631 \u067e\u0646\u0647\u0627\u0646: {0} \u0627\u0632 {1} (\u0645\u0648\u0641\u0642: {2})'
        StRank      = Tx '\u0645\u0631\u062a\u0628\u200c\u0633\u0627\u0632\u06cc \u0646\u062a\u0627\u06cc\u062c...'
        StQuick     = Tx '\u062a\u0633\u062a \u0633\u0631\u0648\u0631\u0647\u0627\u06cc V2Ray \u0630\u062e\u06cc\u0631\u0647\u200c\u0634\u062f\u0647...'
        StSaved     = Tx '\u062a\u0633\u062a {0} \u0645\u0648\u0631\u062f \u0630\u062e\u06cc\u0631\u0647\u200c\u0634\u062f\u0647...'
        StAutoSave  = Tx '{0} \u062a\u0627 \u062a\u0633\u062a \u0634\u062f - {1} \u0633\u0631\u0648\u0631 \u0633\u0627\u0644\u0645 \u062c\u062f\u06cc\u062f \u0630\u062e\u06cc\u0631\u0647 \u0634\u062f.'
        ColClass    = Tx '\u0646\u0648\u0639'
        ColPing     = Tx '\u067e\u06cc\u0646\u06af'
        ColCountry  = Tx '\u06a9\u0634\u0648\u0631'
        ColServer   = Tx '\u0633\u0631\u0648\u0631'
        ColStatus   = Tx '\u062a\u0648\u0636\u06cc\u062d'
        ColDate     = Tx '\u0622\u062e\u0631\u06cc\u0646 \u0645\u0648\u0641\u0642\u06cc\u062a'
        CatVerified = Tx '\u062a\u0623\u06cc\u06cc\u062f \u0645\u0631\u0648\u0631\u06af\u0631'
        CatExcellent = Tx '\u0639\u0627\u0644\u06cc'
        CatGood     = Tx '\u062e\u0648\u0628'
        CatUsable   = Tx '\u0645\u062a\u0648\u0633\u0637'
        CatBlocked  = Tx '\u0645\u0633\u062f\u0648\u062f'
        CatDead     = Tx '\u062e\u0631\u0627\u0628'
        CatLive     = Tx '\u0633\u0627\u0644\u0645'
        Connect     = Tx '\u0627\u062a\u0635\u0627\u0644 \u0628\u0647 \u0627\u0646\u062a\u062e\u0627\u0628\u200c\u0634\u062f\u0647'  # Connect selected
        GridHint    = Tx '\u062f\u0648\u0628\u0627\u0631 \u06a9\u0644\u06cc\u06a9 \u0631\u0648\u06cc \u0647\u0631 \u0633\u0637\u0631 = \u0627\u062a\u0635\u0627\u0644. \u25cf = \u067e\u06cc\u0634\u0646\u0647\u0627\u062f \u0628\u0631\u0646\u0627\u0645\u0647.'
        Found       = Tx '\u062a\u0645\u0627\u0645 \u0634\u062f: {0} \u0633\u0631\u0648\u0631 \u062f\u0631 \u0641\u0647\u0631\u0633\u062a. \u067e\u06cc\u0634\u0646\u0647\u0627\u062f \u0628\u0631\u0646\u0627\u0645\u0647 \u0628\u0627 \u25cf \u0645\u0634\u062e\u0635 \u0627\u0633\u062a.'
        Stopped     = Tx '\u0645\u062a\u0648\u0642\u0641 \u0634\u062f. \u0633\u0631\u0648\u0631\u0647\u0627\u06cc \u0633\u0627\u0644\u0645\u06cc \u06a9\u0647 \u067e\u06cc\u062f\u0627 \u0634\u062f\u0646\u062f \u062f\u0631 \u062c\u062f\u0648\u0644\u200c\u0627\u0646\u062f.'
        StoppedEmpty = Tx '\u0645\u062a\u0648\u0642\u0641 \u0634\u062f. \u062a\u0627 \u0627\u06cc\u0646 \u0644\u062d\u0638\u0647 \u0633\u0631\u0648\u0631 \u0633\u0627\u0644\u0645\u06cc \u067e\u06cc\u062f\u0627 \u0646\u0634\u062f\u0647 \u0628\u0648\u062f.'
        NotFound    = Tx '\u0647\u06cc\u0686 \u0633\u0631\u0648\u0631 \u0633\u0627\u0644\u0645\u06cc \u067e\u06cc\u062f\u0627 \u0646\u0634\u062f.'
        NotFoundAsk = Tx '\u0627\u06cc\u0646 \u0628\u0627\u0631 \u0686\u06cc\u0632\u06cc \u067e\u06cc\u062f\u0627 \u0646\u0634\u062f. \u0634\u0627\u06cc\u062f \u0627\u06cc\u0646\u062a\u0631\u0646\u062a \u0642\u0637\u0639 \u0627\u0633\u062a \u06cc\u0627 \u0641\u0647\u0631\u0633\u062a\u200c\u0647\u0627\u06cc \u0631\u0627\u06cc\u06af\u0627\u0646 \u0627\u0644\u0627\u0646 \u062e\u0631\u0627\u0628\u200c\u0627\u0646\u062f.\n\n\u0627\u0633\u06a9\u0646 \u062a\u0627\u0632\u0647 \u0627\u0646\u062c\u0627\u0645 \u0634\u0648\u062f\u061f'
        NoSaved     = Tx '\u0647\u0646\u0648\u0632 \u0633\u0631\u0648\u0631\u06cc \u0630\u062e\u06cc\u0631\u0647 \u0646\u0634\u062f\u0647. \u0627\u0648\u0644 \u06cc\u06a9 \u062c\u0633\u062a\u062c\u0648 \u0627\u0646\u062c\u0627\u0645 \u062f\u0647\u06cc\u062f.'
        QuickToFull = Tx '\u0647\u06cc\u0686 \u0633\u0631\u0648\u0631 \u0630\u062e\u06cc\u0631\u0647\u200c\u0634\u062f\u0647\u200c\u0627\u06cc \u062c\u0648\u0627\u0628 \u0646\u062f\u0627\u062f\u061b \u062c\u0633\u062a\u062c\u0648\u06cc \u062a\u0627\u0632\u0647 \u0634\u0631\u0648\u0639 \u0634\u062f...'
        DelBad      = Tx '{0} \u0645\u0648\u0631\u062f \u0630\u062e\u06cc\u0631\u0647\u200c\u0634\u062f\u0647 \u06a9\u0627\u0631 \u0646\u06a9\u0631\u062f\u0646\u062f. \u0627\u0632 \u0641\u0647\u0631\u0633\u062a \u062d\u0630\u0641 \u0634\u0648\u0646\u062f\u061f'
        Deleted     = Tx '\u0645\u0648\u0627\u0631\u062f \u062e\u0631\u0627\u0628 \u0627\u0632 \u0641\u0647\u0631\u0633\u062a \u062d\u0630\u0641 \u0634\u062f\u0646\u062f.'
        SearchError = Tx '\u062c\u0633\u062a\u062c\u0648 \u0628\u0627 \u062e\u0637\u0627 \u062a\u0645\u0627\u0645 \u0634\u062f\u061b \u062c\u0632\u0626\u06cc\u0627\u062a \u062f\u0631 \u0628\u0631\u06af\u0647\u200c\u06cc \u00ab\u06af\u0632\u0627\u0631\u0634\u00bb.'
        ConnTitle   = Tx '\u0627\u062a\u0635\u0627\u0644'
        NotConn     = Tx '\u0645\u062a\u0635\u0644 \u0646\u06cc\u0633\u062a.'
        ConnStart   = Tx '\u062f\u0631 \u062d\u0627\u0644 \u0631\u0627\u0647\u200c\u0627\u0646\u062f\u0627\u0632\u06cc {0} ...'
        ConnCheck   = Tx '\u0628\u0631\u0631\u0633\u06cc \u0627\u062a\u0635\u0627\u0644 {0} (\u062a\u0627 \u062d\u062f\u0648\u062f \u06f3\u06f0 \u062b\u0627\u0646\u06cc\u0647)...'
        Connected   = Tx '\u0633\u0631\u0648\u0631 \u0641\u0639\u0644\u06CC: {0}'
        BrowserOpened = Tx '{0} \u0628\u0627\u0632 \u0634\u062f. \u0627\u06af\u0631 Cloudflare \u06a9\u0627\u062f\u0631 \u062a\u0623\u06cc\u06cc\u062f \u0646\u0634\u0627\u0646 \u062f\u0627\u062f\u060c \u062a\u06cc\u06a9 \u0628\u0632\u0646\u06cc\u062f \u0648 \u0635\u0628\u0631 \u06a9\u0646\u06cc\u062f.'
        Lost        = Tx '\u0627\u062a\u0635\u0627\u0644 \u0642\u0637\u0639 \u0634\u062f (\u0645\u0631\u0648\u0631\u06af\u0631 \u0628\u0633\u062a\u0647 \u0634\u062f \u06cc\u0627 \u0645\u0648\u062a\u0648\u0631 \u0645\u062a\u0648\u0642\u0641 \u0634\u062f).'
        MWait       = Tx '\u0645\u0646\u062a\u0638\u0631 \u062f\u0627\u062f\u0647...'
        MNothing    = Tx '\u062f\u0627\u062f\u0647\u200c\u0627\u06cc \u0646\u0631\u0633\u06cc\u062f\u0647! \u00ab\u0628\u0639\u062f\u06cc\u00bb \u0631\u0627 \u0627\u0645\u062a\u062d\u0627\u0646 \u06a9\u0646\u06cc\u062f.'
        MFlow       = Tx '\u062f\u0627\u062f\u0647 \u062f\u0631 \u062d\u0627\u0644 \u0631\u0633\u06cc\u062f\u0646 \u0627\u0633\u062a'
        MQuiet      = Tx '\u0641\u0639\u0644\u0627 \u0633\u0627\u06a9\u062a'
        MQuietFor   = Tx '\u0633\u0627\u06a9\u062a \u0627\u0632 {0} \u062b\u0627\u0646\u06cc\u0647 \u067e\u06cc\u0634'
        NoMeter     = Tx '\u0622\u0645\u0627\u0631 \u0632\u0646\u062f\u0647 \u062f\u0631 \u062f\u0633\u062a\u0631\u0633 \u0646\u06cc\u0633\u062a'
        Works       = Tx '\u06a9\u0627\u0631 \u0645\u06cc\u200c\u06a9\u0646\u062f'  # Y
        WorksTip    = Tx '\u0627\u06cc\u0646 \u067e\u0631\u0648\u06a9\u0633\u06cc \u062f\u0641\u0639\u0647\u200c\u06cc \u0628\u0639\u062f \u0627\u0648\u0644 \u0627\u0645\u062a\u062d\u0627\u0646 \u0645\u06cc\u200c\u0634\u0648\u062f.'
        Next        = Tx '\u0628\u0639\u062f\u06cc'  # N
        NextTip     = Tx '\u0628\u0627\u0632 \u0646\u0634\u062f\u061f \u067e\u0631\u0648\u06a9\u0633\u06cc \u0628\u0639\u062f\u06cc \u0627\u0645\u062a\u062d\u0627\u0646 \u0645\u06cc\u200c\u0634\u0648\u062f (\u0645\u06cc\u200c\u067e\u0631\u0633\u062f \u067e\u0646\u062c\u0631\u0647\u200c\u06cc \u0645\u0631\u0648\u0631\u06af\u0631 \u0628\u0627\u0632 \u0628\u0645\u0627\u0646\u062f \u06cc\u0627 \u0646\u0647).'
        Diag        = Tx '\u0639\u06cc\u0628\u200c\u06cc\u0627\u0628\u06cc'  # D
        DiagTip     = Tx '\u0645\u0631\u062d\u0644\u0647 \u0628\u0647 \u0645\u0631\u062d\u0644\u0647 \u0646\u0634\u0627\u0646 \u0645\u06cc\u200c\u062f\u0647\u062f \u06a9\u062c\u0627\u06cc \u0627\u06cc\u0646 \u067e\u0631\u0648\u06a9\u0633\u06cc \u0645\u0634\u06a9\u0644 \u062f\u0627\u0631\u062f.'
        Disconnect  = Tx '\u0642\u0637\u0639 \u0627\u062a\u0635\u0627\u0644'
        DisconnectTip = Tx '\u067e\u0646\u062c\u0631\u0647\u200c\u06cc \u0645\u0631\u0648\u0631\u06af\u0631 \u0622\u0631\u0646\u0627 \u0628\u0633\u062a\u0647 \u0648 \u0645\u0648\u062a\u0648\u0631 \u0645\u062a\u0648\u0642\u0641 \u0645\u06cc\u200c\u0634\u0648\u062f.'
        Remembered  = Tx '\u062b\u0628\u062a \u0634\u062f: \u0627\u06cc\u0646 \u067e\u0631\u0648\u06a9\u0633\u06cc \u062f\u0641\u0639\u0647\u200c\u06cc \u0628\u0639\u062f \u0627\u0648\u0644\u06cc\u0646 \u06af\u0632\u06cc\u0646\u0647 \u0627\u0633\u062a.'
        KeepAsk     = Tx '\u067e\u0646\u062c\u0631\u0647\u200c\u06cc \u0645\u0631\u0648\u0631\u06af\u0631 \u0622\u0631\u0646\u0627 \u0628\u0627\u0632 \u0627\u0633\u062a. \u0628\u0627\u0632 \u0628\u0645\u0627\u0646\u062f \u0648 \u0641\u0642\u0637 \u0633\u0631\u0648\u0631 \u0639\u0648\u0636 \u0634\u0648\u062f\u061f\n\n\u0628\u0644\u0647 = \u067e\u0646\u062c\u0631\u0647 \u0628\u0627\u0632 \u0645\u06cc\u200c\u0645\u0627\u0646\u062f\n\u062e\u06cc\u0631 = \u067e\u0646\u062c\u0631\u0647 \u0628\u0633\u062a\u0647 \u0648 \u0628\u0627 \u0633\u0631\u0648\u0631 \u062c\u062f\u06cc\u062f \u062f\u0648\u0628\u0627\u0631\u0647 \u0628\u0627\u0632 \u0645\u06cc\u200c\u0634\u0648\u062f\n\u0644\u063a\u0648 = \u0633\u0631\u0648\u0631 \u0639\u0648\u0636 \u0646\u0634\u0648\u062f'
        CloseOld    = Tx '\u0627\u06cc\u0646 \u067e\u0646\u062c\u0631\u0647\u200c\u06cc \u0645\u0631\u0648\u0631\u06af\u0631 \u0645\u0633\u062a\u0642\u06cc\u0645 \u0628\u0647 \u067e\u0631\u0648\u06a9\u0633\u06cc \u0648\u0635\u0644 \u0627\u0633\u062a \u0648 \u0646\u0645\u06cc\u200c\u0634\u0648\u062f \u0633\u0631\u0648\u0631\u0634 \u0631\u0627 \u0632\u06cc\u0631 \u0622\u0646 \u0639\u0648\u0636 \u06a9\u0631\u062f. \u0628\u0633\u062a\u0647 \u0648 \u0628\u0627 \u0633\u0631\u0648\u0631 \u062c\u062f\u06cc\u062f \u062f\u0648\u0628\u0627\u0631\u0647 \u0628\u0627\u0632 \u0634\u0648\u062f\u061f'
        ReopenAsk   = Tx '\u0627\u06cc\u0646 \u067e\u0631\u0648\u06a9\u0633\u06cc \u0631\u0627 \u0646\u0634\u062f \u0632\u06cc\u0631 \u067e\u0646\u062c\u0631\u0647\u200c\u06cc \u0628\u0627\u0632 \u06af\u0630\u0627\u0634\u062a. \u067e\u0646\u062c\u0631\u0647 \u0628\u0633\u062a\u0647 \u0648 \u0628\u0627 \u0647\u0645\u06cc\u0646 \u067e\u0631\u0648\u06a9\u0633\u06cc \u062f\u0648\u0628\u0627\u0631\u0647 \u0628\u0627\u0632 \u0634\u0648\u062f\u061f'
        Switched    = Tx '\u0633\u0631\u0648\u0631 \u0639\u0648\u0636 \u0634\u062f \u0648 \u067e\u0646\u062c\u0631\u0647\u200c\u06cc \u0645\u0631\u0648\u0631\u06af\u0631 \u0628\u0627\u0632 \u0645\u0627\u0646\u062f. \u0635\u0641\u062d\u0647 \u0631\u0627 \u062a\u0627\u0632\u0647 \u06a9\u0646\u06cc\u062f (F5).'
        WindowOffline = Tx '\u067e\u0646\u062c\u0631\u0647\u200c\u06cc \u0645\u0631\u0648\u0631\u06af\u0631 \u0628\u0627\u0632 \u0645\u0627\u0646\u062f\u0647\u060c \u0648\u0644\u06cc \u0628\u0647 \u0633\u0631\u0648\u0631\u06cc \u0648\u0635\u0644 \u0646\u06cc\u0633\u062a. \u06cc\u06a9 \u0633\u0631\u0648\u0631 \u0631\u0627 \u0648\u0635\u0644 \u06a9\u0646\u06cc\u062f.'
        CancelKeepTip = Tx '\u0648\u0635\u0644 \u0634\u062f\u0646 \u0644\u063a\u0648 \u0645\u06cc\u200c\u0634\u0648\u062f \u0648 \u067e\u0646\u062c\u0631\u0647\u200c\u06cc \u0645\u0631\u0648\u0631\u06af\u0631 \u0628\u0627\u0632 \u0645\u06cc\u200c\u0645\u0627\u0646\u062f.'
        LocReopen   = Tx '\u0645\u0648\u0642\u0639\u06cc\u062a \u0645\u06a9\u0627\u0646\u06cc \u0627\u06cc\u0646 \u067e\u0646\u062c\u0631\u0647 \u0628\u0627 \u0633\u0631\u0648\u0631 \u062c\u062f\u06cc\u062f \u0628\u0647\u200c\u0631\u0648\u0632 \u0646\u0645\u06cc\u200c\u0634\u0648\u062f\u061b \u0628\u0631\u0627\u06cc \u0622\u0646\u060c \u067e\u0646\u062c\u0631\u0647 \u0631\u0627 \u0628\u0628\u0646\u062f\u06cc\u062f \u0648 \u062f\u0648\u0628\u0627\u0631\u0647 \u0648\u0635\u0644 \u0634\u0648\u06cc\u062f.'
        V2FailAsk   = Tx '\u0627\u06cc\u0646 \u0633\u0631\u0648\u0631 V2Ray \u0631\u0627\u0647 \u0646\u06cc\u0641\u062a\u0627\u062f. \u0645\u0648\u0631\u062f \u0628\u0639\u062f\u06cc \u0627\u0645\u062a\u062d\u0627\u0646 \u0634\u0648\u062f\u061f'
        InfoFailAsk = Tx '\u0627\u06cc\u0646 \u067e\u0631\u0648\u06a9\u0633\u06cc \u062f\u0631 \u0628\u0631\u0631\u0633\u06cc \u0627\u062a\u0635\u0627\u0644 \u0631\u062f \u0634\u062f (\u062c\u0632\u0626\u06cc\u0627\u062a \u062f\u0631 \u0628\u0631\u06af\u0647\u200c\u06cc \u00ab\u06af\u0632\u0627\u0631\u0634\u00bb).\n\n\u0628\u0644\u0647 = \u0627\u0645\u062a\u062d\u0627\u0646 \u0645\u0648\u0631\u062f \u0628\u0639\u062f\u06cc\n\u062e\u06cc\u0631 = \u0645\u0631\u0648\u0631\u06af\u0631 \u0628\u0627 \u0647\u0645\u06cc\u0646 \u0628\u0627\u0632 \u0634\u0648\u062f\n\u0644\u063a\u0648 = \u0627\u0646\u0635\u0631\u0627\u0641'
        InfoFailKeep = Tx '\u0627\u06cc\u0646 \u067e\u0631\u0648\u06a9\u0633\u06cc \u062f\u0631 \u0628\u0631\u0631\u0633\u06cc \u0627\u062a\u0635\u0627\u0644 \u0631\u062f \u0634\u062f (\u062c\u0632\u0626\u06cc\u0627\u062a \u062f\u0631 \u0628\u0631\u06af\u0647\u200c\u06cc \u00ab\u06af\u0632\u0627\u0631\u0634\u00bb).\n\n\u0628\u0644\u0647 = \u0627\u0645\u062a\u062d\u0627\u0646 \u0645\u0648\u0631\u062f \u0628\u0639\u062f\u06cc\n\u062e\u06cc\u0631 = \u067e\u0646\u062c\u0631\u0647 \u0628\u0627 \u0647\u0645\u06cc\u0646 \u0627\u062f\u0627\u0645\u0647 \u062f\u0647\u062f\n\u0644\u063a\u0648 = \u0642\u0637\u0639 \u0627\u062a\u0635\u0627\u0644 (\u067e\u0646\u062c\u0631\u0647 \u0628\u0627\u0632 \u0645\u06cc\u200c\u0645\u0627\u0646\u062f)'
        NoMoreAsk   = Tx '\u0645\u0648\u0631\u062f \u062f\u06cc\u06af\u0631\u06cc \u062f\u0631 \u0641\u0647\u0631\u0633\u062a \u0646\u06cc\u0633\u062a. \u0627\u0633\u06a9\u0646 \u062a\u0627\u0632\u0647 \u0627\u0646\u062c\u0627\u0645 \u0634\u0648\u062f\u061f'
        NoLast      = Tx '\u0647\u0646\u0648\u0632 \u0627\u062a\u0635\u0627\u0644 \u0642\u0628\u0644\u06cc \u0648\u062c\u0648\u062f \u0646\u062f\u0627\u0631\u062f. \u00ab\u0627\u062a\u0635\u0627\u0644 \u0633\u0631\u06cc\u0639\u00bb \u06cc\u0627 \u00ab\u0627\u0633\u06a9\u0646\u00bb \u0631\u0627 \u0628\u0632\u0646\u06cc\u062f.'
        NoBrowser   = Tx '\u0645\u0631\u0648\u0631\u06af\u0631\u06cc \u067e\u06cc\u062f\u0627 \u0646\u0634\u062f.'
        DiagStarted = Tx '\u0639\u06cc\u0628\u200c\u06cc\u0627\u0628\u06cc \u0634\u0631\u0648\u0639 \u0634\u062f\u061b \u0646\u062a\u06cc\u062c\u0647 \u062f\u0631 \u0628\u0631\u06af\u0647\u200c\u06cc \u00ab\u06af\u0632\u0627\u0631\u0634\u00bb.'
        LocOk       = Tx '\u0645\u0648\u0642\u0639\u06cc\u062a \u0645\u0631\u0648\u0631\u06af\u0631 \u0645\u0637\u0627\u0628\u0642 \u067e\u0631\u0648\u06a9\u0633\u06cc \u0634\u062f: {0}\u060c {1} (\u0645\u0646\u0637\u0642\u0647\u200c\u06cc \u0632\u0645\u0627\u0646\u06cc {2})'
        LocFail     = Tx '\u062a\u0646\u0638\u06cc\u0645 \u0645\u0648\u0642\u0639\u06cc\u062a \u0627\u0646\u062c\u0627\u0645 \u0646\u0634\u062f: {0}'
        LocUnknown  = Tx '\u062a\u063a\u06cc\u06cc\u0631 \u0645\u0648\u0642\u0639\u06cc\u062a \u0645\u0631\u0648\u0631\u06af\u0631 \u062a\u0623\u06cc\u06cc\u062f \u0646\u0634\u062f (\u0645\u0631\u0648\u0631\u06af\u0631 \u0639\u0627\u062f\u06cc \u06a9\u0627\u0631 \u0645\u06cc\u200c\u06a9\u0646\u062f).'
        LocNeedsPs  = Tx '\u062a\u0646\u0638\u06cc\u0645 \u0645\u0648\u0642\u0639\u06cc\u062a \u0645\u0631\u0648\u0631\u06af\u0631 \u0628\u0647 PowerShell 5 \u0646\u06cc\u0627\u0632 \u062f\u0627\u0631\u062f (\u062f\u0631 \u0648\u06cc\u0646\u062f\u0648\u0632 \u06f7 \u0628\u0633\u062a\u0647\u200c\u06cc WMF 5.1).'
        TabResults  = Tx '\u0646\u062a\u0627\u06cc\u062c'
        TabSaved    = Tx '\u0630\u062e\u06cc\u0631\u0647\u200c\u0634\u062f\u0647\u200c\u0647\u0627 ({0})'
        TabMine     = Tx '\u0633\u0631\u0648\u0631\u0647\u0627\u06cc \u0645\u0646'
        TabSettings = Tx '\u062a\u0646\u0638\u06cc\u0645\u0627\u062a'
        TabLog      = Tx '\u06af\u0632\u0627\u0631\u0634'
        SavedConnect = Tx '\u0627\u062a\u0635\u0627\u0644'
        SavedOpen   = Tx '\u0628\u0627\u0632 \u06a9\u0631\u062f\u0646 \u0641\u0627\u06cc\u0644'
        SavedReload = Tx '\u062a\u0627\u0632\u0647\u200c\u0633\u0627\u0632\u06cc'
        SavedFile   = Tx '\u0641\u0627\u06cc\u0644 \u0630\u062e\u06cc\u0631\u0647:'
        MineHelp    = Tx '\u0644\u06cc\u0646\u06a9\u200c\u0647\u0627\u06cc V2Ray \u062e\u0648\u062f\u062a\u0627\u0646 \u0631\u0627 \u0627\u06cc\u0646\u062c\u0627 \u0628\u0686\u0633\u0628\u0627\u0646\u06cc\u062f (vless\u060c vmess\u060c trojan\u060c ss\u060c hysteria2\u061b \u0647\u0631 \u062e\u0637 \u06cc\u06a9 \u0644\u06cc\u0646\u06a9). \u0627\u06cc\u0646\u200c\u0647\u0627 \u0642\u0628\u0644 \u0627\u0632 \u0647\u0645\u0647 \u062a\u0633\u062a \u0645\u06cc\u200c\u0634\u0648\u0646\u062f.'
        Save        = Tx '\u0630\u062e\u06cc\u0631\u0647'
        MineSaved   = Tx '{0} \u0644\u06cc\u0646\u06a9 \u0630\u062e\u06cc\u0631\u0647 \u0634\u062f.'
        MineBad     = Tx '{0} \u0644\u06cc\u0646\u06a9 \u0642\u0627\u0628\u0644 \u0627\u0633\u062a\u0641\u0627\u062f\u0647 \u0646\u0628\u0648\u062f (\u0646\u0627\u0642\u0635 \u06cc\u0627 \u0646\u0648\u0639\u0634 \u067e\u0634\u062a\u06cc\u0628\u0627\u0646\u06cc \u0646\u0645\u06cc\u200c\u0634\u0648\u062f).'
        SaveError   = Tx '\u0641\u0627\u06cc\u0644 \u0630\u062e\u06cc\u0631\u0647 \u0646\u0634\u062f: {0}'
        SetLoc      = Tx '\u0645\u0648\u0642\u0639\u06cc\u062a \u0645\u06a9\u0627\u0646\u06cc \u0645\u0631\u0648\u0631\u06af\u0631:'
        SetLocMatch = Tx '\u0645\u062b\u0644 \u0645\u062d\u0644 \u067e\u0631\u0648\u06a9\u0633\u06cc \u0634\u0648\u062f (GPS \u0648 \u0645\u0646\u0637\u0642\u0647\u200c\u06cc \u0632\u0645\u0627\u0646\u06cc)'
        SetScope    = Tx '\u0645\u062d\u062f\u0648\u062f\u0647:'
        ScopeBrowser = Tx '\u0641\u0642\u0637 \u0645\u0631\u0648\u0631\u06af\u0631 (\u067e\u06cc\u0634\u0646\u0647\u0627\u062f\u06cc)'
        ScopeWindows = Tx '\u06a9\u0644 \u0648\u06cc\u0646\u062f\u0648\u0632'
        ScopeAsk    = Tx '\u062f\u0631 \u0627\u06cc\u0646 \u062d\u0627\u0644\u062a \u0645\u0646\u0637\u0642\u0647\u200c\u06cc \u0632\u0645\u0627\u0646\u06cc \u0648 \u06a9\u0634\u0648\u0631 \u06a9\u0644 \u0648\u06cc\u0646\u062f\u0648\u0632 \u0647\u0645 \u0639\u0648\u0636 \u0645\u06cc\u200c\u0634\u0648\u062f \u0648 \u0628\u0639\u062f \u0627\u0632 \u0628\u0633\u062a\u0646 \u0645\u0631\u0648\u0631\u06af\u0631 \u0628\u0631\u0645\u06cc\u200c\u06af\u0631\u062f\u062f. \u0628\u0631\u0627\u06cc \u062a\u063a\u06cc\u06cc\u0631 \u0645\u0646\u0637\u0642\u0647\u200c\u06cc \u0632\u0645\u0627\u0646\u06cc \u0628\u0627\u06cc\u062f \u0641\u0627\u06cc\u0644 \u0631\u0627 \u0628\u0627 Run as administrator \u0627\u062c\u0631\u0627 \u06a9\u0646\u06cc\u062f.\n\n\u0627\u062f\u0627\u0645\u0647 \u0645\u06cc\u200c\u062f\u0647\u06cc\u062f\u061f'
        SetCountry  = Tx '\u06a9\u0634\u0648\u0631 \u067e\u0631\u0648\u06a9\u0633\u06cc:'
        AnyCountry  = Tx '\u0647\u0631 \u06a9\u0634\u0648\u0631\u06cc'
        CountryHelp = Tx '\u0645\u06cc\u200c\u062a\u0648\u0627\u0646\u06cc\u062f \u06a9\u062f \u062f\u0648 \u062d\u0631\u0641\u06cc \u06a9\u0634\u0648\u0631 \u0631\u0627 \u0647\u0645 \u062a\u0627\u06cc\u067e \u06a9\u0646\u06cc\u062f.'
        SetExcl     = Tx '\u067e\u0631\u0648\u06a9\u0633\u06cc\u200c\u0647\u0627\u06cc \u062f\u0627\u062e\u0644 \u0627\u06cc\u0631\u0627\u0646\u060c \u0686\u06cc\u0646 \u0648 \u06a9\u0631\u0647\u200c\u06cc \u0634\u0645\u0627\u0644\u06cc \u0631\u062f \u0634\u0648\u0646\u062f (\u0633\u0627\u06cc\u062a\u200c\u0647\u0627 \u0622\u0646\u062c\u0627 \u0647\u0645 \u0641\u06cc\u0644\u062a\u0631\u0646\u062f)'
        DefTitle    = Tx '\u062f\u06cc\u0641\u0646\u062f\u0631 \u0648\u06cc\u0646\u062f\u0648\u0632:'
        DefBtn      = Tx '\u0627\u0636\u0627\u0641\u0647 \u06a9\u0631\u062f\u0646 \u0627\u0633\u062a\u062b\u0646\u0627'
        DefBtnTip   = Tx '\u0628\u0647 \u0648\u06cc\u0646\u062f\u0648\u0632 \u0645\u06cc\u200c\u06af\u0648\u06cc\u062f \u067e\u0648\u0634\u0647\u0654 \u0628\u0631\u0646\u0627\u0645\u0647\u060c \u062e\u0648\u062f \u0647\u0645\u06cc\u0646 \u0641\u0627\u06cc\u0644 \u0648 xray.exe \u0631\u0627 \u062d\u0630\u0641 \u0646\u06a9\u0646\u062f. \u06cc\u06a9 \u0628\u0627\u0631 \u067e\u0646\u062c\u0631\u0647\u0654 \u062a\u0623\u06cc\u06cc\u062f \u0648\u06cc\u0646\u062f\u0648\u0632 \u0628\u0627\u0632 \u0645\u06cc\u200c\u0634\u0648\u062f.'
        DefOn       = Tx '\u0627\u0633\u062a\u062b\u0646\u0627 \u062b\u0628\u062a \u0634\u062f\u0647 - \u062f\u06cc\u0641\u0646\u062f\u0631 \u067e\u0627\u06a9 \u0646\u0645\u06cc\u200c\u06a9\u0646\u062f'
        DefOff      = Tx '\u0627\u0633\u062a\u062b\u0646\u0627 \u062b\u0628\u062a \u0646\u0634\u062f\u0647 - \u062f\u06cc\u0641\u0646\u062f\u0631 \u0645\u0645\u06a9\u0646 \u0627\u0633\u062a \u067e\u0627\u06a9 \u06a9\u0646\u062f'
        DefNA       = Tx '\u062f\u06cc\u0641\u0646\u062f\u0631 \u0631\u0648\u06cc \u0627\u06cc\u0646 \u0648\u06cc\u0646\u062f\u0648\u0632 \u062f\u0631 \u062f\u0633\u062a\u0631\u0633 \u0646\u06cc\u0633\u062a'
        DefAlready  = Tx '\u0642\u0628\u0644\u0627\u064b \u0627\u0633\u062a\u062b\u0646\u0627 \u062b\u0628\u062a \u0634\u062f\u0647 \u0627\u0633\u062a.'
        DefAsk      = Tx '\u0648\u06cc\u0646\u062f\u0648\u0632 (\u062f\u06cc\u0641\u0646\u062f\u0631) \u0645\u0645\u06a9\u0646 \u0627\u0633\u062a \u0641\u0627\u06cc\u0644\u200c\u0647\u0627\u06cc \u0627\u06cc\u0646 \u0628\u0631\u0646\u0627\u0645\u0647 \u0648 xray.exe \u0631\u0627 \u062d\u0630\u0641 \u06a9\u0646\u062f \u0648 \u0628\u0631\u0646\u0627\u0645\u0647 \u0627\u0632 \u06a9\u0627\u0631 \u0628\u06cc\u0641\u062a\u062f.\n\n\u0627\u0633\u062a\u062b\u0646\u0627 \u0627\u0636\u0627\u0641\u0647 \u0634\u0648\u062f \u062a\u0627 \u067e\u0627\u06a9 \u0646\u06a9\u0646\u062f\u061f (\u06cc\u06a9 \u067e\u0646\u062c\u0631\u0647\u0654 \u062a\u0623\u06cc\u06cc\u062f \u0648\u06cc\u0646\u062f\u0648\u0632 \u0628\u0627\u0632 \u0645\u06cc\u200c\u0634\u0648\u062f - \u00ab\u0628\u0644\u0647\u00bb \u0631\u0627 \u0628\u0632\u0646\u06cc\u062f.)'
        DefOk       = Tx '\u0627\u0633\u062a\u062b\u0646\u0627 \u0627\u0636\u0627\u0641\u0647 \u0634\u062f\u061b \u062f\u06cc\u0641\u0646\u062f\u0631 \u062f\u06cc\u06af\u0631 \u0627\u06cc\u0646 \u0641\u0627\u06cc\u0644\u200c\u0647\u0627 \u0631\u0627 \u062d\u0630\u0641 \u0646\u0645\u06cc\u200c\u06a9\u0646\u062f.'
        DefNo       = Tx '\u0627\u0633\u062a\u062b\u0646\u0627 \u0627\u0636\u0627\u0641\u0647 \u0646\u0634\u062f. \u062f\u0633\u062a\u06cc: \u0627\u0645\u0646\u06cc\u062a \u0648\u06cc\u0646\u062f\u0648\u0632 - \u062d\u0641\u0627\u0638\u062a \u062f\u0631 \u0628\u0631\u0627\u0628\u0631 \u0648\u06cc\u0631\u0648\u0633 - \u0645\u062f\u06cc\u0631\u06cc\u062a \u062a\u0646\u0638\u06cc\u0645\u0627\u062a - \u0627\u0633\u062a\u062b\u0646\u0627\u0647\u0627\u061b \u067e\u0648\u0634\u0647\u0654 \u0628\u0631\u0646\u0627\u0645\u0647 \u0648 xray.exe \u0631\u0627 \u0648\u0627\u0631\u062f \u06a9\u0646\u06cc\u062f.'
        DefNoS      = Tx '\u0627\u0633\u062a\u062b\u0646\u0627 \u0627\u0636\u0627\u0641\u0647 \u0646\u0634\u062f'
        DefCancel   = Tx '\u062a\u0623\u06cc\u06cc\u062f \u0648\u06cc\u0646\u062f\u0648\u0632 \u0644\u063a\u0648 \u0634\u062f. \u0647\u0631 \u0648\u0642\u062a \u062e\u0648\u0627\u0633\u062a\u06cc\u062f\u060c \u0627\u0632 \u0647\u0645\u06cc\u0646 \u062f\u06a9\u0645\u0647 \u062f\u0648\u0628\u0627\u0631\u0647 \u0627\u0645\u062a\u062d\u0627\u0646 \u06a9\u0646\u06cc\u062f.'
        DefLater    = Tx '\u0628\u0627\u0634\u0647\u061b \u0628\u0639\u062f\u0627\u064b \u0645\u06cc\u200c\u062a\u0648\u0627\u0646\u06cc\u062f \u0627\u0632 \u0628\u0631\u06af\u0647\u0654 \u00ab\u062a\u0646\u0638\u06cc\u0645\u0627\u062a\u00bb \u062f\u06a9\u0645\u0647\u0654 \u0627\u0633\u062a\u062b\u0646\u0627 \u0631\u0627 \u0628\u0632\u0646\u06cc\u062f.'
        DefLog      = Tx '\u062f\u06cc\u0641\u0646\u062f\u0631 \u0627\u0633\u062a\u062b\u0646\u0627\u06cc \u0627\u06cc\u0646 \u0628\u0631\u0646\u0627\u0645\u0647 \u0631\u0627 \u0646\u062f\u0627\u0631\u062f \u0648 \u0645\u0645\u06a9\u0646 \u0627\u0633\u062a \u0641\u0627\u06cc\u0644\u200c\u0647\u0627 \u0631\u0627 \u062d\u0630\u0641 \u06a9\u0646\u062f.'
        OpenBrowser = Tx '\u0628\u0627\u0632 \u06a9\u0631\u062f\u0646 \u0645\u0631\u0648\u0631\u06af\u0631'
        OpenBrowserTip= Tx '\u0647\u0645\u0627\u0646 \u0645\u0631\u0648\u0631\u06af\u0631 \u0631\u0627 \u0628\u0627 \u0647\u0645\u0627\u0646 \u067e\u0631\u0648\u06a9\u0633\u06cc \u062f\u0648\u0628\u0627\u0631\u0647 \u0628\u0627\u0632 \u0645\u06cc\u200c\u06a9\u0646\u062f'
        BrowserClosed= Tx '\u0645\u0631\u0648\u0631\u06af\u0631 \u0628\u0633\u062a\u0647 \u0634\u062f \u2014 \u062f\u06a9\u0645\u0647\u0654 \u00ab\u0628\u0627\u0632 \u06a9\u0631\u062f\u0646 \u0645\u0631\u0648\u0631\u06af\u0631\u00bb \u0631\u0627 \u0628\u0632\u0646\u06cc\u062f \u062a\u0627 \u062f\u0648\u0628\u0627\u0631\u0647 \u0628\u0627\u0632 \u0634\u0648\u062f.'
        CloseAsk    = Tx '\u062c\u0633\u062a\u062c\u0648 \u0647\u0646\u0648\u0632 \u062f\u0631 \u062d\u0627\u0644 \u0627\u062c\u0631\u0627\u0633\u062a. \u0645\u062a\u0648\u0642\u0641 \u0634\u0648\u062f \u0648 \u0628\u0631\u0646\u0627\u0645\u0647 \u0628\u0633\u062a\u0647 \u0634\u0648\u062f\u061f'
        AlreadyOpen = Tx '\u0628\u0631\u0646\u0627\u0645\u0647 \u0627\u0632 \u0642\u0628\u0644 \u0628\u0627\u0632 \u0627\u0633\u062a.'
        TextMenu    = Tx '\u0645\u0646\u0648\u06cc \u0645\u062a\u0646\u06cc \u0642\u062f\u06cc\u0645\u06cc'  # old text menu
        TextMenuTip = Tx '\u067e\u0646\u062c\u0631\u0647 \u0628\u0633\u062a\u0647 \u0645\u06cc\u200c\u0634\u0648\u062f \u0648 \u0647\u0645\u0627\u0646 \u0645\u0646\u0648\u06cc \u0645\u062a\u0646\u06cc \u0646\u0633\u062e\u0647\u200c\u06cc \u0642\u0628\u0644 \u0628\u0627\u0632 \u0645\u06cc\u200c\u0634\u0648\u062f.'
        ConnRunning = Tx '\u0633\u0631\u0648\u0631 \u0641\u0639\u0644\u06CC: {0}'
        CurrentServerTip = Tx '\u0633\u0631\u0648\u0631 \u0641\u0639\u0644\u06CC: {0} \u2014 \u0622\u062F\u0631\u0633: {1}'
        InfoLine    = Tx '\u0645\u062d\u0644 \u062e\u0631\u0648\u062c: {0}     \u067e\u06cc\u0646\u06af: {1}     \u0633\u0631\u0639\u062a: {2}'
        NotMeasured = Tx '\u0627\u0646\u062f\u0627\u0632\u0647\u200c\u06af\u06cc\u0631\u06cc \u0646\u0634\u062f'
        SReal       = Tx '\u0635\u0641\u062d\u0647\u200c\u06cc \u0648\u0627\u0642\u0639\u06cc \u0628\u0627\u0632 \u0634\u062f'
        SReceived   = Tx '\u0635\u0641\u062d\u0647 \u0631\u0633\u06cc\u062f'
        SAnswers    = Tx '\u062c\u0648\u0627\u0628 \u0645\u06cc\u200c\u062f\u0647\u062f\u060c \u0635\u0641\u062d\u0647 \u062a\u0623\u06cc\u06cc\u062f \u0646\u0634\u062f'
        SBlocked    = Tx '\u0635\u0641\u062d\u0647\u200c\u06cc \u0645\u0633\u062f\u0648\u062f \u06cc\u0627 \u06a9\u067e\u0686\u0627'
        SUnreach    = Tx '\u0633\u0627\u06cc\u062a \u0627\u0632 \u0622\u0646 \u0628\u0627\u0632 \u0646\u0645\u06cc\u200c\u0634\u0648\u062f'
        SNoHttps    = Tx '\u062c\u0648\u0627\u0628 HTTPS \u0646\u062f\u0627\u062f'
        SBrowser    = Tx '\u062f\u0631 \u0645\u0631\u0648\u0631\u06af\u0631 \u0628\u0627\u0632 \u0634\u062f'
        SFailed     = Tx '\u062f\u0631 \u0645\u0631\u0648\u0631\u06af\u0631 \u0628\u0627\u0632 \u0646\u0634\u062f'
        SUnstable   = Tx '\u0646\u0627\u067e\u0627\u06cc\u062f\u0627\u0631'
        SSlowPage   = Tx '\u0635\u0641\u062d\u0647 \u06a9\u0646\u062f'
        TabSearch   = Tx '\u062a\u0646\u0638\u06cc\u0645\u0627\u062a \u062c\u0633\u062a\u062c\u0648'
        ScanWhat    = Tx '\u0686\u0647 \u0686\u06cc\u0632\u06cc \u0627\u0633\u06a9\u0646 \u0634\u0648\u062f:'
        ScanProto   = Tx '\u0646\u0648\u0639 V2Ray:'
        ScanLists   = Tx '\u0641\u0647\u0631\u0633\u062a\u200c\u0647\u0627\u06cc V2Ray:'
        ScanIran    = Tx '\u0645\u062e\u0635\u0648\u0635 \u0627\u06cc\u0631\u0627\u0646'
        ScanBig     = Tx '\u0641\u0647\u0631\u0633\u062a\u200c\u0647\u0627\u06cc \u0628\u0632\u0631\u06af \u062f\u06cc\u06af\u0631'
        ScanOwn     = Tx '\u0633\u0631\u0648\u0631\u0647\u0627\u06cc \u0645\u0646'
        ScanProxy   = Tx 'HTTP \u0648 SOCKS:'
        ScanClassic = Tx '\u062f\u0631 \u00ab\u0627\u0633\u06a9\u0646\u00bb\u060c \u062d\u062a\u06cc \u0648\u0642\u062a\u06cc V2Ray \u0633\u0627\u0644\u0645 \u067e\u06cc\u062f\u0627 \u0634\u062f \u0647\u0645 \u062a\u0633\u062a \u0634\u0648\u0646\u062f'
        ScanAll     = Tx '\u0647\u0645\u0647 \u062a\u06cc\u06a9 \u0628\u062e\u0648\u0631\u0646\u062f'
        ScanHint    = Tx '\u062a\u063a\u06cc\u06cc\u0631\u0647\u0627 \u0627\u0632 \u062c\u0633\u062a\u062c\u0648\u06cc \u0628\u0639\u062f\u06cc \u0627\u0639\u0645\u0627\u0644 \u0645\u06cc\u200c\u0634\u0648\u0646\u062f.'
        ScanNone    = Tx '\u062f\u0633\u062a\u200c\u06a9\u0645 \u06cc\u06a9\u06cc \u0628\u0627\u06cc\u062f \u062a\u06cc\u06a9 \u062f\u0627\u0634\u062a\u0647 \u0628\u0627\u0634\u062f.'
        ScanOnly    = Tx '\u062c\u0633\u062a\u062c\u0648 \u0641\u0642\u0637 \u062f\u0631: {0}'
        ScanPart    = Tx '\u0628\u062e\u0634\u06cc \u0627\u0632 V2Ray \u062e\u0627\u0645\u0648\u0634 \u0627\u0633\u062a'
        ScanNoSaved = Tx '\u0647\u06cc\u0686 \u0633\u0631\u0648\u0631 \u0630\u062e\u06cc\u0631\u0647\u200c\u0634\u062f\u0647\u200c\u0627\u06cc \u0628\u0627 \u00ab\u062a\u0646\u0638\u06cc\u0645\u0627\u062a \u062c\u0633\u062a\u062c\u0648\u00bb (\u0646\u0648\u0639 \u0648 \u06a9\u0634\u0648\u0631) \u062c\u0648\u0631 \u0646\u06cc\u0633\u062a.'
        ScanNotFound= Tx '\u0641\u0642\u0637 \u0645\u0648\u0627\u0631\u062f \u062a\u06cc\u06a9\u200c\u062e\u0648\u0631\u062f\u0647 \u062f\u0631 \u00ab\u062a\u0646\u0638\u06cc\u0645\u0627\u062a \u062c\u0633\u062a\u062c\u0648\u00bb \u0627\u0633\u06a9\u0646 \u0634\u062f\u0646\u062f.'
        Countries   = Tx 'US \u0622\u0645\u0631\u06cc\u06a9\u0627|DE \u0622\u0644\u0645\u0627\u0646|NL \u0647\u0644\u0646\u062f|GB \u0627\u0646\u06af\u0644\u0633\u062a\u0627\u0646|FR \u0641\u0631\u0627\u0646\u0633\u0647|CA \u06a9\u0627\u0646\u0627\u062f\u0627|JP \u0698\u0627\u067e\u0646|SG \u0633\u0646\u06af\u0627\u067e\u0648\u0631|TR \u062a\u0631\u06a9\u06cc\u0647|AE \u0627\u0645\u0627\u0631\u0627\u062a|FI \u0641\u0646\u0644\u0627\u0646\u062f|SE \u0633\u0648\u0626\u062f|PL \u0644\u0647\u0633\u062a\u0627\u0646|CH \u0633\u0648\u0626\u06cc\u0633|IN \u0647\u0646\u062f|BR \u0628\u0631\u0632\u06cc\u0644'
    }
}

# the engine describes a result in English; the table shows it in Persian
function Get-UiStatus([string]$status) {
    if (-not $status) { return '' }
    $u = $script:UiText
    $sep = ([string][char]0x060C) + ' '
    $t = $status -replace '^VERIFIED - .* really opened in a browser', $u.SBrowser -replace '^VERIFIED in a browser', $u.SBrowser
    $t = $t -replace '^Browser test failed( - )?', ($u.SFailed + ': ') -replace '^Blocked / challenge page', $u.SBlocked
    $t = $t -replace '^Answers, but .* is NOT reachable through it', $u.SUnreach -replace '^No HTTPS answer', $u.SNoHttps
    $t = $t -replace '^real .* page OK', $u.SReal -replace '^.* page received \(title not confirmed\)', $u.SReceived
    $t = $t -replace '^.* answers - page not confirmed', $u.SAnswers
    $t = $t -replace ',? *unstable$', ($sep + $u.SUnstable) -replace ',? *slow page', ($sep + $u.SSlowPage) -replace ', ', $sep
    $t = $t -replace ('^' + $sep), '' -replace ':\s*$', ''
    return ($t -replace '(\d+(?:\.\d+)?) ([KM]B/s)', (Format-Ltr '$1 $2'))
}

# "Germany  ping 80 ms  speed 2.1 Mbit/s" from the connection check, in Persian
function Get-UiInfo([string]$line) {
    $m = [regex]::Match($line, '^(.*?)\s+ping (.+?)\s+speed (.+)$')
    if (-not $m.Success) { return $line }
    $speed = $m.Groups[3].Value.Trim()
    if ($speed -eq 'not measured') { $speed = $script:UiText.NotMeasured }
    return ($script:UiText.InfoLine -f (Format-Ltr $m.Groups[1].Value.Trim()), (Format-Ltr $m.Groups[2].Value.Trim()), (Format-Ltr $speed))
}

# ---------------- small helpers ----------------
function Px([int]$n) { return [int][Math]::Round($n * $script:UiScale) }

function Get-FirstLine([string]$path) {
    if (-not $path -or -not (Test-Path $path)) { return '' }
    foreach ($l in @(Get-Content $path)) { $t = ([string]$l).Trim(); if ($t) { return $t } }
    return ''
}

function Get-LogColor([string]$name) {
    switch ($name) {
        'Red' { return [System.Drawing.Color]::FromArgb(255, 110, 110) }
        'Yellow' { return [System.Drawing.Color]::FromArgb(245, 215, 90) }
        'DarkYellow' { return [System.Drawing.Color]::FromArgb(200, 165, 60) }
        'Green' { return [System.Drawing.Color]::FromArgb(110, 220, 120) }
        'Cyan' { return [System.Drawing.Color]::FromArgb(100, 210, 230) }
        'DarkCyan' { return [System.Drawing.Color]::FromArgb(70, 160, 180) }
        'White' { return [System.Drawing.Color]::FromArgb(245, 245, 245) }
        'DarkGray' { return [System.Drawing.Color]::FromArgb(135, 135, 135) }
        'Black' { return [System.Drawing.Color]::FromArgb(110, 220, 120) }
    }
    return [System.Drawing.Color]::FromArgb(200, 200, 200)
}

function Add-Log([string]$text, [string]$color) {
    $box = $script:RtbLog
    if (-not $box) { return }
    if ($box.TextLength -gt 300000) { $box.Clear() }
    $box.SelectionStart = $box.TextLength
    $box.SelectionLength = 0
    $box.SelectionColor = Get-LogColor $color
    $box.AppendText($text + "`n")
    $script:LogDirty = $true
}

# new complete lines of a growing log file (the writer may be appending to it)
function Read-NewLines($job) {
    if (-not $job.Log -or -not (Test-Path $job.Log)) { return @() }
    $fs = $null
    try {
        $fs = [IO.File]::Open($job.Log, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
        if ($fs.Length -le $job.Pos) { return @() }
        [void]$fs.Seek($job.Pos, [IO.SeekOrigin]::Begin)
        $len = [int][Math]::Min($fs.Length - $job.Pos, 262144)
        $buf = New-Object byte[] $len
        $n = $fs.Read($buf, 0, $len)
        $last = [Array]::LastIndexOf($buf, [byte]10, $n - 1)
        if ($last -lt 0) { return @() }
        $job.Pos = $job.Pos + $last + 1
        return [Text.Encoding]::UTF8.GetString($buf, 0, $last).Split("`n")
    } catch { return @() }
    finally { if ($fs) { $fs.Close() } }
}

function Format-Arg([string]$a) {
    if ($a -match '^-[A-Za-z]+$') { return $a }
    return ('"' + (($a -replace '"', '\"') -replace '(\\+)$', '$1$1') + '"')
}

# start one engine mode hidden; its output goes to its own log file
function Start-Engine([string]$name, [array]$engineArgs, [string]$onExit) {
    $script:JobNo++
    # one set of files per run, so nothing old is ever read back
    $log = Join-Path $script:GuiDir ($name + '-' + $PID + '-' + $script:JobNo + '.log')
    foreach ($ext in @('', '.stop', '.classic', '.list', '.bad')) { Remove-Item ($log + $ext) -Force -ErrorAction SilentlyContinue }
    $all = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $ScriptPath) + $engineArgs +
        @('-WorkDir', $WorkDir, '-CurlPath', $CurlExe, '-SaveFile', [string]$SaveFile, '-ForGui', '-GuiLog', $log)
    $line = (@($all | ForEach-Object { Format-Arg ([string]$_) }) -join ' ')
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $script:PsExe
    $psi.Arguments = $line
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $p = [System.Diagnostics.Process]::Start($psi)
    $job = New-Object PSObject -Property @{ Name = $name; Proc = $p; Log = $log; Pos = [long]0; OnExit = $onExit }
    [void]$script:Jobs.Add($job)
    return $job
}

function Stop-UiJob($job) {
    if (-not $job) { return }
    try { if (-not $job.Proc.HasExited) { $job.Proc.Kill() } } catch {}
    [void]$script:Jobs.Remove($job)
}

function Show-Ask([string]$text, [string]$buttons) {
    if (-not $buttons) { $buttons = 'YesNo' }
    return [string][System.Windows.Forms.MessageBox]::Show($script:Frm, $text, $script:UiText.AppTitle, $buttons, 'Question', 'Button1', 'RightAlign, RtlReading')
}

# ---------------- v8.6: Windows Defender must not delete the program ----------------
# The window offers this once, the Settings tab has the same button. Windows
# asks for one confirmation (UAC) because only an administrator may add an
# exclusion. The same can be done by hand in Windows Security.
function Get-DefenderPaths {
    $p = @()
    if ($WorkDir) { $p += [string]$WorkDir }
    $self = [string]$env:ARENA_SELF
    if ($self) { $p += $self }
    $seen = @{}; $r = @()
    foreach ($x in $p) { if ($x) { $k = $x.ToLowerInvariant(); if (-not $seen.ContainsKey($k)) { $seen[$k] = 1; $r += $x } } }
    return $r
}

function Test-DefenderOn {
    try { $null = Get-MpPreference -ErrorAction Stop; return $true } catch { return $false }
}

# $true when every path the program uses is already on the exclusion list
function Test-DefenderExcluded {
    try {
        $pref = Get-MpPreference -ErrorAction Stop
        $have = @()
        foreach ($h in @($pref.ExclusionPath)) { if ($h) { $have += ([string]$h).TrimEnd('\') } }
        foreach ($p in @(Get-DefenderPaths)) {
            $full = $p
            try { $full = [IO.Path]::GetFullPath($p).TrimEnd('\') } catch {}
            $hit = $false
            foreach ($h in $have) {
                if ($full -ieq $h) { $hit = $true; break }
                if ($full.Length -gt $h.Length -and $full.StartsWith($h + '\', [StringComparison]::OrdinalIgnoreCase)) { $hit = $true; break }
            }
            if (-not $hit) { return $false }
        }
        return $true
    } catch { return $false }
}

function Get-DefenderAddCmd {
    $parts = @()
    foreach ($p in @(Get-DefenderPaths)) { $parts += ("Add-MpPreference -ExclusionPath '" + ([string]$p -replace "'", "''") + "'") }
    $parts += "Add-MpPreference -ExclusionProcess 'xray.exe'"
    return ($parts -join '; ')
}

# adds without asking Windows for more rights (works when already administrator)
function Add-DefenderDirect {
    $eap = $ErrorActionPreference
    $ErrorActionPreference = 'Stop'
    try { Invoke-Expression (Get-DefenderAddCmd); return (Test-DefenderExcluded) } catch { return $false } finally { $ErrorActionPreference = $eap }
}

# 'ok' = done, 'cancel' = the Windows confirmation was not given, 'fail' = refused
function Add-DefenderExclusions {
    if (Add-DefenderDirect) { return 'ok' }
    $cmd = '$ErrorActionPreference=''Stop''; ' + (Get-DefenderAddCmd)
    $enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($cmd))
    try {
        $null = Start-Process -FilePath 'powershell.exe' -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-EncodedCommand', $enc) -WindowStyle Hidden -Verb RunAs -PassThru -Wait
    } catch { return 'cancel' }
    if (Test-DefenderExcluded) { return 'ok' }
    return 'fail'
}

# the label of the Settings tab: registered / not / no Defender here
function Update-DefenderLabel {
    try {
        if (-not $script:DefState) {
            $on = Test-DefenderOn
            $ex = $false
            if ($on) { $ex = Test-DefenderExcluded }
            $script:DefState = @{ On = $on; Ex = $ex }
        }
        if ($script:LblDef) {
            $t = $script:UiText.DefNA; $c = $script:Look.Muted
            if ($script:DefState.On -and $script:DefState.Ex) { $t = $script:UiText.DefOn; $c = $script:Look.Green }
            elseif ($script:DefState.On) { $t = $script:UiText.DefOff; $c = $script:Look.Amber }
            $script:LblDef.Text = $t
            $script:LblDef.ForeColor = $c
        }
    } catch {}
}

# the button of the Settings tab (its click runs inside Invoke-UiAction)
function Defender-Click {
    $script:DefState = $null
    Update-DefenderLabel
    if (-not $script:DefState.On) { Set-UiStatus $script:UiText.DefNA; return }
    if ($script:DefState.Ex) { Set-UiStatus $script:UiText.DefAlready; return }
    $r = Add-DefenderExclusions
    $script:DefState = $null
    Update-DefenderLabel
    if ($r -eq 'ok') { Set-UiStatus $script:UiText.DefOk; Add-Log $script:UiText.DefOk 'Green' }
    elseif ($r -eq 'cancel') { Set-UiStatus $script:UiText.DefCancel; Add-Log $script:UiText.DefCancel 'Yellow' }
    else { Set-UiStatus $script:UiText.DefNoS; Add-Log $script:UiText.DefNo 'Yellow' }
}

# one-time offer at startup so Windows does not delete the files
function Defender-Startup {
    try {
        Update-DefenderLabel
        if (-not $script:DefState.On -or $script:DefState.Ex) { return }
        $self = [string]$env:ARENA_SELF
        if ($self -and [string]$script:Cfg.DEFASKSEEN -ieq $self) { return }
        Add-Log $script:UiText.DefLog 'Yellow'
        $ans = Show-Ask $script:UiText.DefAsk
        if ($self) { $script:Cfg.DEFASKSEEN = $self }
        if ($ans -eq 'Yes') {
            $r = Add-DefenderExclusions
            if ($r -eq 'ok') { Set-UiStatus $script:UiText.DefOk; Add-Log $script:UiText.DefOk 'Green' }
            elseif ($r -eq 'cancel') { Set-UiStatus $script:UiText.DefCancel; Add-Log $script:UiText.DefCancel 'Yellow' }
            else { Set-UiStatus $script:UiText.DefNoS; Add-Log $script:UiText.DefNo 'Yellow' }
        } else { Add-Log $script:UiText.DefLater 'DarkGray' }
        Save-UiSettings
        $script:DefState = $null
        Update-DefenderLabel
    } catch {}
}

# -Mode defender: what Windows Defender sees (printed for the checks)
function Defender-Report([bool]$tryAdd) {
    $on = Test-DefenderOn
    $s = 'no'; if ($on) { $s = 'yes' }
    Write-Host ('defender: on=' + $s)
    $ex = $false; if ($on) { $ex = Test-DefenderExcluded }
    $s = 'no'; if ($ex) { $s = 'yes' }
    Write-Host ('defender: excluded=' + $s)
    $paths = @(Get-DefenderPaths)
    Write-Host ('defender: paths=' + $paths.Count)
    foreach ($p in $paths) { Write-Host ('defender: path=' + $p) }
    if ($tryAdd) {
        $ok = $false
        if ($on) { $ok = Add-DefenderDirect }
        $s = 'no'; if ($ok) { $s = 'ok' }
        Write-Host ('defender: add=' + $s)
    }
}
function Show-Note([string]$text) {
    if (-not $script:Frm) { [void][System.Windows.Forms.MessageBox]::Show($text, $script:UiText.AppTitle, 'OK', 'Information', 'Button1', 'RightAlign, RtlReading'); return }
    [void][System.Windows.Forms.MessageBox]::Show($script:Frm, $text, $script:UiText.AppTitle, 'OK', 'Information', 'Button1', 'RightAlign, RtlReading')
}

# ---------------- settings (same file as the text menu) ----------------
function Read-UiSettings {
    $s = @{ LOCSPOOF = '0'; LOCSCOPE = 'BROWSER'; TESTSITE = 'YOUTUBE'; EXCL = 'ON'; WANTCC = ''; BROWSER = ''; SCANOFF = ''; SCANCLASSIC = ''; DEFASKSEEN = '' }
    $file = Join-Path $WorkDir 'settings.txt'
    if (Test-Path $file) {
        foreach ($l in @(Get-Content $file)) {
            $i = ([string]$l).IndexOf('=')
            if ($i -lt 1) { continue }
            $k = $l.Substring(0, $i).Trim().ToUpper()
            if ($s.ContainsKey($k)) { $s[$k] = $l.Substring($i + 1).Trim() }
        }
    }
    if ($s.WANTCC -eq 'ANY' -or $s.WANTCC -notmatch '^[A-Za-z]{2}$') { $s.WANTCC = '' }
    return $s
}

function Save-UiSettings {
    $c = $script:Cfg
    $cc = $c.WANTCC; if (-not $cc) { $cc = 'ANY' }
    $lines = @(('LOCSPOOF=' + $c.LOCSPOOF), ('LOCSCOPE=' + $c.LOCSCOPE), ('TESTSITE=' + $c.TESTSITE), ('EXCL=' + $c.EXCL), ('WANTCC=' + $cc), ('BROWSER=' + $c.BROWSER),
        ('SCANOFF=' + $c.SCANOFF), ('SCANCLASSIC=' + $c.SCANCLASSIC),
        ('DEFASKSEEN=' + $c.DEFASKSEEN))
    try { Set-Content -Path (Join-Path $WorkDir 'settings.txt') -Value $lines -Encoding ASCII -ErrorAction Stop } catch {}
}

function Get-UiExclude { if ($script:Cfg.EXCL -eq 'ON') { return 'IR,CN,KP' }; return '' }

# what the search-settings tab has switched off
function Get-UiScanOff { return @(([string]$script:Cfg.SCANOFF -split ',') | Where-Object { $_ }) }

# the line on the results page saying what a search leaves out ('' = nothing)
function Get-UiScanNote {
    $off = @(Get-UiScanOff)
    $u = $script:UiText
    $on = @()
    if ($off -notcontains 'v2ray') { $on += 'V2Ray' }
    if ($off -notcontains 'http') { $on += 'HTTP' }
    if ($off -notcontains 'socks5') { $on += 'SOCKS5' }
    $part = (($off -notcontains 'v2ray') -and @($off | Where-Object { @('vless', 'vmess', 'trojan', 'ss', 'hy2', 'iran', 'big', 'own') -contains $_ }).Count -gt 0)
    if ($on.Count -lt 3) {
        $note = $u.ScanOnly -f (Format-Ltr ($on -join ' + '))
        if ($part) { $note += ' (' + $u.ScanPart + ')' }
        return $note
    }
    if ($part) { return $u.ScanPart }
    return ''
}

function Get-UiSite {
    if ($script:Cfg.TESTSITE -eq 'ARENA') { return @{ Target = 'https://arena.ai/'; Open = @('https://arena.ai/') } }
    if ($script:Cfg.TESTSITE -eq 'BOTH') { return @{ Target = 'https://www.youtube.com/'; Open = @('https://www.youtube.com/', 'https://arena.ai/') } }
    return @{ Target = 'https://www.youtube.com/'; Open = @('https://www.youtube.com/') }
}

# ---------------- browsers (found by the .bat) ----------------
function Get-UiBrowsers {
    $list = @()
    foreach ($d in @(@('Chrome', 'Google Chrome', 'chromium', 'ARENA_P_CHROME'), @('Edge', 'Microsoft Edge', 'chromium', 'ARENA_P_EDGE'),
            @('Brave', 'Brave', 'chromium', 'ARENA_P_BRAVE'), @('Firefox', 'Mozilla Firefox', 'firefox', 'ARENA_P_FIREFOX'),
            @('Opera', 'Opera', 'chromium', 'ARENA_P_OPERA'), @('OperaGX', 'Opera GX', 'chromium', 'ARENA_P_OPERAGX'),
            @('Vivaldi', 'Vivaldi', 'chromium', 'ARENA_P_VIVALDI'))) {
        $path = [string][Environment]::GetEnvironmentVariable($d[3])
        if ($path) { $list += New-Object PSObject -Property @{ Key = $d[0]; Name = $d[1]; Type = $d[2]; Path = $path } }
    }
    return $list
}

# the browser the search uses for its hidden checks
function Get-UiTestBrowser {
    foreach ($k in @('Chrome', 'Edge', 'Brave', 'Vivaldi', 'Opera', 'OperaGX')) {
        foreach ($b in $script:Browsers) { if ($b.Key -eq $k) { return $b.Path } }
    }
    return ''
}

function Get-UiBrowser {
    foreach ($b in $script:Browsers) { if ($b.Key -eq $script:Cfg.BROWSER) { return $b } }
    if ($script:Browsers.Count -gt 0) { return $script:Browsers[0] }
    return $null
}

# Arena browser windows opened by this file (not the hidden test browsers)
function Get-ArenaWindows {
    try {
        return @(Get-WmiObject Win32_Process | Where-Object {
                @('chrome.exe', 'msedge.exe', 'brave.exe', 'firefox.exe', 'opera.exe', 'vivaldi.exe') -contains $_.Name -and
                $_.CommandLine -like '*ArenaProxyChrome*' -and $_.CommandLine -notlike '*TestProfile_*' })
    } catch { return @() }
}
function Stop-ArenaWindows {
    foreach ($p in @(Get-ArenaWindows)) { try { Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue } catch {} }
}

# the local address an open Arena browser was started with ('' = it talks to a proxy
# directly, so the server cannot be changed under the open window)
function Get-WindowProxy([array]$windows) {
    $found = @{}
    foreach ($w in $windows) {
        $line = [string]$w.CommandLine
        $m = [regex]::Match($line, '--proxy-server="?([^\s"]+)')
        if ($m.Success) { $found[$m.Groups[1].Value] = $true; continue }
        $m = [regex]::Match($line, '\s-profile\s+(?:"([^"]+)"|([^\s"]+))')
        if ($w.Name -ne 'firefox.exe' -or -not $m.Success) { continue }
        # Firefox has its proxy in the profile
        $js = ''
        try { $js = [IO.File]::ReadAllText((Join-Path ($m.Groups[1].Value + $m.Groups[2].Value) 'user.js')) } catch {}
        foreach ($kind in @('socks', 'http')) {
            $ip = [regex]::Match($js, '"network\.proxy\.' + $kind + '", "([^"]+)"').Groups[1].Value
            if (-not $ip) { continue }
            $n = [regex]::Match($js, '"network\.proxy\.' + $kind + '_port", (\d+)').Groups[1].Value
            $found[($kind -replace '^socks$', 'socks5') + '://' + $ip + ':' + $n] = $true
            break
        }
    }
    if ($found.Count -eq 1) {
        $u = [string]@($found.Keys)[0]
        if ($u -match '^(http|socks5)://127\.0\.0\.1:\d+$') { return $u }
    }
    return ''
}

# location helpers of the previous server (also those of an earlier window or the text menu)
function Stop-LocHelpers {
    try {
        Get-WmiObject Win32_Process | Where-Object { @('powershell.exe', 'pwsh.exe') -contains $_.Name -and
                $_.CommandLine -like '*ArenaProxyChrome*' -and $_.CommandLine -match '-Mode\s+"?(loc|winwatch)"?\s' } |
            ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
    } catch {}
}

# ---------------- status line and progress ----------------
function Set-UiStatus([string]$text) { $script:LblStatus.Text = $text }

function Set-UiProgress([int]$value, [int]$max) {
    if ($max -le 0) { $script:PrgView = @{ On = $true; Marquee = $true; Value = 0; Max = 100 } }
    else { $script:PrgView = @{ On = $true; Marquee = $false; Value = [Math]::Max(0, [Math]::Min($value, $max)); Max = $max } }
    $script:Prg.Invalidate()
    Update-UiAnimation
}
function Clear-UiProgress {
    $script:PrgView = @{ On = $false; Marquee = $false; Value = 0; Max = 100 }
    $script:Prg.Invalidate()
    Update-UiAnimation
}

# ---------------- results table ----------------
function Get-CatText([string]$cat) {
    switch ($cat) {
        'VERIFIED' { return $script:UiText.CatVerified }
        'EXCELLENT' { return $script:UiText.CatExcellent }
        'GOOD' { return $script:UiText.CatGood }
        'USABLE' { return $script:UiText.CatUsable }
        'BLOCKED' { return $script:UiText.CatBlocked }
        'DEAD' { return $script:UiText.CatDead }
    }
    return $script:UiText.CatLive
}

# badge colors (background, text) of the quality column
function Get-CatColors([string]$cat) {
    switch ($cat) {
        'VERIFIED' { return @((New-UiColor 209 250 229), (New-UiColor 6 118 71)) }
        'EXCELLENT' { return @((New-UiColor 207 250 254), (New-UiColor 14 116 144)) }
        'GOOD' { return @((New-UiColor 219 234 254), (New-UiColor 29 78 216)) }
        'USABLE' { return @((New-UiColor 254 243 199), (New-UiColor 161 72 9)) }
        'BLOCKED' { return @((New-UiColor 254 226 226), (New-UiColor 185 28 28)) }
        'DEAD' { return @((New-UiColor 238 240 244), (New-UiColor 107 114 128)) }
    }
    return @((New-UiColor 220 252 231), (New-UiColor 21 128 61))
}

function Get-PingColor([int]$ping) {
    if ($ping -le 0 -or $ping -ge 99999) { return $script:Look.Muted }
    if ($ping -lt 150) { return (New-UiColor 21 128 61) }
    if ($ping -lt 350) { return (New-UiColor 180 83 9) }
    return (New-UiColor 185 28 28)
}

function Add-ResultRow([string]$url, [string]$cat, [int]$ping, [string]$country, [string]$name, [string]$status, [string]$link) {
    if (-not $url) { return }
    $i = $script:Grid.Rows.Add('', (Get-CatText $cat), $ping, (Format-Ltr $country), (Format-Ltr $name), (Get-UiStatus $status))
    $row = $script:Grid.Rows[$i]
    $row.Tag = $url
    $row.Cells[2].Style.ForeColor = Get-PingColor $ping
    if ($ping -le 0) { $row.Cells[2].Style.Format = '0;-0;' + [char]0x2013 }   # not measured: a dash, not 0
    if ($cat -eq 'DEAD' -or $cat -eq 'BLOCKED') { $row.DefaultCellStyle.ForeColor = $script:Look.Muted }
    $script:Rows[$url] = New-Object PSObject -Property @{ Cat = $cat; Link = $link; Name = $name }
}

function Clear-Results {
    $script:Grid.Rows.Clear()
    $script:Rows = @{}
}

# the ranked list written by the engine at the end of a search
function Show-ResultList([string]$file) {
    if (-not (Test-Path $file)) { return }
    $lines = @([IO.File]::ReadAllText($file) -split "`n" | Where-Object { $_.Trim() })
    if ($lines.Count -eq 0) { return }
    Clear-Results
    foreach ($l in $lines) {
        $f = @($l.TrimEnd("`r").Split("`t"))
        if ($f.Count -lt 8) { continue }
        $ping = 0; [void][int]::TryParse($f[2], [ref]$ping)
        $country = $f[4]; if ($f[3]) { $country = ($f[4] + ' (' + $f[3] + ')').Trim() }
        Add-ResultRow $f[0] $f[1] $ping $country $f[5] $f[6] $f[7]
    }
}

function Set-BestRow([string]$url) {
    foreach ($row in $script:Grid.Rows) {
        if ([string]$row.Tag -ne $url) { continue }
        $row.Cells[0].Value = [string][char]0x25CF
        $row.Cells[0].Style.ForeColor = $script:Look.Green
        $row.Cells[0].Style.SelectionForeColor = $script:Look.Green
        $row.DefaultCellStyle.Font = $script:FontBold
        $row.DefaultCellStyle.BackColor = New-UiColor 236 253 243
        try { $script:Grid.CurrentCell = $row.Cells[1] } catch {}
        return
    }
}

# the clicked server first, then the rest of the table (blocked / dead left out)
function Get-GridQueue([string]$startUrl) {
    $n = $script:Grid.Rows.Count
    $start = 0
    for ($i = 0; $i -lt $n; $i++) { if ([string]$script:Grid.Rows[$i].Tag -eq $startUrl) { $start = $i; break } }
    $q = @($startUrl)
    for ($k = 1; $k -lt $n; $k++) {
        $u = [string]$script:Grid.Rows[($start + $k) % $n].Tag
        $cat = ''; if ($script:Rows.ContainsKey($u)) { $cat = $script:Rows[$u].Cat }
        if ($u -and $cat -ne 'BLOCKED' -and $cat -ne 'DEAD') { $q += $u }
    }
    return $q
}

# connect mode finds a V2Ray server by its id in this registry file
function Register-UiLink([string]$url) {
    if ($url -notmatch '^xray://(.+)$') { return }
    $id = $matches[1]
    $link = ''
    if ($script:Rows.ContainsKey($url)) { $link = $script:Rows[$url].Link }
    if (-not $link -and $script:SavedRows.ContainsKey($url)) { $link = $script:SavedRows[$url].Link }
    if (-not $link) { return }
    $file = Join-Path $WorkDir 'xray_registry.txt'
    $lines = @($id + '|' + $link)
    if (Test-Path $file) { $lines += @(Get-Content $file | Where-Object { $_ -and $_.Split('|')[0] -ne $id }) }
    try { Set-Content -Path $file -Value @($lines | Select-Object -First 500) -Encoding ASCII -ErrorAction Stop } catch {}
}

# ---------------- saved list tab ----------------
# reading a share link takes a moment, so every label is worked out only once
function Get-SavedLabel($entry, [bool]$parse) {
    if ($script:Labels.ContainsKey($entry.Url)) { return $script:Labels[$entry.Url] }
    if (-not $parse) { return ('V2Ray ' + $entry.Url.Substring(7)) }
    $label = 'V2Ray ' + $entry.Url.Substring(7)
    $x = ConvertFrom-ShareLink $entry.Link ($entry.Url.EndsWith('-f'))
    if ($x) { $label = 'V2Ray ' + $x.Label }
    $script:Labels[$entry.Url] = $label
    return $label
}

function Load-SavedGrid {
    $map = Read-SavedMap
    $items = @($map.Values | Sort-Object Ping, Url)
    $script:GridSaved.Rows.Clear()
    $script:SavedRows = @{}
    $n = 0
    foreach ($it in $items) {
        $n++
        $name = $it.Url
        if ($it.Link) { $name = Get-SavedLabel $it ($n -le 300) }
        $ping = [string]$it.Ping + ' ms'
        if ($it.Ping -ge 99999) { $ping = 'x' }
        $i = $script:GridSaved.Rows.Add((Format-Ltr $ping), $it.Cc, (Format-Ltr $it.Date), (Format-Ltr $name))
        $script:GridSaved.Rows[$i].Tag = $it.Url
        $script:GridSaved.Rows[$i].Cells[0].Style.ForeColor = Get-PingColor ([int]$it.Ping)
        if ($it.Ping -ge 99999) { $script:GridSaved.Rows[$i].DefaultCellStyle.ForeColor = $script:Look.Muted }
        $script:SavedRows[$it.Url] = $it
    }
    $script:NavSaved.Text = ($script:UiText.TabSaved -f $items.Count)
}

function Connect-Saved($row = $null) {
    if (-not $row) { $row = $script:GridSaved.CurrentRow }
    if (-not $row -or -not $row.Tag) { return }
    $u = [string]$row.Tag
    $q = @($u)
    $take = $false
    foreach ($r in $script:GridSaved.Rows) {
        $x = [string]$r.Tag
        if ($x -eq $u) { $take = $true; continue }
        if ($take -and $script:SavedRows.ContainsKey($x) -and $script:SavedRows[$x].Ping -lt 99999) { $q += $x }
    }
    Connect-Proxy $u $q $false
}

# ---------------- my own V2Ray links ----------------
function Get-MineFile {
    if ($env:ARENA_SELF) { return (Join-Path (Split-Path $env:ARENA_SELF -Parent) 'Arena-My-Configs.txt') }
    return (Join-Path $WorkDir 'Arena-My-Configs.txt')
}
function Load-Mine {
    $file = Get-MineFile
    if (Test-Path $file) { $script:TxtMine.Text = (([IO.File]::ReadAllText($file) -replace "`r`n", "`n") -replace "`n", "`r`n") }
}
function Save-Mine {
    $file = Get-MineFile
    try {
        [IO.File]::WriteAllText($file, [string]$script:TxtMine.Text)
        $script:Own = $null
        $links = @(Get-ShareLinks ([string]$script:TxtMine.Text))
        $ok = @($links | Where-Object { ConvertFrom-ShareLink $_ $false }).Count
        $note = $script:UiText.MineSaved -f $ok
        if ($ok -lt $links.Count) { $note += "`n" + ($script:UiText.MineBad -f ($links.Count - $ok)) }
        Show-Note $note
    } catch { Show-Note ($script:UiText.SaveError -f $_) }
}

function Open-TextMenu {
    if (-not $env:ARENA_SELF) { return }
    [void][System.Diagnostics.Process]::Start($env:ARENA_SELF, 'menu')
    $script:Frm.Close()
}

# ---------------- searching ----------------
function Start-Search([string]$searchMode) {
    if ($script:SearchJob) { return }
    $script:SearchMode = $searchMode
    $script:SearchStopped = $false
    $script:Faster = $false   # set while a faster server than the first is searched
    $script:BadCount = 0
    $script:ProgBase = 0; $script:ProgTotal = 0; $script:StageFmt = ''
    Save-UiSettings
    Clear-Results
    $script:LblBanner.Visible = $false
    Remove-Item $ResultFile -Force -ErrorAction SilentlyContinue
    $site = Get-UiSite
    $a = @('-Mode', $searchMode, '-ResultFile', $ResultFile, '-CacheFile', $CacheFile, '-Target', $site.Target,
        '-Browser', (Get-UiTestBrowser), '-WantCountry', $script:Cfg.WANTCC, '-TestSite', $script:Cfg.TESTSITE, '-Exclude', (Get-UiExclude),
        '-ScanOff', $script:Cfg.SCANOFF, '-ScanClassic', $script:Cfg.SCANCLASSIC)
    $script:SearchJob = Start-Engine 'search' $a 'On-SearchDone'
    $script:LblDetail.Text = ''
    $script:BtnStop.Text = $script:UiText.Stop
    Set-UiStatus $script:UiText.Starting
    Set-UiProgress 0 0
    Show-Page 'results'
}

# first click: the search ends and keeps what it found; second click: kill it
function Stop-Search {
    if (-not $script:SearchJob) { return }
    if ($script:SearchStopped) { Stop-SearchNow; return }
    $script:SearchStopped = $true
    Set-Content -Path ($script:SearchJob.Log + '.stop') -Value 'stop' -Encoding ASCII
    $script:BtnStop.Text = $script:UiText.Cancel
    Set-UiStatus $script:UiText.Stopping
}
function Stop-SearchNow {
    $job = $script:SearchJob
    if (-not $job) { return }
    try { if (-not $job.Proc.HasExited) { $job.Proc.Kill(); [void]$job.Proc.WaitForExit(3000) } } catch {}
    Stop-XrayByConfig 'xray_test.json'
    Stop-TestBrowser 'TestProfile_'
}
function Skip-Stage {
    if ($script:SearchJob) { Set-Content -Path ($script:SearchJob.Log + '.stop') -Value 'skip' -Encoding ASCII }
}
function Add-Classic {
    if ($script:SearchJob) { Set-Content -Path ($script:SearchJob.Log + '.classic') -Value '1' -Encoding ASCII }
    $script:ClassicUntil = $null
    $script:BtnClassic.Visible = $false
}

function Invoke-DeleteBad($job) {
    $file = $job.Log + '.bad'
    if (-not (Test-Path $file)) { return }
    $bad = @(Get-Content $file | Where-Object { $_ })
    if ($bad.Count -eq 0) { return }
    if ((Show-Ask ($script:UiText.DelBad -f $bad.Count)) -ne 'Yes') { return }
    Update-SavedFile -BadUrls $bad -DeleteBad $true
    Load-SavedGrid
    Set-UiStatus $script:UiText.Deleted
}

function On-SearchDone($job) {
    if ($job -ne $script:SearchJob) { return }
    $script:SearchJob = $null
    $script:ClassicUntil = $null
    $code = 1; try { $code = $job.Proc.ExitCode } catch {}
    $searchMode = $script:SearchMode
    Clear-UiProgress
    Show-ResultList ($job.Log + '.list')
    $best = ''
    if ($code -eq 0) { $best = Get-FirstLine $ResultFile }
    Load-SavedGrid
    if ($best) { Set-BestRow $best }
    if ($searchMode -eq 'saved' -and $script:BadCount -gt 0) { Invoke-DeleteBad $job }
    # stopped while looking for a faster one: connect to the best of them
    if ($script:SearchStopped -and -not ($script:Faster -and $best)) {
        $script:LblDetail.Text = ''
        if ($script:Grid.Rows.Count -gt 0) { Set-UiStatus $script:UiText.Stopped }
        else { Set-UiStatus $script:UiText.StoppedEmpty }
        return
    }
    if ($best) {
        $script:LblDetail.Text = ''   # the last progress line of the engine is old news now
        Set-UiStatus ($script:UiText.Found -f $script:Grid.Rows.Count)
        if (@('quick', 'fast', 'full') -contains $searchMode -and -not $script:Connected -and -not $script:ConnJob) {
            $q = @(Get-Content (Join-Path $WorkDir 'candidates.txt') -ErrorAction SilentlyContinue | Where-Object { $_ })
            if ($q -notcontains $best) { $q = @($best) + $q }
            Connect-Proxy $best $q $false
        }
        return
    }
    # like the text menu: no saved server works -> search fresh ones
    if ($searchMode -eq 'quick' -and -not $script:Faster) {
        Start-Search 'full'
        Set-UiStatus $script:UiText.QuickToFull
        return
    }
    if ($code -eq 3) {
        # something is saved, but the search settings or the country leave it all out
        $msg = $script:UiText.NoSaved
        if ((Read-SavedMap).Count -gt 0) { $msg = $script:UiText.ScanNoSaved }
        Set-UiStatus $msg; Show-Note $msg; return
    }
    if ($code -eq 1) {
        Set-UiStatus $script:UiText.NotFound
        $ask = $script:UiText.NotFoundAsk
        if (Get-UiScanNote) { $ask = $script:UiText.ScanNotFound + "`n`n" + $ask }
        if ((Show-Ask $ask) -eq 'Yes') { Start-Search 'top100' }
        return
    }
    Set-UiStatus $script:UiText.SearchError
}

# event lines of the running search ("@@name<TAB>values...")
function Invoke-EngineEvent([array]$f) {
    $u = $script:UiText
    if (@('prog', 'ok', 'autosave', 'bad', 'direct', 'waitp', 'waitpend', 'v2test', 'test') -notcontains $f[0]) { $script:StageFmt = '' }
    switch ($f[0]) {
        'xraydl' { Set-UiStatus $u.StXray; Set-UiProgress 0 0 }
        'v2lists' { Set-UiStatus $u.StV2Lists; Set-UiProgress 0 0 }
        'v2ping' { Set-UiStatus ($u.StV2Ping -f $f[1]); Set-UiProgress 0 0 }
        'v2test' {
            $script:ProgBase = [int]$f[1]; $script:ProgTotal = [int]$f[2]; $script:StageFmt = 'v2'; $script:V2Ok = $f[3]
            $fmt = $u.StV2Test; if ($script:Faster) { $fmt = $u.StFasterTest }
            Set-UiStatus ($fmt -f $f[1], $f[2], $f[3]); Set-UiProgress ([int]$f[1]) ([int]$f[2])
        }
        'test' {
            $script:ProgBase = [int]$f[1]; $script:ProgTotal = [int]$f[2]; $script:StageFmt = 'test'
            Set-UiStatus ($u.StTest -f $f[1], $f[2]); Set-UiProgress ([int]$f[1]) ([int]$f[2])
        }
        'prog' {
            $done = [Math]::Min($script:ProgBase + [int]$f[1], $script:ProgTotal)
            if ($script:StageFmt -eq 'v2') {
                $fmt = $u.StV2Test; if ($script:Faster) { $fmt = $u.StFasterTest }
                Set-UiStatus ($fmt -f $done, $script:ProgTotal, $script:V2Ok); Set-UiProgress $done $script:ProgTotal
            }
            elseif ($script:StageFmt -eq 'test') { Set-UiStatus ($u.StTest -f $done, $script:ProgTotal); Set-UiProgress $done $script:ProgTotal }
        }
        'lists' { Set-UiStatus $u.StLists; Set-UiProgress 0 0 }
        'ping' { Set-UiStatus ($u.StPing -f $f[1], $f[2]); Set-UiProgress ([int]$f[1]) ([int]$f[2]) }
        'speed' { Set-UiStatus $u.StSpeed; Set-UiProgress 0 0 }
        'faster' { $script:Faster = $true; $script:PowerState = ''; Set-UiStatus $u.StFaster; Set-UiProgress 0 0 }
        'browser' { Set-UiStatus ($u.StBrowser -f $f[1], $f[2], $f[3]); Set-UiProgress ([int]$f[1]) ([int]$f[2]) }
        'rank' { Set-UiStatus $u.StRank; Set-UiProgress 0 0 }
        'quick' { Set-UiStatus $u.StQuick; Set-UiProgress 0 0 }
        'saved' { Set-UiStatus ($u.StSaved -f $f[1]); Set-UiProgress 0 0 }
        'autosave' {
            $script:LblDetail.Text = ($u.StAutoSave -f $f[1], $f[2])
            if ($script:Page -eq 'saved') { Load-SavedGrid }
            else { $script:NavSaved.Text = ($u.TabSaved -f (Read-SavedMap).Count) }
        }
        'waitp' {
            $script:ClassicUntil = (Get-Date).AddSeconds([int]$f[1])
            Set-UiStatus $u.ClassicAsk
        }
        'waitpend' { $script:ClassicUntil = $null }
        'direct' { $script:LblBanner.Visible = $true }
        'bad' { $script:BadCount = [int]$f[1] }
        'ok' {
            if ($f.Count -ge 7 -and -not $script:Rows.ContainsKey($f[1])) {
                $ping = 0; [void][int]::TryParse($f[2], [ref]$ping)
                $country = $f[4]; if ($f[3]) { $country = ($f[4] + ' (' + $f[3] + ')').Trim() }
                Add-ResultRow $f[1] 'LIVE' $ping $country $f[5] '' $f[6]
            }
        }
    }
}

function Add-EngineLine($job, [string]$line) {
    $line = $line.TrimEnd("`r")
    if ($line.StartsWith('@@')) {
        if ($job -eq $script:SearchJob) { Invoke-EngineEvent @($line.Substring(2).Split("`t")) }
        return
    }
    $i = $line.IndexOf('|')
    $color = ''; $text = $line
    if ($i -ge 0) { $color = $line.Substring(0, $i); $text = $line.Substring($i + 1) }
    Add-Log $text $color
    if ($job -eq $script:SearchJob -and $text.Trim() -and $text -notmatch '^[-=\s]+$') { $script:LblDetail.Text = Format-Ltr ($text.Trim() -replace '^\[.\]\s*', '') }
}

# The main label always describes the server in Cur, never the previous row.
function Get-UiServerAddress([string]$url) {
    if ($url -like 'xray://*') {
        $x = Get-XrayItem $url.Substring(7)
        if ($x) { return ([string]$x.Host + ':' + [string]$x.Port) }
    }
    $m = [regex]::Match($url, '^[A-Za-z0-9]+://(.+)$')
    if ($m.Success) { return $m.Groups[1].Value }
    return $url
}

function Set-UiServerLabel([string]$format) {
    if (-not $script:Cur -or -not $script:LblConn) { return }
    $name = [string]$script:Cur.Name
    $address = Get-UiServerAddress $script:Cur.Url
    $shown = $name
    # Some saved V2Ray entries only have an id as their name; show host:port too.
    if ($address -and $name.IndexOf($address, [StringComparison]::OrdinalIgnoreCase) -lt 0) {
        $shown = $name + '  |  ' + $address
    }
    $script:LblConn.Text = ($format -f (Format-Ltr $shown))
    if ($script:Tips) {
        $script:Tips.SetToolTip($script:LblConn, ($script:UiText.CurrentServerTip -f (Format-Ltr $name), (Format-Ltr $address)))
    }
}

# ---------------- connecting ----------------
# $follow = "try the next one" after a failure: the answer about the window stays
function Connect-Proxy([string]$url, [array]$queue, [bool]$follow) {
    if (-not $url) { return }
    if (-not (Get-UiBrowser)) { Show-Note $script:UiText.NoBrowser; return }
    $keep = ''
    $windows = @(Get-ArenaWindows)
    if ($windows.Count -gt 0) {
        $here = Get-WindowProxy $windows
        if (-not $here) {
            if ((Show-Ask $script:UiText.CloseOld) -ne 'Yes') { return }
        } elseif ($follow -and $here -eq $script:KeptWindow) {
            $keep = $here
        } else {
            $answer = Show-Ask $script:UiText.KeepAsk 'YesNoCancel'
            if ($answer -eq 'Yes') { $keep = $here } elseif ($answer -ne 'No') { return }
        }
        if (-not $keep) {
            Stop-ArenaWindows
            Start-Sleep -Milliseconds 1500
        }
    }
    $script:KeptWindow = $keep
    Stop-UiJob $script:ConnJob
    $script:ConnJob = $null
    $script:Connected = $false
    $script:Queue = @($queue)
    $script:QueueIx = [Array]::IndexOf([object[]]$script:Queue, [object]$url)
    if ($script:QueueIx -lt 0) { $script:Queue = @($url) + $script:Queue; $script:QueueIx = 0 }
    Register-UiLink $url
    $name = $url
    if ($script:Rows.ContainsKey($url)) { $name = $script:Rows[$url].Name }
    elseif ($script:SavedRows.ContainsKey($url) -and $script:SavedRows[$url].Link) { $name = Get-SavedLabel $script:SavedRows[$url] $true }
    elseif ($url -like 'xray://*') { $x = Get-XrayItem $url.Substring(7); if ($x) { $name = 'V2Ray ' + $x.Label } }
    $script:Cur = @{ Url = $url; Name = $name; Proxy = ''; TProxy = '' }
    Remove-Item (Join-Path $WorkDir 'connect.txt'), (Join-Path $WorkDir 'connect_test.txt') -Force -ErrorAction SilentlyContinue
    Set-UiServerLabel $script:UiText.ConnStart
    $script:LblInfo.Text = ''
    $script:LblDetail.Text = ''   # what it said about the previous server
    Reset-Meter ''
    $engineArgs = @('-Mode', 'connect', '-Proxy', $url, '-ResultFile', (Join-Path $WorkDir 'connect.txt'))
    if ($keep) { $engineArgs += '-KeepLocal', $keep }
    $script:ConnJob = Start-Engine 'connect' $engineArgs 'On-ConnectDone'
}

function On-ConnectDone($job) {
    if ($job -ne $script:ConnJob) { return }
    $script:ConnJob = $null
    $url = $script:Cur.Url
    $px = Get-FirstLine (Join-Path $WorkDir 'connect.txt')
    $tp = Get-FirstLine (Join-Path $WorkDir 'connect_test.txt')
    if (-not $px) {
        if ($url -like 'xray://*') {
            $script:LblConn.Text = $script:UiText.NotConn
            if ((Show-Ask $script:UiText.V2FailAsk) -eq 'Yes') { Invoke-NextProxy $true }
            elseif ($script:KeptWindow) { Set-WindowOffline }
            return
        }
        if ($script:KeptWindow) {
            # the open window only reaches the engine's local address, not the proxy itself
            if ((Show-Ask $script:UiText.ReopenAsk) -ne 'Yes') { Set-WindowOffline; return }
            $script:KeptWindow = ''
            Stop-ArenaWindows
            Start-Sleep -Milliseconds 1500
        }
        # an HTTP/SOCKS proxy also works without the engine - only the meter is missing
        $px = $url
    }
    if (-not $tp) { $tp = $px }
    $script:Cur.Proxy = $px
    $script:Cur.TProxy = $tp
    Remove-Item (Join-Path $WorkDir 'proxy_info.txt') -Force -ErrorAction SilentlyContinue
    Set-UiServerLabel $script:UiText.ConnCheck
    $script:ConnJob = Start-Engine 'info' @('-Mode', 'info', '-Proxy', $tp, '-Exclude', (Get-UiExclude), '-Source', $url, '-TestSite', $script:Cfg.TESTSITE) 'On-InfoDone'
}

function On-InfoDone($job) {
    if ($job -ne $script:ConnJob) { return }
    $script:ConnJob = $null
    $script:LblInfo.Text = Get-UiInfo (Get-FirstLine (Join-Path $WorkDir 'proxy_info.txt'))
    $code = 1; try { $code = $job.Proc.ExitCode } catch {}
    if ($code -ne 0) {
        $ask = $script:UiText.InfoFailAsk
        if ($script:KeptWindow) { $ask = $script:UiText.InfoFailKeep }
        $a = Show-Ask $ask 'YesNoCancel'
        if ($a -eq 'Yes') { Invoke-NextProxy $true; return }
        if ($a -ne 'No') {
            if ($script:KeptWindow) { Set-WindowOffline } else { Disconnect-Proxy }
            return
        }
    }
    if ($script:KeptWindow) {
        if (@(Get-ArenaWindows).Count -gt 0) { Use-KeptWindow; return }
        $script:KeptWindow = ''   # closed by hand meanwhile: open it again
    }
    Open-ArenaBrowser
}

# the same window, now with another server behind it
function Use-KeptWindow {
    $script:KeptWindow = ''
    Set-Connected
    Set-UiStatus $script:UiText.Switched
    Update-KeptLocation
}

# the browser location follows the new server (when the location changer is on)
function Update-KeptLocation {
    $on = ($script:Cfg.LOCSPOOF -eq '1')
    $whole = ($on -and $script:Cfg.LOCSCOPE -eq 'WINDOWS')
    Stop-LocHelpers
    if (-not $whole) { Restore-WindowsLocation -Force }
    $script:LocUntil = $null
    if (-not $on) { return }
    if ($whole) { [void](Start-Engine 'winwatch' @('-Mode', 'winwatch', '-Proxy', $script:Cur.TProxy) '') }
    # only a Chromium window with its control port can get a new location while it is open
    $dir = ''
    foreach ($w in @(Get-ArenaWindows)) {
        $line = [string]$w.CommandLine
        if ($line -notlike '*--remote-debugging-port*') { continue }
        $m = [regex]::Match($line, '--user-data-dir=(?:"([^"]+)"|([^\s"]+))')
        if ($m.Success) { $dir = $m.Groups[1].Value + $m.Groups[2].Value; break }
    }
    if (-not $dir) {
        Add-Log $script:UiText.LocReopen 'Yellow'
        $script:LblDetail.Text = $script:UiText.LocReopen
        return
    }
    $status = Join-Path $WorkDir 'loc_status.txt'
    Remove-Item $status -Force -ErrorAction SilentlyContinue
    [void](Start-Engine 'loc' @('-Mode', 'loc', '-Scope', 'BROWSER', '-NoReload', '-Proxy', $script:Cur.TProxy, '-ProfileDir', $dir, '-ResultFile', $status) '')
    $script:LocUntil = (Get-Date).AddSeconds(24)
}

function Get-UiProfile($browserInfo) {
    if ($browserInfo.Key -eq 'Chrome') { return (Join-Path $WorkDir 'ChromeProfileV2') }
    return (Join-Path $WorkDir ('Profile-' + $browserInfo.Key))
}

function Write-FirefoxPrefs([string]$dir, [string]$px) {
    $m = [regex]::Match($px, '^([A-Za-z0-9]+)://([^:/]+):(\d+)')
    if (-not $m.Success) { return }
    $lines = @('user_pref("network.proxy.type", 1);',
        'user_pref("network.proxy.no_proxies_on", "localhost, 127.0.0.1");',
        'user_pref("network.proxy.socks_remote_dns", true);')
    $socks = ''; $socksPort = 0; $web = ''; $webPort = 0
    if ($m.Groups[1].Value -eq 'socks5') { $socks = $m.Groups[2].Value; $socksPort = $m.Groups[3].Value }
    else { $web = $m.Groups[2].Value; $webPort = $m.Groups[3].Value }
    # every kind is written: one left over from the last session would still be used
    $lines += ('user_pref("network.proxy.socks", "' + $socks + '");'), ('user_pref("network.proxy.socks_port", ' + $socksPort + ');'),
        'user_pref("network.proxy.socks_version", 5);', 'user_pref("network.proxy.socks5_remote_dns", true);',
        ('user_pref("network.proxy.http", "' + $web + '");'), ('user_pref("network.proxy.http_port", ' + $webPort + ');'),
        ('user_pref("network.proxy.ssl", "' + $web + '");'), ('user_pref("network.proxy.ssl_port", ' + $webPort + ');'),
        'user_pref("network.proxy.share_proxy_settings", false);'
    $lines += 'user_pref("network.http.http3.enable", false);', 'user_pref("network.http.http3.enabled", false);',
        'user_pref("network.trr.mode", 5);', 'user_pref("media.peerconnection.ice.default_address_only", true);',
        'user_pref("media.peerconnection.ice.proxy_only_if_behind_proxy", true);'
    Set-Content -Path (Join-Path $dir 'user.js') -Value $lines -Encoding ASCII
}

function Open-ArenaBrowser {
    Stop-LocHelpers   # helpers of a previous browser must not outlive it
    $b = Get-UiBrowser
    $dir = Get-UiProfile $b
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $locStatus = Join-Path $WorkDir 'loc_status.txt'
    Remove-Item $locStatus -Force -ErrorAction SilentlyContinue
    if ($b.Type -eq 'firefox') {
        Write-FirefoxPrefs $dir $script:Cur.Proxy
        if ($script:Cfg.LOCSPOOF -eq '1') {
            $script:ConnJob = Start-Engine 'ffgeo' @('-Mode', 'ffgeo', '-Proxy', $script:Cur.TProxy, '-ProfileDir', $dir, '-ResultFile', $locStatus) 'On-FfgeoDone'
            return
        }
        Start-Firefox
        return
    }
    $debug = $false
    if ($script:Cfg.LOCSPOOF -eq '1') {
        try { $null = New-Object System.Net.WebSockets.ClientWebSocket; $debug = $true } catch {}
        if (-not $debug) { Add-Log $script:UiText.LocNeedsPs 'Yellow' }
    }
    Remove-Item (Join-Path $dir 'DevToolsActivePort') -Force -ErrorAction SilentlyContinue
    $a = '--proxy-server="' + $script:Cur.Proxy + '" --user-data-dir="' + $dir + '" --no-first-run --disable-quic --force-webrtc-ip-handling-policy=disable_non_proxied_udp'
    if ($debug) { $a += ' --remote-debugging-port=0' }
    $a += ' --new-window ' + (@((Get-UiSite).Open | ForEach-Object { '"' + $_ + '"' }) -join ' ')
    try { [void][System.Diagnostics.Process]::Start($b.Path, $a) }
    catch { Add-Log ('[X] ' + $_) 'Red'; return }
    if ($debug) {
        [void](Start-Engine 'loc' @('-Mode', 'loc', '-Scope', $script:Cfg.LOCSCOPE, '-Proxy', $script:Cur.TProxy, '-ProfileDir', $dir, '-ResultFile', $locStatus) '')
        if ($script:Cfg.LOCSCOPE -eq 'WINDOWS') { [void](Start-Engine 'winwatch' @('-Mode', 'winwatch', '-Proxy', $script:Cur.TProxy) '') }
        $script:LocUntil = (Get-Date).AddSeconds(24)
    }
    Set-Connected
}

function Start-Firefox {
    $b = Get-UiBrowser
    $urls = @((Get-UiSite).Open)
    $a = '-profile "' + (Get-UiProfile $b) + '" -no-remote -new-window "' + $urls[0] + '"'
    if ($urls.Count -gt 1) { $a += ' -new-tab "' + $urls[1] + '"' }
    try { [void][System.Diagnostics.Process]::Start($b.Path, $a) }
    catch { Add-Log ('[X] ' + $_) 'Red'; return }
    Set-Connected
}

function On-FfgeoDone($job) {
    if ($job -ne $script:ConnJob) { return }
    $script:ConnJob = $null
    Show-LocResult (Join-Path $WorkDir 'loc_status.txt')
    if ($script:Cfg.LOCSCOPE -eq 'WINDOWS') {
        [void](Start-Engine 'winwatch' @('-Mode', 'winwatch', '-Proxy', $script:Cur.TProxy) '')
    }
    Start-Firefox
}

function Show-LocResult([string]$file) {
    $r = @((Get-FirstLine $file).Split('|'))
    if ($r.Count -ge 4 -and $r[0] -eq 'OK') {
        Add-Log ($script:UiText.LocOk -f $r[2], $r[1], $r[3]) 'Cyan'
        $script:LblDetail.Text = ($script:UiText.LocOk -f $r[2], $r[1], $r[3])
        if ($r.Count -ge 7 -and $r[6] -ne '-') { Add-Log $r[6] 'Gray' }
    } elseif ($r.Count -ge 2) {
        Add-Log ($script:UiText.LocFail -f $r[1]) 'Yellow'
        $script:LblDetail.Text = ($script:UiText.LocFail -f $r[1])
    } else {
        Add-Log $script:UiText.LocUnknown 'Yellow'
        $script:LblDetail.Text = $script:UiText.LocUnknown
    }
}

function Set-Connected {
    $script:Connected = $true
    $script:Meter = $null
    $script:Missed = 0
    $script:SeenWindow = $false
    $script:BrowserClosed = $false
    $script:HadEngine = Test-Path (Join-Path $WorkDir 'xray_session.stats')
    $script:MeterNext = Get-Date
    try { Set-Content -Path (Join-Path $WorkDir 'gui_session.txt') -Value @($script:Cur.Url, $script:Cur.Name, $script:Cur.Proxy, $script:Cur.TProxy) -Encoding UTF8 } catch {}
    Set-UiServerLabel $script:UiText.Connected
    if ($script:HadEngine) { Reset-Meter '' } else { Reset-Meter $script:UiText.NoMeter }
    Set-UiStatus ($script:UiText.BrowserOpened -f (Get-UiBrowser).Name)
}

function Set-ConnIdle([string]$text) {
    $script:BrowserClosed = $false
    $script:Connected = $false
    $script:LblConn.Text = $text
    if ($script:Tips) { $script:Tips.SetToolTip($script:LblConn, '') }
    $script:LblInfo.Text = ''
    $script:LblDetail.Text = ''
    Reset-Meter ''
    $script:LocUntil = $null
    $script:Frm.Text = $script:UiText.AppTitle
    Remove-Item (Join-Path $WorkDir 'gui_session.txt') -Force -ErrorAction SilentlyContinue
}

function Set-ConnLost {
    Set-ConnIdle $script:UiText.Lost
    if (-not $script:SearchJob) { Set-UiStatus $script:UiText.Lost }
}

# the window was closed while a browser stayed connected: pick it up again
function Restore-Session {
    $file = Join-Path $WorkDir 'gui_session.txt'
    if (-not (Test-Path $file)) { return }
    $f = @(Get-Content $file)
    $pidNo = 0; [void][int]::TryParse((Get-FirstLine (Join-Path $WorkDir 'xray_session.pid')), [ref]$pidNo)
    $alive = ($pidNo -gt 0 -and (Get-Process -Id $pidNo -ErrorAction SilentlyContinue))
    if (-not $alive -or $f.Count -lt 4) { Remove-Item $file -Force -ErrorAction SilentlyContinue; return }
    $script:Cur = @{ Url = $f[0]; Name = $f[1]; Proxy = $f[2]; TProxy = $f[3] }
    $script:Queue = @(Get-Content (Join-Path $WorkDir 'candidates.txt') -ErrorAction SilentlyContinue | Where-Object { $_ })
    $script:QueueIx = [Array]::IndexOf([object[]]$script:Queue, [object]$f[0])
    if ($script:QueueIx -lt 0) { $script:Queue = @($f[0]) + $script:Queue; $script:QueueIx = 0 }
    Set-Connected
    Set-UiStatus $script:UiText.StillConnected
    Set-UiServerLabel $script:UiText.ConnRunning
    $script:LblInfo.Text = Get-UiInfo (Get-FirstLine (Join-Path $WorkDir 'proxy_info.txt'))
}

function Invoke-NextProxy([bool]$follow) {
    if (-not $script:Cur) { return }
    $next = $script:QueueIx + 1
    if ($next -ge $script:Queue.Count) {
        # nothing left to try: stop, an open window stays as it is
        if ($follow) { if ($script:KeptWindow) { Set-WindowOffline } else { Stop-Connecting } }
        if ((Show-Ask $script:UiText.NoMoreAsk) -eq 'Yes') { Start-Search 'top100' }
        return
    }
    Connect-Proxy $script:Queue[$next] $script:Queue $follow
}

# "it works": remember this proxy at the top of the cache (used by Last / AUTO)
function Confirm-Works {
    if (-not $script:Cur) { return }
    $u = $script:Cur.Url
    $rest = @()
    if (Test-Path $CacheFile) { $rest = @(Get-Content $CacheFile | Where-Object { $_ -and $_ -ne $u }) }
    Set-Content -Path $CacheFile -Value (@($u) + $rest) -Encoding ASCII
    Set-Content -Path $ResultFile -Value $u -Encoding ASCII
    Set-UiStatus $script:UiText.Remembered
}

# stop connecting and drop the server; browser windows are left as they are
function Stop-Connecting {
    Stop-UiJob $script:ConnJob
    $script:ConnJob = $null
    $script:KeptWindow = ''
    Stop-XraySession
    Set-ConnIdle $script:UiText.NotConn
}

# a switch that was given up: the window stays open, with no server behind it
function Set-WindowOffline {
    Stop-Connecting
    if (-not $script:SearchJob) { Set-UiStatus $script:UiText.WindowOffline }
}

function Disconnect-Proxy {
    Stop-ArenaWindows
    Stop-Connecting
    if (-not $script:SearchJob) { Set-UiStatus $script:UiText.Ready }
}

function Start-Diag {
    if (-not $script:Cur -or -not $script:Cur.TProxy -or $script:DiagJob) { return }
    $script:DiagJob = Start-Engine 'diag' @('-Mode', 'diag', '-Proxy', $script:Cur.TProxy, '-Source', $script:Cur.Url,
        '-Browser', (Get-UiTestBrowser), '-TestSite', $script:Cfg.TESTSITE) 'On-DiagDone'
    Set-UiStatus $script:UiText.DiagStarted
    Show-Page 'log'
}
function On-DiagDone($job) { $script:DiagJob = $null }

function Open-Last {
    $u = Get-FirstLine $CacheFile
    if (-not $u) { Show-Note $script:UiText.NoLast; return }
    $q = @(Get-Content $CacheFile | Where-Object { $_ } | Select-Object -First 8)
    Connect-Proxy $u $q $false
}

# ---------------- live traffic (the same numbers as the console meter) ----------------
function Update-UiMeter {
    if (-not $script:Connected) { return }
    if ((Get-Date) -lt $script:MeterNext) { return }
    if (-not $script:HadEngine) {
        # no engine to watch: just notice when the browser window is closed
        $script:MeterNext = (Get-Date).AddSeconds(10)
        if (@(Get-ArenaWindows).Count -gt 0) { $script:SeenWindow = $true }
        return
    }
    $script:MeterNext = (Get-Date).AddSeconds(1)
    $pidNo = 0; [void][int]::TryParse((Get-FirstLine (Join-Path $WorkDir 'xray_session.pid')), [ref]$pidNo)
    $port = 0; [void][int]::TryParse((Get-FirstLine (Join-Path $WorkDir 'xray_session.stats')), [ref]$port)
    if ($pidNo -le 0 -or -not (Get-Process -Id $pidNo -ErrorAction SilentlyContinue)) { Set-ConnLost; return }
    $now = Read-Traffic $port
    if (-not $now) {
        $script:Missed++
        if ($script:Missed -ge 3) { Set-ConnLost }
        return
    }
    $script:Missed = 0
    if (-not $script:Meter) { $script:Meter = New-MeterState $now; $script:MeterClock = [Diagnostics.Stopwatch]::StartNew() }
    $m = Update-MeterState $script:Meter $now $script:MeterClock.Elapsed.TotalSeconds
    $u = $script:UiText
    $state = $u.MFlow
    if ($m.Kind -eq 'wait') { $state = $u.MWait }
    elseif ($m.Kind -eq 'nothing') { $state = $u.MNothing }
    elseif ($m.Kind -eq 'quiet') { $state = $u.MQuiet; if ($null -ne $m.QuietSec) { $state = $u.MQuietFor -f $m.QuietSec } }
    $script:MeterView = @{ Down = (Format-Bits $m.Rd); State = $state; Kind = $m.Kind
        Sub = ($u.MeterSub -f (Format-Ltr (Format-Bits $m.Ru)), (Format-Ltr (Format-Bytes $now.Down))) }
    if ($script:Meter.Samples.Count -gt 1) { [void]$script:History.Add([double]$m.Rd) }
    while ($script:History.Count -gt 60) { $script:History.RemoveAt(0) }
    $script:PnlMeter.Invalidate()
    $script:Frm.Text = 'DOWN ' + (Format-Bits $m.Rd) + ' - ' + $u.AppTitle
}

# ---------------- the timer ----------------
function Invoke-UiTick {
    if ($script:InTick) { return }
    $script:InTick = $true
    try {
        foreach ($l in @(Read-NewLines $script:Session)) { Add-EngineLine $script:Session $l }
        foreach ($job in @($script:Jobs.ToArray())) {
            $done = $false
            try { $done = $job.Proc.HasExited } catch { $done = $true }
            foreach ($l in @(Read-NewLines $job)) { Add-EngineLine $job $l }
            if (-not $done) { continue }
            foreach ($l in @(Read-NewLines $job)) { Add-EngineLine $job $l }
            [void]$script:Jobs.Remove($job)
            if ($job.OnExit) { & $job.OnExit $job }
        }
        if ($script:ClassicUntil) {
            $left = [int][Math]::Ceiling(($script:ClassicUntil - (Get-Date)).TotalSeconds)
            if ($left -le 0) { $script:ClassicUntil = $null }
            else { $script:BtnClassic.Text = ($script:UiText.Classic -f $left) }
        }
        if ($script:LocUntil) {
            $f = Join-Path $WorkDir 'loc_status.txt'
            if ((Test-Path $f) -or (Get-Date) -gt $script:LocUntil) { $script:LocUntil = $null; Show-LocResult $f }
        }
        Update-UiMeter
        if ($script:Connected -and (Get-Date) -ge $script:BrowserNext) {
            $script:BrowserNext = (Get-Date).AddSeconds(4)
            $open = (@(Get-ArenaWindows).Count -gt 0)
            if ($open) {
                $script:SeenWindow = $true
                if ($script:BrowserClosed) { $script:BrowserClosed = $false; Set-UiStatus ($script:UiText.BrowserOpened -f (Get-UiBrowser).Name) }
            } elseif ($script:SeenWindow -and -not $script:BrowserClosed) {
                $script:BrowserClosed = $true
                Add-Log $script:UiText.BrowserClosed 'Yellow'
                Set-UiStatus $script:UiText.BrowserClosed
            }
        }
        if ($script:LogDirty) {
            $script:LogDirty = $false
            $script:RtbLog.SelectionStart = $script:RtbLog.TextLength
            $script:RtbLog.ScrollToCaret()
        }
    } catch { Add-Log ('[window] ' + $_) 'Red' }
    finally { $script:InTick = $false; Update-UiState }
}

function Update-UiState {
    $u = $script:UiText
    $k = $script:Look
    $busy = [bool]$script:SearchJob
    $connecting = [bool]$script:ConnJob
    foreach ($b in @($script:BtnAuto, $script:BtnScan, $script:BtnDeep, $script:BtnSaved, $script:BtnSavedTest)) { $b.Enabled = -not $busy }
    $script:CmbSite.Enabled = -not $busy
    $script:BtnStop.Visible = $busy
    $script:BtnSkip.Visible = ($busy -and @('top100', 'deep') -contains $script:SearchMode -and -not $script:SearchStopped)
    $script:BtnClassic.Visible = ($busy -and [bool]$script:ClassicUntil)
    $script:BtnWorks.Visible = $script:Connected
    $script:BtnOpen.Visible = ($script:Connected -and $script:BrowserClosed)
    $script:BtnOpen.Enabled = (-not $script:ConnJob)
    $script:BtnNext.Visible = $script:Connected
    $script:BtnNext.Enabled = -not $connecting
    $script:BtnDiag.Visible = $script:Connected
    $script:BtnDiag.Enabled = -not $script:DiagJob
    # while searching, the round button means "stop", so disconnect gets its own button
    $script:BtnDisconnect.Visible = ($script:Connected -and $busy)
    $script:BtnConnect.Enabled = (-not $connecting -and $script:Grid.Rows.Count -gt 0)
    $script:BtnSavedConnect.Enabled = (-not $connecting -and $script:GridSaved.Rows.Count -gt 0)

    # the round button
    $state = 'idle'; $caption = $u.Quick
    if ($busy) { $state = 'search'; $caption = $u.Stop; if ($script:SearchStopped) { $caption = $u.Cancel } }
    elseif ($connecting) { $state = 'connecting'; $caption = $u.CancelConn }
    elseif ($script:Connected) { $state = 'on'; $caption = $u.Disconnect }
    if ($state -ne $script:PowerState -or $caption -ne $script:PowerCaption) {
        $script:PowerState = $state
        $script:PowerCaption = $caption
        $tip = $u.QuickTip
        if ($state -eq 'search') { $tip = $u.StopTip; if ($script:Faster) { $tip = $u.StopBestTip } } elseif ($state -eq 'on' -or $state -eq 'connecting') { $tip = $u.DisconnectTip }
        if ($state -eq 'connecting' -and $script:KeptWindow) { $tip = $u.CancelKeepTip }
        $script:Tips.SetToolTip($script:BtnPower, $tip)
        $script:BtnPower.AccessibleName = $caption
        $script:BtnPower.Invalidate()
    }

    # the small state line above the server name
    $chip = $u.ChipIdle; $color = $k.Faint
    if ($connecting) { $chip = $u.ChipConnect; $color = $k.Sky }
    elseif ($script:Connected) { $chip = $u.ChipOn; $color = $k.Green }
    elseif ($busy) { $chip = $u.ChipSearch; $color = $k.Amber }
    $script:LblState.Text = ([string][char]0x25CF) + ' ' + $chip
    $script:LblState.ForeColor = $color
    Update-UiAnimation
}

# every button runs through here, so an error shows up in the log
function Invoke-UiAction($action) {
    try { & $action } catch { Add-Log ('[window] ' + $_) 'Red' }
    finally { Update-UiState }
}

# ---------------- look: colors and drawing ----------------
function New-UiColor([int]$r, [int]$g, [int]$b) { return [System.Drawing.Color]::FromArgb($r, $g, $b) }

function Initialize-UiLook {
    $script:Look = @{
        Body = (New-UiColor 240 242 247); Card = (New-UiColor 255 255 255); Line = (New-UiColor 224 228 237)
        Head = (New-UiColor 247 248 252); Soft = (New-UiColor 234 238 255); Text = (New-UiColor 24 31 46)
        Muted = (New-UiColor 103 112 133); Accent = (New-UiColor 79 104 236); AccentDark = (New-UiColor 62 84 206)
        Hero = (New-UiColor 21 26 45); Panel = (New-UiColor 31 38 64); Button = (New-UiColor 45 54 88)
        Hover = (New-UiColor 61 72 114); Faint = (New-UiColor 152 164 194); Sky = (New-UiColor 129 154 255)
        Green = (New-UiColor 34 197 94); Amber = (New-UiColor 245 166 35); Red = (New-UiColor 248 113 113)
    }
}

# English or numbers inside Persian text keep their left-to-right order
function Format-Ltr([string]$s) {
    if (-not $s) { return '' }
    return (([string][char]0x202A) + $s + [char]0x202C)
}

function New-UiRound([System.Drawing.Rectangle]$r, [int]$radius) {
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $d = 2 * $radius
    $path.AddArc($r.X, $r.Y, $d, $d, 180, 90)
    $path.AddArc($r.Right - $d, $r.Y, $d, $d, 270, 90)
    $path.AddArc($r.Right - $d, $r.Bottom - $d, $d, $d, 0, 90)
    $path.AddArc($r.X, $r.Bottom - $d, $d, $d, 90, 90)
    $path.CloseFigure()
    return $path
}

# GDI text (shapes Persian correctly); by default one right-to-left line
function Write-UiText($g, [string]$text, $font, $color, [int]$x, [int]$y, [int]$w, [int]$h, [string]$flags) {
    if (-not $flags) { $flags = 'Right, VerticalCenter, RightToLeft, SingleLine, EndEllipsis, NoPrefix' }
    $rect = New-Object System.Drawing.Rectangle($x, $y, $w, $h)
    [System.Windows.Forms.TextRenderer]::DrawText($g, $text, $font, $rect, $color, [System.Windows.Forms.TextFormatFlags]$flags)
}

function Set-DoubleBuffered($control) {
    try { [System.Windows.Forms.Control].GetProperty('DoubleBuffered', [System.Reflection.BindingFlags]'Instance, NonPublic').SetValue($control, $true, $null) } catch {}
}

# the window icon: the same power sign as the main button
function New-UiIcon {
    $bmp = New-Object System.Drawing.Bitmap(64, 64)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'
    $br = New-Object System.Drawing.SolidBrush($script:Look.Accent)
    $g.FillEllipse($br, 1, 1, 62, 62)
    $br.Dispose()
    $pen = New-Object System.Drawing.Pen([System.Drawing.Color]::White, 7)
    $pen.StartCap = 'Round'; $pen.EndCap = 'Round'
    $g.DrawArc($pen, 17, 19, 30, 30, -60, 300)
    $g.DrawLine($pen, 32, 12, 32, 31)
    $pen.Dispose()
    $g.Dispose()
    return [System.Drawing.Icon]::FromHandle($bmp.GetHicon())
}

# ---------------- the round main button ----------------
# one button, by state: quick connect / stop / cancel / disconnect
function Invoke-PowerButton {
    $now = Get-Date
    if (($now - $script:PowerAt).TotalMilliseconds -lt 1000) { return }   # a double click counts once
    $script:PowerAt = $now
    if ($script:SearchJob) { Stop-Search }
    elseif ($script:ConnJob -and $script:KeptWindow) { Set-WindowOffline }   # cancel, the window stays
    elseif ($script:ConnJob -or $script:Connected) { Disconnect-Proxy }
    # quick connect is the saved V2Ray servers; with V2Ray switched off: a search
    elseif (@(Get-UiScanOff) -contains 'v2ray') { Start-Search 'full' }
    else { Start-Search 'quick' }
}

function Show-PowerButton($g, $area) {
    $k = $script:Look
    $g.SmoothingMode = 'AntiAlias'
    $g.Clear($k.Hero)
    $capH = Px 26
    $d = [Math]::Min($area.Width - (Px 20), $area.Height - $capH - (Px 18))
    if ($d -lt 20) { return }
    $x = [int](($area.Width - $d) / 2)
    $y = [int](($area.Height - $capH - $d - (Px 4)) / 2)
    $state = $script:PowerState
    $color = $k.Accent
    if ($state -eq 'search') { $color = $k.Amber } elseif ($state -eq 'on') { $color = $k.Green }

    $pad = Px 6
    $br = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(45, $color))
    $g.FillEllipse($br, ($x - $pad), ($y - $pad), ($d + 2 * $pad), ($d + 2 * $pad))
    $br.Dispose()
    $br = New-Object System.Drawing.SolidBrush($k.Hero)
    $g.FillEllipse($br, $x, $y, $d, $d)
    $br.Dispose()

    $pw = Px 5
    $ring = New-Object System.Drawing.Rectangle(($x + $pw), ($y + $pw), ($d - 2 * $pw), ($d - 2 * $pw))
    $spin = ($state -eq 'search' -or $state -eq 'connecting')
    $track = $color
    if ($spin) { $track = $k.Button }
    $pen = New-Object System.Drawing.Pen($track, $pw)
    $g.DrawEllipse($pen, $ring)
    $pen.Dispose()
    if ($spin) {
        $pen = New-Object System.Drawing.Pen($color, $pw)
        $pen.StartCap = 'Round'; $pen.EndCap = 'Round'
        $g.DrawArc($pen, $ring, $script:Spin, 100)
        $pen.Dispose()
    }

    $fill = $k.Panel
    if ($script:PowerHover) { $fill = $k.Button }
    if ($state -eq 'on') { $fill = New-UiColor 20 94 60; if ($script:PowerHover) { $fill = New-UiColor 25 116 73 } }
    $in = 2 * $pw
    $br = New-Object System.Drawing.SolidBrush($fill)
    $g.FillEllipse($br, ($x + $in), ($y + $in), ($d - 2 * $in), ($d - 2 * $in))
    $br.Dispose()

    $cx = $x + $d / 2.0; $cy = $y + $d / 2.0; $r = $d * 0.17
    $pen = New-Object System.Drawing.Pen([System.Drawing.Color]::White, (Px 5))
    $pen.StartCap = 'Round'; $pen.EndCap = 'Round'
    if ($state -eq 'search') {
        $side = $r * 1.4
        $br = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::White)
        $g.FillRectangle($br, [single]($cx - $side / 2), [single]($cy - $side / 2), [single]$side, [single]$side)
        $br.Dispose()
    } elseif ($state -eq 'connecting') {
        $s = $r * 0.75
        $g.DrawLine($pen, [single]($cx - $s), [single]($cy - $s), [single]($cx + $s), [single]($cy + $s))
        $g.DrawLine($pen, [single]($cx + $s), [single]($cy - $s), [single]($cx - $s), [single]($cy + $s))
    } else {
        $g.DrawArc($pen, [single]($cx - $r), [single]($cy - $r), [single](2 * $r), [single](2 * $r), [single](-60), [single]300)
        $g.DrawLine($pen, [single]$cx, [single]($cy - $r * 1.3), [single]$cx, [single]($cy - $r * 0.2))
    }
    $pen.Dispose()
    Write-UiText $g $script:PowerCaption $script:FontTitle ([System.Drawing.Color]::White) 0 ($y + $d + (Px 7)) $area.Width $capH 'HorizontalCenter, VerticalCenter, RightToLeft, SingleLine, NoPrefix'
}

function New-UiPower {
    $b = New-Object System.Windows.Forms.Button
    $b.Dock = 'Fill'
    $b.Margin = New-Object System.Windows.Forms.Padding(0)
    $b.FlatStyle = 'Flat'
    $b.FlatAppearance.BorderSize = 0
    $b.BackColor = $script:Look.Hero
    $b.FlatAppearance.MouseOverBackColor = $script:Look.Hero
    $b.FlatAppearance.MouseDownBackColor = $script:Look.Hero
    $b.Cursor = [System.Windows.Forms.Cursors]::Hand
    $b.Add_Click({ Invoke-UiAction { Invoke-PowerButton } })
    $b.Add_MouseEnter({ $script:PowerHover = $true; $this.Invalidate() })
    $b.Add_MouseLeave({ $script:PowerHover = $false; $this.Invalidate() })
    $b.Add_Paint({ param($src, $ev) try { Show-PowerButton $ev.Graphics $src.ClientRectangle } catch {} })
    return $b
}

# ---------------- live speed card with its graph ----------------
function Reset-Meter([string]$note) {
    $script:MeterView = $null
    $script:MeterNote = $note
    $script:History.Clear()
    $script:PnlMeter.Invalidate()
}

function Show-MeterCard($g, $area) {
    $k = $script:Look
    $g.SmoothingMode = 'AntiAlias'
    $g.Clear($k.Hero)
    $path = New-UiRound (New-Object System.Drawing.Rectangle(0, 0, ($area.Width - 1), ($area.Height - 1))) (Px 12)
    $br = New-Object System.Drawing.SolidBrush($k.Panel)
    $g.FillPath($br, $path)
    $br.Dispose(); $path.Dispose()

    $pad = Px 12
    $w = $area.Width - 2 * $pad
    $v = $script:MeterView
    $big = [string][char]0x2014
    $sub = ''; $state = $script:MeterNote; $color = $k.Faint
    if ($v) {
        $big = $v.Down; $sub = $v.Sub; $state = $v.State
        if ($v.Kind -eq 'flow') { $color = $k.Green } elseif ($v.Kind -eq 'nothing') { $color = $k.Red } else { $color = $k.Amber }
    } elseif (-not $state -and $script:Connected) { $state = $script:UiText.MWait }
    # label on the right, what the data is doing on the left
    Write-UiText $g $script:UiText.SpeedTitle $script:FontSmall $k.Faint $pad (Px 7) $w (Px 18) ''
    Write-UiText $g $state $script:FontSmall $color $pad (Px 7) ($w - (Px 50)) (Px 18) 'Left, VerticalCenter, RightToLeft, SingleLine, EndEllipsis, NoPrefix'
    Write-UiText $g $big $script:FontBig ([System.Drawing.Color]::White) $pad (Px 23) $w (Px 36) 'Right, VerticalCenter, SingleLine, NoPrefix'
    Write-UiText $g $sub $script:FontSmall $k.Faint $pad (Px 59) $w (Px 18) ''

    # download rate of the last minute, newest on the right
    $top = Px 82
    $h = $area.Height - $top - (Px 8)
    if ($h -lt (Px 10)) { return }
    $pen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(50, $k.Faint), 1)
    $g.DrawLine($pen, $pad, ($top + $h), ($pad + $w), ($top + $h))
    $pen.Dispose()
    $n = $script:History.Count
    if ($n -lt 2) { return }
    $max = 125000.0   # full height is at least 1 Mbit/s
    foreach ($value in $script:History) { if ($value -gt $max) { $max = $value } }
    $step = $w / 59.0
    $line = New-Object 'System.Drawing.PointF[]' $n
    for ($i = 0; $i -lt $n; $i++) {
        $ptx = $pad + $w - ($n - 1 - $i) * $step
        $pty = $top + $h - ([double]$script:History[$i] / $max) * ($h - 2)
        $line[$i] = New-Object System.Drawing.PointF([single]$ptx, [single]$pty)
    }
    $shape = New-Object 'System.Drawing.PointF[]' ($n + 2)
    [Array]::Copy($line, $shape, $n)
    $shape[$n] = New-Object System.Drawing.PointF([single]($pad + $w), [single]($top + $h))
    $shape[$n + 1] = New-Object System.Drawing.PointF($line[0].X, [single]($top + $h))
    $br = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(55, $k.Sky))
    $g.FillPolygon($br, $shape)
    $br.Dispose()
    $pen = New-Object System.Drawing.Pen($k.Sky, (Px 2))
    $g.DrawLines($pen, $line)
    $pen.Dispose()
}

# ---------------- thin progress line ----------------
function Show-ProgressLine($g, $area) {
    $g.Clear($script:Look.Body)
    $p = $script:PrgView
    if (-not $p.On) { return }
    $w = $area.Width; $h = $area.Height
    $br = New-Object System.Drawing.SolidBrush($script:Look.Line)
    $g.FillRectangle($br, 0, 0, $w, $h)
    $br.Dispose()
    $br = New-Object System.Drawing.SolidBrush($script:Look.Accent)
    if ($p.Marquee) {
        $seg = [int]($w * 0.25)
        $pos = [int](($script:Spin / 360.0) * ($w + $seg))
        $g.FillRectangle($br, ($w - $pos), 0, $seg, $h)
    } else {
        $fw = [int]($w * $p.Value / $p.Max)
        $g.FillRectangle($br, ($w - $fw), 0, $fw, $h)
    }
    $br.Dispose()
}

function Update-UiAnimation {
    if (-not $script:AnimTimer) { return }
    $on = ($script:PowerState -eq 'search' -or $script:PowerState -eq 'connecting' -or $script:PrgView.Marquee)
    if ($script:AnimTimer.Enabled -ne $on) { $script:AnimTimer.Enabled = $on }
}

# ---------------- building blocks ----------------
function Set-UiButtonLook($b, [string]$kind) {
    $k = $script:Look
    $b.FlatStyle = 'Flat'
    $b.UseVisualStyleBackColor = $false
    $b.Cursor = [System.Windows.Forms.Cursors]::Hand
    $b.FlatAppearance.BorderSize = 0
    switch ($kind) {
        'primary' {
            $b.BackColor = $k.Accent; $b.ForeColor = $k.Card; $b.FlatAppearance.MouseOverBackColor = $k.AccentDark
            $b.Add_EnabledChanged({ if ($this.Enabled) { $this.BackColor = $script:Look.Accent } else { $this.BackColor = $script:Look.Line } })
        }
        'hero' { $b.BackColor = $k.Button; $b.ForeColor = $k.Card; $b.FlatAppearance.MouseOverBackColor = $k.Hover }
        'warn' { $b.BackColor = (New-UiColor 254 243 199); $b.ForeColor = (New-UiColor 146 64 14); $b.FlatAppearance.MouseOverBackColor = (New-UiColor 253 230 138) }
        default {
            $b.BackColor = $k.Card; $b.ForeColor = $k.Text; $b.FlatAppearance.BorderSize = 1
            $b.FlatAppearance.BorderColor = $k.Line; $b.FlatAppearance.MouseOverBackColor = $k.Soft
        }
    }
}

function New-UiButton([string]$text, [scriptblock]$onClick, [string]$tip, [string]$kind) {
    $b = New-Object System.Windows.Forms.Button
    $b.Text = $text
    $b.AutoSize = $true
    $b.AutoSizeMode = 'GrowAndShrink'
    $b.MinimumSize = New-Object System.Drawing.Size((Px 76), (Px 32))
    $b.Padding = New-Object System.Windows.Forms.Padding((Px 6), 0, (Px 6), 0)
    $b.Margin = New-Object System.Windows.Forms.Padding((Px 3), 0, (Px 3), 0)
    Set-UiButtonLook $b $kind
    $b.Tag = $onClick
    $b.Add_Click({ Invoke-UiAction $this.Tag })
    if ($tip) { $script:Tips.SetToolTip($b, $tip) }
    return $b
}

function New-UiLabel([string]$text) {
    $l = New-Object System.Windows.Forms.Label
    $l.Text = $text
    $l.AutoSize = $true
    $l.UseMnemonic = $false
    $l.Margin = New-Object System.Windows.Forms.Padding((Px 8), (Px 7), (Px 3), 0)
    return $l
}

# a label filling its cell (the text sits on the right in this right-to-left window)
function New-UiLine([string]$text, $font, $color) {
    $l = New-Object System.Windows.Forms.Label
    $l.Text = $text
    $l.AutoSize = $false
    $l.Dock = 'Fill'
    $l.Margin = New-Object System.Windows.Forms.Padding(0)
    $l.TextAlign = 'MiddleLeft'
    $l.AutoEllipsis = $true
    $l.UseMnemonic = $false
    if ($font) { $l.Font = $font }
    if ($color) { $l.ForeColor = $color }
    return $l
}

function New-UiPanel([string]$dock, $color) {
    $p = New-Object System.Windows.Forms.Panel
    $p.Dock = $dock
    $p.Margin = New-Object System.Windows.Forms.Padding(0)
    if ($color) { $p.BackColor = $color }
    return $p
}

# one line of controls
function New-UiRow {
    $p = New-Object System.Windows.Forms.FlowLayoutPanel
    $p.WrapContents = $false
    $p.Dock = 'Fill'
    $p.Margin = New-Object System.Windows.Forms.Padding(0)
    return $p
}

# a table with fixed sizes, -1 = takes the rest (no auto-sizing, so nothing can collapse)
function New-UiTable([array]$cols, [array]$rows) {
    $t = New-Object System.Windows.Forms.TableLayoutPanel
    $t.Dock = 'Fill'
    $t.Margin = New-Object System.Windows.Forms.Padding(0)
    $t.ColumnCount = $cols.Count
    $t.RowCount = $rows.Count
    foreach ($w in $cols) {
        if ($w -lt 0) { [void]$t.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent, 100))) }
        else { [void]$t.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute, $w))) }
    }
    foreach ($h in $rows) {
        if ($h -lt 0) { [void]$t.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Percent, 100))) }
        else { [void]$t.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute, $h))) }
    }
    return $t
}

function New-UiCombo {
    $c = New-Object System.Windows.Forms.ComboBox
    $c.DropDownStyle = 'DropDownList'
    $c.RightToLeft = 'No'
    $c.FlatStyle = 'Flat'
    $c.Dock = 'Fill'
    $c.Margin = New-Object System.Windows.Forms.Padding((Px 3), (Px 2), (Px 3), 0)
    return $c
}

# ---------------- tables ----------------
function New-UiGrid([array]$columns, [string]$empty) {
    $k = $script:Look
    $g = New-Object System.Windows.Forms.DataGridView
    $g.Dock = 'Fill'
    $g.RightToLeft = 'Yes'
    $g.ReadOnly = $true
    $g.AllowUserToAddRows = $false
    $g.AllowUserToDeleteRows = $false
    $g.AllowUserToResizeRows = $false
    $g.RowHeadersVisible = $false
    $g.MultiSelect = $false
    $g.SelectionMode = 'FullRowSelect'
    $g.BorderStyle = 'None'
    $g.BackgroundColor = $k.Card
    $g.CellBorderStyle = 'SingleHorizontal'
    $g.GridColor = $k.Body
    $g.EnableHeadersVisualStyles = $false
    $g.ColumnHeadersBorderStyle = 'None'
    $g.ColumnHeadersHeightSizeMode = 'DisableResizing'
    $g.ColumnHeadersHeight = (Px 34)
    $h = $g.ColumnHeadersDefaultCellStyle
    $h.BackColor = $k.Head; $h.ForeColor = $k.Muted; $h.SelectionBackColor = $k.Head; $h.SelectionForeColor = $k.Muted
    $h.Font = $script:FontSmallBold
    $h.WrapMode = 'False'
    $c = $g.DefaultCellStyle
    $c.BackColor = $k.Card; $c.ForeColor = $k.Text; $c.SelectionBackColor = $k.Soft; $c.SelectionForeColor = $k.Text
    $c.Padding = New-Object System.Windows.Forms.Padding((Px 4), 0, (Px 4), 0)
    $g.AutoSizeColumnsMode = 'Fill'
    $g.RowTemplate.Height = (Px 30)
    foreach ($col in $columns) {
        $i = $g.Columns.Add($col[0], $col[1])
        $g.Columns[$i].FillWeight = $col[2]
        $g.Columns[$i].MinimumWidth = (Px $col[3])
    }
    $g.AccessibleDescription = $empty
    $g.Add_Paint({ param($src, $ev) try { Show-GridHint $src $ev.Graphics } catch {} })
    $g.Add_KeyDown({ param($src, $ev)
            if (-not $ev.Control -or $ev.KeyCode -ne 'C' -or -not $src.CurrentRow) { return }
            $values = @(foreach ($cell in $src.CurrentRow.Cells) { $v = [string]$cell.Value; if ($v) { $v } })
            $text = ($values -join "`t") -replace '[\u202A\u202C]', ''
            # if this fails, the grid's own copy still runs
            try { [System.Windows.Forms.Clipboard]::SetText($text); $ev.Handled = $true } catch {}
        })
    Set-DoubleBuffered $g
    return $g
}

function Set-UiCentered($grid, [array]$names) {
    foreach ($n in $names) {
        $grid.Columns[$n].HeaderCell.Style.Alignment = 'MiddleCenter'
        $grid.Columns[$n].DefaultCellStyle.Alignment = 'MiddleCenter'
    }
}

# an empty table says what to do
function Show-GridHint($grid, $g) {
    if ($grid.Rows.Count -gt 0) { return }
    $top = $grid.ColumnHeadersHeight
    $h = Px 56
    $y = $top + [Math]::Max(0, [int](($grid.ClientSize.Height - $top - $h) / 2))
    Write-UiText $g ([string]$grid.AccessibleDescription) $script:Frm.Font $script:Look.Muted (Px 10) $y ($grid.ClientSize.Width - (Px 20)) $h 'HorizontalCenter, RightToLeft, WordBreak, NoPrefix'
}

# the quality column is drawn as a colored badge
function Show-CatBadge($grid, $ev) {
    $url = [string]$grid.Rows[$ev.RowIndex].Tag
    $cat = ''
    if ($script:Rows.ContainsKey($url)) { $cat = $script:Rows[$url].Cat }
    $ev.PaintBackground($ev.CellBounds, $true)
    $text = [string]$ev.FormattedValue
    $cell = $ev.CellBounds
    $w = [Math]::Min([System.Windows.Forms.TextRenderer]::MeasureText($text, $script:FontSmallBold).Width + (Px 16), $cell.Width - (Px 4))
    $h = Px 21
    $rect = New-Object System.Drawing.Rectangle(($cell.X + [int](($cell.Width - $w) / 2)), ($cell.Y + [int](($cell.Height - $h) / 2)), $w, $h)
    $colors = Get-CatColors $cat
    $g = $ev.Graphics
    $old = $g.SmoothingMode
    $g.SmoothingMode = 'AntiAlias'
    $path = New-UiRound $rect ([int][Math]::Floor($h / 2))
    $br = New-Object System.Drawing.SolidBrush($colors[0])
    $g.FillPath($br, $path)
    $br.Dispose(); $path.Dispose()
    $g.SmoothingMode = $old
    Write-UiText $g $text $script:FontSmallBold $colors[1] $rect.X $rect.Y $rect.Width $rect.Height 'HorizontalCenter, VerticalCenter, RightToLeft, SingleLine, NoPrefix'
    $ev.Handled = $true
}

# ---------------- pages ----------------
function New-UiNav([string]$key, [string]$text) {
    $k = $script:Look
    $b = New-Object System.Windows.Forms.Button
    $b.Text = $text
    $b.Tag = $key
    $b.AutoSize = $true
    $b.MinimumSize = New-Object System.Drawing.Size((Px 92), (Px 40))
    $b.Margin = New-Object System.Windows.Forms.Padding(0)
    $b.Padding = New-Object System.Windows.Forms.Padding((Px 8), 0, (Px 8), 0)
    $b.FlatStyle = 'Flat'
    $b.FlatAppearance.BorderSize = 0
    $b.FlatAppearance.MouseOverBackColor = $k.Head
    $b.BackColor = $k.Card
    $b.ForeColor = $k.Muted
    $b.Font = $script:FontBold
    $b.Cursor = [System.Windows.Forms.Cursors]::Hand
    $b.Add_Click({ $page = [string]$this.Tag; Invoke-UiAction { Show-Page $page } })
    $b.Add_Paint({ param($src, $ev)
            if ($script:Page -ne [string]$src.Tag) { return }
            $br = New-Object System.Drawing.SolidBrush($script:Look.Accent)
            $ev.Graphics.FillRectangle($br, (Px 12), ($src.Height - (Px 3)), ($src.Width - (Px 24)), (Px 3))
            $br.Dispose()
        })
    return $b
}

function Show-Page([string]$name) {
    $script:Page = $name
    foreach ($key in @($script:Pages.Keys)) { if ($key -ne $name) { $script:Pages[$key].Visible = $false } }
    $script:Pages[$name].Visible = $true
    foreach ($b in $script:NavButtons) {
        if ([string]$b.Tag -eq $name) { $b.ForeColor = $script:Look.Accent } else { $b.ForeColor = $script:Look.Muted }
        $b.Invalidate()
    }
    if ($name -eq 'saved') { Load-SavedGrid }
}

function Add-UiPage([string]$key, $content) {
    $p = New-UiPanel 'Fill' $script:Look.Card
    $p.Padding = New-Object System.Windows.Forms.Padding((Px 8), (Px 4), (Px 8), (Px 8))
    $p.Controls.Add($content)
    $p.Visible = $false
    $script:PageHost.Controls.Add($p)
    $script:Pages[$key] = $p
}

function Build-ResultsPage {
    $u = $script:UiText
    $script:Grid = New-UiGrid @(@('mark', '', 3, 26), @('cat', $u.ColClass, 11, 100), @('ping', $u.ColPing, 6, 52),
        @('country', $u.ColCountry, 14, 100), @('server', $u.ColServer, 33, 170), @('status', $u.ColStatus, 33, 150)) $u.EmptyResults
    $script:Grid.Columns[2].ValueType = [int]
    Set-UiCentered $script:Grid @('cat', 'ping')
    $script:Grid.Add_CellDoubleClick({ param($src, $ev)
            if ($ev.RowIndex -ge 0) { Invoke-UiAction { $row = $script:Grid.Rows[$ev.RowIndex]; if ($row) { Connect-Proxy ([string]$row.Tag) (Get-GridQueue ([string]$row.Tag)) $false } } }
        })
    $script:Grid.Add_CellPainting({ param($src, $ev)
            if ($ev.RowIndex -ge 0 -and $ev.ColumnIndex -eq 1) { try { Show-CatBadge $src $ev } catch {} }
        })
    $bar = New-UiRow
    $bar.Dock = 'Bottom'
    $bar.Height = (Px 42)
    $bar.Padding = New-Object System.Windows.Forms.Padding(0, (Px 8), 0, 0)
    $script:BtnConnect = New-UiButton $u.Connect { $row = $script:Grid.CurrentRow; if ($row) { Connect-Proxy ([string]$row.Tag) (Get-GridQueue ([string]$row.Tag)) $false } } '' 'primary'
    $bar.Controls.Add($script:BtnConnect)
    $script:LnkScan = New-UiLabel ''
    $script:LnkScan.ForeColor = $script:Look.Accent
    $script:LnkScan.Cursor = [System.Windows.Forms.Cursors]::Hand
    $script:LnkScan.Visible = $false
    $script:LnkScan.Add_Click({ Invoke-UiAction { Show-Page 'search' } })
    $script:Tips.SetToolTip($script:LnkScan, $u.TabSearch)
    $bar.Controls.Add($script:LnkScan)
    $hint = New-UiLabel $u.GridHint
    $hint.ForeColor = $script:Look.Muted
    $bar.Controls.Add($hint)
    $p = New-UiPanel 'Fill' $script:Look.Card
    $p.Controls.Add($script:Grid)
    $p.Controls.Add($bar)
    Add-UiPage 'results' $p
}

function Build-SavedPage {
    $u = $script:UiText
    $script:GridSaved = New-UiGrid @(@('ping', $u.ColPing, 10, 70), @('cc', $u.ColCountry, 8, 56),
        @('date', $u.ColDate, 20, 120), @('server', $u.ColServer, 62, 220)) $u.EmptySaved
    foreach ($c in $script:GridSaved.Columns) { $c.SortMode = 'NotSortable' }
    Set-UiCentered $script:GridSaved @('ping', 'cc')
    $script:GridSaved.Add_CellDoubleClick({ param($src, $ev) if ($ev.RowIndex -ge 0) { Invoke-UiAction { Connect-Saved $script:GridSaved.Rows[$ev.RowIndex] } } })
    $bar = New-UiRow
    $bar.Dock = 'Bottom'
    $bar.Height = (Px 42)
    $bar.Padding = New-Object System.Windows.Forms.Padding(0, (Px 8), 0, 0)
    $script:BtnSavedConnect = New-UiButton $u.SavedConnect { Connect-Saved } '' 'primary'
    $script:BtnSavedTest = New-UiButton $u.TestSaved { Start-Search 'saved' } $u.TestSavedTip
    $bar.Controls.Add($script:BtnSavedConnect)
    $bar.Controls.Add($script:BtnSavedTest)
    $bar.Controls.Add((New-UiButton $u.SavedReload { Load-SavedGrid } ''))
    $bar.Controls.Add((New-UiButton $u.SavedOpen { if (Test-Path $SaveFile) { [void][System.Diagnostics.Process]::Start('notepad.exe', ('"' + $SaveFile + '"')) } } ''))
    $path = New-UiLabel ($u.SavedFile + ' ' + (Format-Ltr ([string]$SaveFile)))
    $path.ForeColor = $script:Look.Muted
    $bar.Controls.Add($path)
    $p = New-UiPanel 'Fill' $script:Look.Card
    $p.Controls.Add($script:GridSaved)
    $p.Controls.Add($bar)
    Add-UiPage 'saved' $p
}

function Build-MinePage {
    $k = $script:Look; $u = $script:UiText
    $t = New-UiTable @(-1) @((Px 44), -1, (Px 42))
    $help = New-UiLine $u.MineHelp $null $k.Muted
    $help.AutoEllipsis = $false
    $t.Controls.Add($help, 0, 0)
    $frame = New-UiPanel 'Fill' $k.Line
    $frame.Padding = New-Object System.Windows.Forms.Padding(1)
    $inner = New-UiPanel 'Fill' $k.Card
    $inner.Padding = New-Object System.Windows.Forms.Padding((Px 6))
    $script:TxtMine = New-Object System.Windows.Forms.TextBox
    $script:TxtMine.Multiline = $true
    $script:TxtMine.ScrollBars = 'Both'
    $script:TxtMine.WordWrap = $false
    $script:TxtMine.AcceptsReturn = $true
    $script:TxtMine.MaxLength = 0
    $script:TxtMine.RightToLeft = 'No'
    $script:TxtMine.BorderStyle = 'None'
    $script:TxtMine.Font = New-Object System.Drawing.Font('Consolas', 9.5)
    $script:TxtMine.Dock = 'Fill'
    $inner.Controls.Add($script:TxtMine)
    $frame.Controls.Add($inner)
    $t.Controls.Add($frame, 0, 1)
    $bar = New-UiRow
    $bar.Padding = New-Object System.Windows.Forms.Padding(0, (Px 8), 0, 0)
    $bar.Controls.Add((New-UiButton $u.Save { Save-Mine } '' 'primary'))
    $t.Controls.Add($bar, 0, 2)
    Add-UiPage 'mine' $t
}

# ---------------- what a search looks at ----------------
# one row of ticks: name, label, name, label ... (settings.txt keeps the unticked names)
function Add-ScanRow($table, [int]$row, [string]$title, [array]$ticks) {
    $table.Controls.Add((New-UiLine $title $script:FontBold $null), 0, $row)
    $f = New-UiRow
    $f.Padding = New-Object System.Windows.Forms.Padding(0, (Px 8), 0, 0)
    $off = @(Get-UiScanOff)
    for ($i = 0; $i -lt $ticks.Count; $i += 2) {
        $c = New-Object System.Windows.Forms.CheckBox
        $c.Name = $ticks[$i]
        $c.Text = $ticks[$i + 1]
        $c.AutoSize = $true
        $c.Margin = New-Object System.Windows.Forms.Padding((Px 3), 0, (Px 16), 0)
        $c.Checked = ($off -notcontains $ticks[$i])
        $f.Controls.Add($c)
        $script:ScanKeys += $ticks[$i]
        $script:ScanBoxes[$ticks[$i]] = $c
    }
    $table.Controls.Add($f, 1, $row)
}

function Set-ScanTick($box) {
    $key = [string]$box.Name
    # one kind of server, one V2Ray type and one V2Ray list always stay ticked
    foreach ($group in @('v2ray http socks5', 'vless vmess trojan ss hy2', 'iran big own')) {
        $keys = $group.Split(' ')
        if ($keys -contains $key -and @($keys | Where-Object { $script:ScanBoxes[$_].Checked }).Count -eq 0) {
            $box.Checked = $true
            Set-UiStatus $script:UiText.ScanNone
            return
        }
    }
    $script:Cfg.SCANOFF = @($script:ScanKeys | Where-Object { -not $script:ScanBoxes[$_].Checked }) -join ','
    Save-UiSettings
    Update-ScanTicks
}

# greys out what does not matter now and says on the results page what is left out
function Update-ScanTicks {
    $v2 = $script:ScanBoxes['v2ray'].Checked
    foreach ($key in @('vless', 'vmess', 'trojan', 'ss', 'hy2', 'iran', 'big', 'own')) { $script:ScanBoxes[$key].Enabled = $v2 }
    $script:ChkClassic.Enabled = ($v2 -and ($script:ScanBoxes['http'].Checked -or $script:ScanBoxes['socks5'].Checked))
    $note = Get-UiScanNote
    $script:LnkScan.Text = $note
    $script:LnkScan.Visible = [bool]$note
}

function Reset-ScanTicks {
    foreach ($key in $script:ScanKeys) { $script:ScanBoxes[$key].Checked = $true }
    $script:ChkClassic.Checked = $false
}

function Build-SearchPage {
    $k = $script:Look; $u = $script:UiText
    $t = New-UiTable @((Px 160), -1) @((Px 36), (Px 36), (Px 36), (Px 36), (Px 40), (Px 34), (Px 44))
    $t.Dock = 'Top'
    $t.Height = (Px 262)

    $script:ScanKeys = @()
    $script:ScanBoxes = @{}
    Add-ScanRow $t 0 $u.ScanWhat @('v2ray', 'V2Ray', 'http', 'HTTP / HTTPS', 'socks5', 'SOCKS5')
    Add-ScanRow $t 1 $u.ScanProto @('vless', 'VLESS', 'vmess', 'VMess', 'trojan', 'Trojan', 'ss', 'Shadowsocks', 'hy2', 'Hysteria2')
    Add-ScanRow $t 2 $u.ScanLists @('iran', $u.ScanIran, 'big', $u.ScanBig, 'own', $u.ScanOwn)

    $t.Controls.Add((New-UiLine $u.ScanProxy $script:FontBold $null), 0, 3)
    $script:ChkClassic = New-Object System.Windows.Forms.CheckBox
    $script:ChkClassic.Text = $u.ScanClassic
    $script:ChkClassic.AutoSize = $true
    $script:ChkClassic.Anchor = 'Left'
    $script:ChkClassic.Checked = ($script:Cfg.SCANCLASSIC -eq 'ALWAYS')
    $t.Controls.Add($script:ChkClassic, 1, 3)

    $t.Controls.Add((New-UiLine $u.SetCountry $script:FontBold $null), 0, 4)
    $f2 = New-UiRow
    $f2.Padding = New-Object System.Windows.Forms.Padding(0, (Px 7), 0, 0)
    $script:CmbCountry = New-Object System.Windows.Forms.ComboBox
    $script:CmbCountry.DropDownStyle = 'DropDown'
    $script:CmbCountry.Width = (Px 180)
    [void]$script:CmbCountry.Items.Add($u.AnyCountry)
    foreach ($c in $u.Countries.Split('|')) { [void]$script:CmbCountry.Items.Add($c) }
    $script:CmbCountry.Text = $u.AnyCountry
    if ($script:Cfg.WANTCC) {
        $script:CmbCountry.Text = $script:Cfg.WANTCC
        foreach ($c in $u.Countries.Split('|')) { if ($c.StartsWith($script:Cfg.WANTCC + ' ')) { $script:CmbCountry.Text = $c } }
    }
    $f2.Controls.Add($script:CmbCountry)
    $hint = New-UiLabel $u.CountryHelp
    $hint.ForeColor = $k.Muted
    $hint.Margin = New-Object System.Windows.Forms.Padding((Px 8), (Px 4), (Px 3), 0)
    $f2.Controls.Add($hint)
    $t.Controls.Add($f2, 1, 4)

    $script:ChkExcl = New-Object System.Windows.Forms.CheckBox
    $script:ChkExcl.Text = $u.SetExcl
    $script:ChkExcl.AutoSize = $true
    $script:ChkExcl.Anchor = 'Left'
    $script:ChkExcl.Checked = ($script:Cfg.EXCL -eq 'ON')
    $t.Controls.Add($script:ChkExcl, 1, 5)

    $f3 = New-UiRow
    $f3.Padding = New-Object System.Windows.Forms.Padding(0, (Px 8), 0, 0)
    $script:BtnScanAll = New-UiButton $u.ScanAll { Reset-ScanTicks } ''
    $f3.Controls.Add($script:BtnScanAll)
    $note = New-UiLabel $u.ScanHint
    $note.ForeColor = $k.Muted
    $f3.Controls.Add($note)
    $t.Controls.Add($f3, 1, 6)

    # the handlers come last, so filling in the saved values does not fire them
    foreach ($c in @($script:ScanBoxes.Values)) { $c.Add_CheckedChanged({ $box = $this; Invoke-UiAction { Set-ScanTick $box } }) }
    $script:ChkClassic.Add_CheckedChanged({ Invoke-UiAction { $script:Cfg.SCANCLASSIC = ''; if ($script:ChkClassic.Checked) { $script:Cfg.SCANCLASSIC = 'ALWAYS' }; Save-UiSettings } })
    $script:ChkExcl.Add_CheckedChanged({ Invoke-UiAction { $script:Cfg.EXCL = 'OFF'; if ($script:ChkExcl.Checked) { $script:Cfg.EXCL = 'ON' }; Save-UiSettings } })
    $script:CmbCountry.Add_TextChanged({ Invoke-UiAction {
                $v = ([string]$script:CmbCountry.Text).Trim()
                $cc = ''
                if ($v -match '^([A-Za-z]{2})(\s|$)') { $cc = $matches[1].ToUpper() }
                if ($cc -ne $script:Cfg.WANTCC) { $script:Cfg.WANTCC = $cc; Save-UiSettings }
            } })
    Update-ScanTicks

    $p = New-UiPanel 'Fill' $k.Card
    $p.AutoScroll = $true
    $p.Controls.Add($t)
    Add-UiPage 'search' $p
}

function Build-SettingsPage {
    $k = $script:Look; $u = $script:UiText
    $t = New-UiTable @((Px 190), -1) @((Px 40), (Px 40), (Px 50), (Px 40))
    $t.Dock = 'Top'
    $t.Height = (Px 170)

    $t.Controls.Add((New-UiLine $u.SetLoc $script:FontBold $null), 0, 0)
    $script:ChkLoc = New-Object System.Windows.Forms.CheckBox
    $script:ChkLoc.Text = $u.SetLocMatch
    $script:ChkLoc.AutoSize = $true
    $script:ChkLoc.Anchor = 'Left'
    $script:ChkLoc.Checked = ($script:Cfg.LOCSPOOF -eq '1')
    $t.Controls.Add($script:ChkLoc, 1, 0)

    $t.Controls.Add((New-UiLine $u.SetScope $script:FontBold $null), 0, 1)
    $f = New-UiRow
    $f.Padding = New-Object System.Windows.Forms.Padding(0, (Px 8), 0, 0)
    $script:RadBrowser = New-Object System.Windows.Forms.RadioButton
    $script:RadBrowser.Text = $u.ScopeBrowser
    $script:RadBrowser.AutoSize = $true
    $script:RadWindows = New-Object System.Windows.Forms.RadioButton
    $script:RadWindows.Text = $u.ScopeWindows
    $script:RadWindows.AutoSize = $true
    if ($script:Cfg.LOCSCOPE -eq 'WINDOWS') { $script:RadWindows.Checked = $true } else { $script:RadBrowser.Checked = $true }
    $f.Controls.Add($script:RadBrowser)
    $f.Controls.Add($script:RadWindows)
    $t.Controls.Add($f, 1, 1)

    $script:BtnText = New-UiButton $u.TextMenu { Open-TextMenu } $u.TextMenuTip
    $script:BtnText.Anchor = 'Left'
    $t.Controls.Add($script:BtnText, 1, 2)
    $t.Controls.Add((New-UiLine $u.DefTitle $script:FontBold $null), 0, 3)
    $f4 = New-UiRow
    $f4.Padding = New-Object System.Windows.Forms.Padding(0, (Px 8), 0, 0)
    $script:BtnDef = New-UiButton $u.DefBtn { Defender-Click } $u.DefBtnTip
    $script:BtnDef.Anchor = 'Left'
    $script:LblDef = New-UiLabel ''
    $f4.Controls.Add($script:BtnDef)
    $f4.Controls.Add($script:LblDef)
    $t.Controls.Add($f4, 1, 3)
    Update-DefenderLabel

    # the handlers come last, so filling in the saved values does not fire them
    $script:ChkLoc.Add_CheckedChanged({ Invoke-UiAction { $script:Cfg.LOCSPOOF = '0'; if ($script:ChkLoc.Checked) { $script:Cfg.LOCSPOOF = '1' }; Save-UiSettings } })
    $script:RadWindows.Add_CheckedChanged({ Invoke-UiAction {
                if (-not $script:RadWindows.Checked) { $script:Cfg.LOCSCOPE = 'BROWSER' }
                elseif ((Show-Ask $script:UiText.ScopeAsk) -eq 'Yes') { $script:Cfg.LOCSCOPE = 'WINDOWS' }
                else { $script:RadBrowser.Checked = $true }
                Save-UiSettings
            } })

    $p = New-UiPanel 'Fill' $k.Card
    $p.AutoScroll = $true
    $p.Controls.Add($t)
    Add-UiPage 'settings' $p
}

function Build-LogPage {
    $dark = New-UiColor 17 20 32
    $script:RtbLog = New-Object System.Windows.Forms.RichTextBox
    $script:RtbLog.Dock = 'Fill'
    $script:RtbLog.ReadOnly = $true
    $script:RtbLog.RightToLeft = 'No'
    $script:RtbLog.WordWrap = $false
    $script:RtbLog.BorderStyle = 'None'
    $script:RtbLog.BackColor = $dark
    $script:RtbLog.ForeColor = [System.Drawing.Color]::Gainsboro
    $script:RtbLog.Font = New-Object System.Drawing.Font('Consolas', 9)
    $p = New-UiPanel 'Fill' $dark
    $p.Padding = New-Object System.Windows.Forms.Padding((Px 8))
    $p.Controls.Add($script:RtbLog)
    Add-UiPage 'log' $p
}

function Build-Pages {
    $k = $script:Look; $u = $script:UiText
    $wrap = New-UiPanel 'Fill' $k.Body
    $wrap.Padding = New-Object System.Windows.Forms.Padding((Px 12), (Px 8), (Px 12), (Px 12))
    $frame = New-UiPanel 'Fill' $k.Line
    $frame.Padding = New-Object System.Windows.Forms.Padding(1)
    $card = New-UiPanel 'Fill' $k.Card
    $script:PageHost = New-UiPanel 'Fill' $k.Card
    $rule = New-UiPanel 'Top' $k.Line
    $rule.Height = 1
    $nav = New-UiRow
    $nav.Dock = 'Top'
    $nav.Height = (Px 40)
    $script:NavButtons = @()
    foreach ($x in @(@('results', $u.TabResults), @('saved', ($u.TabSaved -f 0)), @('mine', $u.TabMine), @('search', $u.TabSearch), @('settings', $u.TabSettings), @('log', $u.TabLog))) {
        $b = New-UiNav $x[0] $x[1]
        $nav.Controls.Add($b)
        $script:NavButtons += $b
    }
    $script:NavSaved = $script:NavButtons[1]
    $script:Pages = @{}
    Build-ResultsPage
    Build-SavedPage
    Build-MinePage
    Build-SearchPage
    Build-SettingsPage
    Build-LogPage
    $card.Controls.Add($script:PageHost)
    $card.Controls.Add($rule)
    $card.Controls.Add($nav)
    $frame.Controls.Add($card)
    $wrap.Controls.Add($frame)
    Show-Page 'results'
    return $wrap
}

# ---------------- top: main button, connection, live speed ----------------
function Build-Hero {
    $k = $script:Look; $u = $script:UiText
    $hero = New-UiPanel 'Top' $k.Hero
    $hero.Height = (Px 176)
    $hero.Padding = New-Object System.Windows.Forms.Padding((Px 12), (Px 10), (Px 12), (Px 10))
    $t = New-UiTable @((Px 146), -1, (Px 290)) @(-1)

    $script:BtnPower = New-UiPower
    $t.Controls.Add($script:BtnPower, 0, 0)

    $info = New-UiTable @(-1) @((Px 22), (Px 32), (Px 24), -1, (Px 36))
    $info.Padding = New-Object System.Windows.Forms.Padding((Px 10), (Px 6), (Px 10), 0)
    $script:LblState = New-UiLine '' $script:FontBold $k.Faint
    $script:LblConn = New-UiLine $u.NotConn $script:FontHead ([System.Drawing.Color]::White)
    $script:LblInfo = New-UiLine '' $null $k.Faint
    $info.Controls.Add($script:LblState, 0, 0)
    $info.Controls.Add($script:LblConn, 0, 1)
    $info.Controls.Add($script:LblInfo, 0, 2)
    $f = New-UiRow
    $script:BtnWorks = New-UiButton $u.Works { Confirm-Works } $u.WorksTip 'hero'
    $script:BtnNext = New-UiButton $u.Next { Invoke-NextProxy } $u.NextTip 'hero'
    $script:BtnDiag = New-UiButton $u.Diag { Start-Diag } $u.DiagTip 'hero'
    $script:BtnOpen = New-UiButton $u.OpenBrowser { Open-ArenaBrowser } $u.OpenBrowserTip 'hero'
    $script:BtnDisconnect = New-UiButton $u.Disconnect { Disconnect-Proxy } $u.DisconnectTip 'hero'
    foreach ($b in @($script:BtnOpen, $script:BtnWorks, $script:BtnNext, $script:BtnDiag, $script:BtnDisconnect)) { $b.Visible = $false; $f.Controls.Add($b) }
    $info.Controls.Add($f, 0, 4)
    $t.Controls.Add($info, 1, 0)

    $script:PnlMeter = New-UiPanel 'Fill' $k.Hero
    Set-DoubleBuffered $script:PnlMeter
    $script:PnlMeter.Add_Paint({ param($src, $ev) try { Show-MeterCard $ev.Graphics $src.ClientRectangle } catch {} })
    $script:PnlMeter.Add_Resize({ $this.Invalidate() })
    $t.Controls.Add($script:PnlMeter, 2, 0)
    $script:HeroCols = $t.ColumnStyles

    $hero.Controls.Add($t)
    $script:Hero = $hero
    return $hero
}

# ---------------- other actions, site and browser ----------------
function Build-Toolbar {
    $k = $script:Look; $u = $script:UiText
    $wrap = New-UiPanel 'Top' $k.Body
    $wrap.Height = (Px 62)
    $wrap.Padding = New-Object System.Windows.Forms.Padding((Px 12), (Px 8), (Px 12), 0)
    $t = New-UiTable @(-1, (Px 286)) @(-1)
    $bar = New-UiRow
    $bar.Padding = New-Object System.Windows.Forms.Padding(0, (Px 17), 0, 0)
    $script:BtnLast = New-UiButton $u.Last { Open-Last } $u.LastTip
    $script:BtnAuto = New-UiButton $u.Auto { Start-Search 'fast' } $u.AutoTip
    $script:BtnScan = New-UiButton $u.Scan { Start-Search 'top100' } $u.ScanTip
    $script:BtnDeep = New-UiButton $u.Deep { Start-Search 'deep' } $u.DeepTip
    $script:BtnSaved = New-UiButton $u.TestSaved { Start-Search 'saved' } $u.TestSavedTip
    foreach ($b in @($script:BtnLast, $script:BtnAuto, $script:BtnScan, $script:BtnDeep, $script:BtnSaved)) { $bar.Controls.Add($b) }
    $t.Controls.Add($bar, 0, 0)

    $p = New-UiTable @((Px 122), -1) @((Px 18), -1)
    $p.Controls.Add((New-UiLine $u.Site $script:FontSmall $k.Muted), 0, 0)
    $p.Controls.Add((New-UiLine $u.Browser $script:FontSmall $k.Muted), 1, 0)
    $script:CmbSite = New-UiCombo
    foreach ($x in @('YouTube', 'Arena', 'YouTube + Arena')) { [void]$script:CmbSite.Items.Add($x) }
    $keys = @('YOUTUBE', 'ARENA', 'BOTH')
    $script:CmbSite.SelectedIndex = [Math]::Max(0, [Array]::IndexOf($keys, [string]$script:Cfg.TESTSITE))
    $script:CmbSite.Add_SelectedIndexChanged({ Invoke-UiAction { $script:Cfg.TESTSITE = @('YOUTUBE', 'ARENA', 'BOTH')[$script:CmbSite.SelectedIndex]; Save-UiSettings } })
    $p.Controls.Add($script:CmbSite, 0, 1)
    $script:CmbBrowser = New-UiCombo
    foreach ($b in $script:Browsers) { [void]$script:CmbBrowser.Items.Add($b.Name) }
    for ($i = 0; $i -lt $script:Browsers.Count; $i++) { if ($script:Browsers[$i].Key -eq (Get-UiBrowser).Key) { $script:CmbBrowser.SelectedIndex = $i } }
    $script:CmbBrowser.Add_SelectedIndexChanged({ Invoke-UiAction { $script:Cfg.BROWSER = $script:Browsers[$script:CmbBrowser.SelectedIndex].Key; Save-UiSettings } })
    $p.Controls.Add($script:CmbBrowser, 1, 1)
    $t.Controls.Add($p, 1, 0)
    $wrap.Controls.Add($t)
    return $wrap
}

# ---------------- what is happening now ----------------
function Build-StatusArea {
    $k = $script:Look; $u = $script:UiText
    $wrap = New-UiPanel 'Top' $k.Body
    $wrap.Height = (Px 52)
    $wrap.Padding = New-Object System.Windows.Forms.Padding((Px 14), (Px 4), (Px 14), 0)
    $t = New-UiTable @(-1, (Px 330)) @((Px 23), (Px 20))
    $script:LblStatus = New-UiLine $u.Ready $script:FontBold $k.Text
    $script:LblDetail = New-UiLine '' $script:FontSmall $k.Muted
    $t.Controls.Add($script:LblStatus, 0, 0)
    $t.Controls.Add($script:LblDetail, 0, 1)
    $f = New-UiRow
    $f.FlowDirection = 'RightToLeft'   # in this right-to-left window: starts at the far edge
    $f.Padding = New-Object System.Windows.Forms.Padding(0, (Px 6), 0, 0)
    $script:BtnStop = New-UiButton $u.Stop { Stop-Search } $u.StopTip
    $script:BtnSkip = New-UiButton $u.Skip { Skip-Stage } $u.SkipTip
    $script:BtnClassic = New-UiButton ($u.Classic -f 10) { Add-Classic } '' 'warn'
    foreach ($b in @($script:BtnStop, $script:BtnSkip, $script:BtnClassic)) { $b.Visible = $false; $f.Controls.Add($b) }
    $t.Controls.Add($f, 1, 0)
    $t.SetRowSpan($f, 2)
    $script:Prg = New-UiPanel 'Bottom' $k.Body
    $script:Prg.Height = (Px 4)
    Set-DoubleBuffered $script:Prg
    $script:Prg.Add_Paint({ param($src, $ev) try { Show-ProgressLine $ev.Graphics $src.ClientRectangle } catch {} })
    $script:Prg.Add_Resize({ $this.Invalidate() })
    $wrap.Controls.Add($t)
    $wrap.Controls.Add($script:Prg)
    return $wrap
}

# a small window gets a lower top part and a narrower speed card
function Set-UiCompact {
    $h = Px 176
    if ($script:Frm.ClientSize.Height -lt (Px 640)) { $h = Px 150 }
    if ($script:Hero.Height -ne $h) { $script:Hero.Height = $h }
    $w = Px 290
    if ($script:Frm.ClientSize.Width -lt (Px 960)) { $w = Px 250 }
    if ($script:HeroCols[2].Width -ne $w) { $script:HeroCols[2].Width = $w }
}

function Build-MainForm {
    $k = $script:Look; $u = $script:UiText
    $frm = New-Object System.Windows.Forms.Form
    $script:Frm = $frm
    $frm.SuspendLayout()
    $frm.Text = $u.AppTitle
    $frm.RightToLeft = 'Yes'
    $frm.RightToLeftLayout = $true
    $frm.BackColor = $k.Body
    $frm.ForeColor = $k.Text
    $frm.Font = New-Object System.Drawing.Font('Segoe UI', 9.5)
    $script:FontBold = New-Object System.Drawing.Font($frm.Font, [System.Drawing.FontStyle]::Bold)
    $script:FontSmall = New-Object System.Drawing.Font('Segoe UI', 8.5)
    $script:FontSmallBold = New-Object System.Drawing.Font('Segoe UI', 8.5, [System.Drawing.FontStyle]::Bold)
    $script:FontTitle = New-Object System.Drawing.Font('Segoe UI', 10.5, [System.Drawing.FontStyle]::Bold)
    $script:FontHead = New-Object System.Drawing.Font('Segoe UI', 13, [System.Drawing.FontStyle]::Bold)
    $script:FontBig = New-Object System.Drawing.Font('Segoe UI', 19)
    try { $frm.Icon = New-UiIcon } catch {}
    $frm.StartPosition = 'CenterScreen'
    $area = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    $frm.ClientSize = New-Object System.Drawing.Size([Math]::Min((Px 1000), $area.Width - (Px 20)), [Math]::Min((Px 720), $area.Height - (Px 48)))
    $frm.MinimumSize = New-Object System.Drawing.Size([Math]::Min((Px 880), $area.Width), [Math]::Min((Px 600), $area.Height))
    $script:Tips = New-Object System.Windows.Forms.ToolTip

    $script:LblBanner = New-Object System.Windows.Forms.Label
    $script:LblBanner.Text = $u.VpnWarn
    $script:LblBanner.Dock = 'Top'
    $script:LblBanner.Height = (Px 30)
    $script:LblBanner.TextAlign = 'MiddleCenter'
    $script:LblBanner.BackColor = New-UiColor 254 240 190
    $script:LblBanner.ForeColor = New-UiColor 120 53 15
    $script:LblBanner.Visible = $false

    # docked parts: the last one added sits at the very top
    $frm.Controls.Add((Build-Pages))
    $frm.Controls.Add((Build-StatusArea))
    $frm.Controls.Add((Build-Toolbar))
    $frm.Controls.Add((Build-Hero))
    $frm.Controls.Add($script:LblBanner)
    Set-UiCompact
    $frm.ResumeLayout($true)
    $frm.Add_Resize({ Set-UiCompact })

    $script:Timer = New-Object System.Windows.Forms.Timer
    $script:Timer.Interval = 250
    $script:Timer.Add_Tick({ Invoke-UiTick })
    $script:AnimTimer = New-Object System.Windows.Forms.Timer
    $script:AnimTimer.Interval = 40
    $script:AnimTimer.Add_Tick({
            $script:Spin = ($script:Spin + 9) % 360
            if ($script:PowerState -eq 'search' -or $script:PowerState -eq 'connecting') { $script:BtnPower.Invalidate() }
            if ($script:PrgView.Marquee) { $script:Prg.Invalidate() }
        })
    $frm.Add_Shown({
            # the launcher starts us hidden: make sure the window really shows
            $this.WindowState = 'Minimized'
            $this.WindowState = 'Normal'
            $this.Activate()
            Set-Content -Path (Join-Path $WorkDir 'gui_ready.flag') -Value 'ready' -Encoding ASCII
            Invoke-UiAction { Load-SavedGrid; Load-Mine; Restore-Session }
            $this.ActiveControl = $script:BtnPower
            $script:Timer.Start()
        })
    $frm.Add_Shown({ Invoke-UiAction { Defender-Startup } })
    $frm.Add_FormClosing({ param($src, $ev)
            try {
                if ($script:SearchJob -and -not $script:SearchJob.Proc.HasExited) {
                    if ((Show-Ask $script:UiText.CloseAsk) -ne 'Yes') { $ev.Cancel = $true; return }
                    Stop-SearchNow
                }
                $script:Timer.Stop()
                $script:AnimTimer.Stop()
                if ($script:ConnJob) { Stop-UiJob $script:ConnJob; if (-not $script:Connected) { Stop-XraySession } }
                Stop-UiJob $script:DiagJob
                # with no browser open nothing is left to serve: the tunnel
                # and the changed Windows location come back right now
                if ($script:Connected -and (@(Get-ArenaWindows).Count -eq 0)) {
                    Stop-XraySession
                    Stop-LocHelpers
                    Restore-WindowsLocation -Force
                }
                Save-UiSettings
            } catch {}
            # a connected browser keeps working; the engine stops after it is closed
        })
}

function Start-Gui {
    if (-not ('System.Windows.Forms.Form' -as [type])) { Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop }
    if (-not ('System.Drawing.Font' -as [type])) { Add-Type -AssemblyName System.Drawing -ErrorAction Stop }
    # sharp text on high-DPI screens (the sizes are scaled by hand with Px)
    try {
        $api = Add-Type -Name ArenaDpi -Namespace ArenaUi -PassThru -MemberDefinition '[System.Runtime.InteropServices.DllImport("user32.dll")] public static extern bool SetProcessDPIAware(); [System.Runtime.InteropServices.DllImport("shell32.dll", CharSet = System.Runtime.InteropServices.CharSet.Unicode)] public static extern int SetCurrentProcessExplicitAppUserModelID(string id);'
        [void]$api::SetProcessDPIAware()
        # own taskbar button (with the window's icon) instead of the PowerShell one
        [void]$api::SetCurrentProcessExplicitAppUserModelID('ArenaProxy.Window')
    } catch {}
    [System.Windows.Forms.Application]::EnableVisualStyles()
    try { [System.Windows.Forms.Application]::SetCompatibleTextRenderingDefault($false) } catch {}
    $script:UiScale = 1.0
    try { $gfx = [System.Drawing.Graphics]::FromHwnd([IntPtr]::Zero); $script:UiScale = [double]$gfx.DpiX / 96; $gfx.Dispose() } catch {}
    Initialize-UiText
    Initialize-UiLook
    $first = $false
    $script:UiMutex = New-Object System.Threading.Mutex($true, 'Local\ArenaProxyGui', [ref]$first)
    if (-not $first) {
        Set-Content -Path (Join-Path $WorkDir 'gui_ready.flag') -Value 'already open' -Encoding ASCII
        Show-Note $script:UiText.AlreadyOpen
        return
    }
    $script:PsExe = Join-Path $PSHOME 'powershell.exe'
    if (-not (Test-Path $script:PsExe)) { $script:PsExe = Join-Path $PSHOME 'pwsh' }
    $script:ResultFile = Join-Path $WorkDir 'best_proxy.txt'
    $script:CacheFile = Join-Path $WorkDir 'last_good.txt'
    $script:Cfg = Read-UiSettings
    $script:Browsers = @(Get-UiBrowsers)
    $script:Jobs = New-Object System.Collections.ArrayList
    $script:JobNo = 0
    $script:Rows = @{}; $script:SavedRows = @{}; $script:Labels = @{}
    $script:SearchJob = $null; $script:ConnJob = $null; $script:DiagJob = $null
    $script:KeptWindow = ''
    $script:Connected = $false; $script:Cur = $null; $script:Queue = @(); $script:QueueIx = 0
    $script:BrowserClosed = $false; $script:BrowserNext = [datetime]::MinValue
    $script:ClassicUntil = $null; $script:LocUntil = $null
    $script:PowerState = 'idle'; $script:PowerCaption = ''; $script:PowerHover = $false; $script:PowerAt = [datetime]::MinValue
    $script:Spin = 0; $script:AnimTimer = $null; $script:Page = ''
    $script:History = New-Object System.Collections.ArrayList
    $script:MeterView = $null; $script:MeterNote = ''
    $script:PrgView = @{ On = $false; Marquee = $false; Value = 0; Max = 100 }
    $script:GuiDir = Join-Path $WorkDir 'gui'
    if ($GuiLog) { $script:GuiDir = Split-Path $GuiLog -Parent }
    if (-not (Test-Path $script:GuiDir)) { New-Item -ItemType Directory -Path $script:GuiDir -Force | Out-Null }
    # what the window itself prints (in-process helpers) also goes to the log tab
    $script:Session = New-Object PSObject -Property @{ Log = [string]$GuiLog; Pos = [long]0; OnExit = '' }
    if ($GuiLog -and (Test-Path $GuiLog)) { $script:Session.Pos = (Get-Item $GuiLog).Length }
    Build-MainForm
    Update-UiState
    [System.Windows.Forms.Application]::Run($script:Frm)
}

# ---------------- Main ----------------
if ($Mode -eq 'gui') {
    try { Start-Gui; exit 0 }
    catch {
        try { Add-Content -Path (Join-Path $WorkDir 'gui_error.txt') -Value ((Get-Date).ToString() + '  ' + ($_ | Out-String)) } catch {}
        try { Set-Content -Path (Join-Path $WorkDir 'gui_ready.flag') -Value 'error' } catch {}
        exit 1
    }
}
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
    # a helper of the previous server may have changed Windows: restoring it is our job now
    $wf = Join-Path $WorkDir 'win_original.txt'
    $took = Test-Path $wf
    if ($took) { $l = @(Get-Content $wf); Set-Content -Path $wf -Value @($l[0], $l[1], [string]$PID) -Encoding ASCII }
    $g = Get-ExitGeo $Proxy
    if ($g) { [void](Apply-WindowsLocation $g) }
    if ($g -or $took) {
        Start-Sleep -Seconds 20
        while (Test-ArenaBrowserRunning) { Start-Sleep -Seconds 3 }
        Restore-WindowsLocation
    }
    exit 0
}
if ($Mode -eq 'ffgeo') { Run-FirefoxGeo }
if ($Mode -eq 'meter') { Run-Meter $Browsing.IsPresent }
if ($Mode -eq 'diag') { Run-Diag; exit 0 }
if ($Mode -eq 'defender') { Defender-Report $DefAdd.IsPresent; exit 0 }
if ($Mode -eq 'info') { Run-Info }
if ($Mode -eq 'connect') { Start-XraySession $Proxy $KeepLocal }
if ($Mode -eq 'stopv2') { Stop-XraySession; exit 0 }
if ($Mode -eq 'xraywatch') { Watch-XraySession; exit 0 }
if (-not $ResultFile -or -not $CacheFile) { Write-Host 'Missing -ResultFile / -CacheFile'; exit 2 }
Info ("[*] Target: " + $Target + "   (v8.8: V2Ray first, tested on " + $SiteName + " / Quick Connect / Deep Scan / TOP-100 / location changer)")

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
# only the ticked kinds (a country list mixes them: Parse-Proxies drops the others)
$sources = @($sources | Where-Object { if ($_.Proto -eq 'auto') { $ScanProxies } else { Test-Scan $_.Proto } })
Show-ScanNote

if ($Mode -eq 'saved') { Run-Saved }
if ($Mode -eq 'quick') { Run-Quick }

# TOP-100 mode: build the ping-sorted country list and let the user pick
if ($Mode -eq 'top100' -or $Mode -eq 'deep') {
    Run-Top100 $sources ($Mode -eq 'deep')
}

# 1) Fast mode: re-test the previously working V2Ray servers first
if ($Mode -eq 'fast' -and -not $WantCountry -and (Test-Path $CacheFile) -and (Test-Scan 'v2ray')) {
    $cached = @(Get-Content $CacheFile | Where-Object { $_ -match '^\s*xray://' } | ForEach-Object { $_.Trim().ToLower() } | Where-Object { Test-ScanUrl $_ '' } | Select-Object -Unique | Select-Object -First 12)
    $cands = @()
    foreach ($id in @((Get-OwnServers).get_Keys() | Select-Object -First 12)) { $c = New-Cand ('xray://' + $id); if ($c) { $cands += $c } }
    foreach ($line in $cached) { $c = New-Cand $line; if ($c -and -not (Get-OwnServers).ContainsKey($c.Addr)) { $cands += $c } }
    if ($cands.Count -gt 0) {
        Info ("[*] Testing " + $cands.Count + " last working V2Ray servers first...")
        $res = @(Test-Batch @(Tcp-Filter $cands 2500))
        if ($res.Count -gt 0) {
            $script:FallbackPool += $res
            $sel = Select-Verified $res
            if ($sel) { Finish-With $sel.Pick $res $sel.Grade }
            if (-not $script:Deferred) { Info ('[!] They are reachable, but none passed the ' + $SiteName + ' page test.') 'Yellow' }
        }
        Info '[*] Searching fresh V2Ray lists...' 'Yellow'
    }
}

# 2) V2Ray servers, Iran lists first - connects at the first verified one
$v2Results = @{}
$null = Find-V2Ray -Results $v2Results -ListCap 600 -PingCap 600 -TestCap 240 -Batch 30 -auto $true
# stopped in the window: keep what was found, search no further
if ($script:GuiStop) { if ($script:FallbackPool.Count -gt 0) { Select-BestFound }; Exit-Search 1 }
# quick connect held slow saved ones back and the lists had nothing: use them
if ($Mode -eq 'quick' -and $script:Deferred) { Select-BestFound }

# 3) no V2Ray server worked: now the saved / last working HTTP/SOCKS proxies
$cands = @(Get-SavedClassic 24)
if ($cands.Count -gt 0) {
    $why = ''; if (Test-Scan 'v2ray') { $why = 'No V2Ray server worked - ' }
    Info ("[*] " + $why + "testing " + $cands.Count + " saved HTTP/SOCKS proxies...") 'White'
    Send-Gui 'test' 0 $cands.Count
    $res = @(Test-Batch @(Tcp-Filter $cands 2500))
    if ($res.Count -gt 0) {
        $script:FallbackPool += $res
        $cur = $res
        if ($script:Deferred) { $cur = @(Get-Found) }
        $sel = Select-Verified $cur
        if ($sel) { Finish-With $sel.Pick $cur $sel.Grade }
    }
}
if ($sources.Count -gt 0) {
    Info '[*] Now the classic HTTP/SOCKS proxy lists...' 'White'
    Info '[*] Downloading all proxy lists in parallel...'
    Send-Gui 'lists'
    if (-not $script:GuiStop) { Prefetch-Lists $sources }
}
$seen = @{}
$srcN = 0
foreach ($src in $sources) {
    if ($script:GuiStop) { break }
    $srcN++
    if ($script:Deferred -and $srcN -gt 3) { Select-BestFound }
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
        Send-Gui 'ping' ($end + 1) $all.Count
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
        if ($script:GuiStop) { break }
        Info ("[*] HTTPS + real-page test: fastest batch " + ($b + 1) + "-" + ($b + $shortlist.Count) + "...")
        Send-Gui 'test' $b $maxTest
        $res = @(Test-Batch $shortlist)
        if ($res.Count -eq 0) {
            Info '    None passed the basic HTTPS test, trying the next fastest batch...' 'DarkYellow'
            continue
        }
        $sourcePool += $res
        $script:FallbackPool += $res
        $cur = $sourcePool
        if ($script:Deferred) { $cur = @(Get-Found) }
        $sel = Select-Verified $cur
        if ($sel) { Finish-With $sel.Pick $cur $sel.Grade }
        Info ('    Reachable, but none passed the STRICT ' + $SiteName + ' page test yet. Keep searching...') 'DarkYellow'
    }
}

# 4) Nothing fully verified anywhere: launch the best reachable candidate.
#    A real (visible) Chrome can still pass an interactive Cloudflare check
#    that headless testing cannot, so this is better than giving up.
if ($script:Deferred) { Select-BestFound }
if ($script:FallbackPool.Count -gt 0) {
    $unique = @()
    $seenU = @{}
    $byPage = @{ Expression = { if ($_.RootChallenge) { 2 } elseif ($_.RootClean) { 0 } else { 1 } } }
    foreach ($r in @($script:FallbackPool | Sort-Object -Property (@($byPage, $V2First) + $Ranking))) {
        if (-not $seenU.ContainsKey($r.Url)) { $seenU[$r.Url] = $true; $unique += $r }
    }
    # never one that failed the browser or gave no page: only one whose page came
    # without the title, or (Arena) a Cloudflare check a visible window may pass
    $usable = @($unique | Where-Object { -not $script:BrowserFailed.ContainsKey($_.Url) -and ((Is-Proven $_) -or ($_.RootChallenge -and $SiteName -match 'Arena')) })
    if ($usable.Count -gt 0) {
        Write-Host ''
        Info '[!] WARNING: no proxy passed the FULL strict test this time.' 'Yellow'
        Info '[!] Launching the best candidate - if Cloudflare shows a checkbox,' 'Yellow'
        Info '[!] tick it and WAIT. If pages do not load, answer N in the' 'Yellow'
        Info '[!] launcher and it will try the next candidate proxy.' 'Yellow'
        Finish-With $usable[0] $usable 'FALLBACK'
    }
}

Write-Host ''
Show-StallNote
Info '[X] No working proxy found in any list this time.' 'Red'
Exit-Search 1
