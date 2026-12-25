@echo off
setlocal
cd /d "%~dp0"
title Arena Proxy - Python launcher
where py >nul 2>nul
if not errorlevel 1 goto use_py
where python >nul 2>nul
if not errorlevel 1 goto use_python
echo Python 3 was not found. Install Python from https://www.python.org/ or run My-Proxy-v8.8.bat for the legacy version.
pause
exit /b 1

:use_py
py -3 "My-Proxy.py" %*
set "RC=%ERRORLEVEL%"
exit /b %RC%

:use_python
python "My-Proxy.py" %*
set "RC=%ERRORLEVEL%"
exit /b %RC%
