@echo off
setlocal
set "KIT=%~dp0.."
powershell -NoProfile -ExecutionPolicy Bypass -File "%KIT%\lib\uninstall.ps1" %*
set "RC=%ERRORLEVEL%"
echo.
if "%RC%"=="0" (echo uninstall: OK) else (echo uninstall: FAILED %RC%)
if not "%MAHI_NO_PAUSE%"=="1" pause
exit /b %RC%
