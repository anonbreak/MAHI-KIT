@echo off
setlocal
set "KIT=%~dp0.."
powershell -NoProfile -ExecutionPolicy Bypass -File "%KIT%\lib\verify.ps1" %*
set "RC=%ERRORLEVEL%"
echo.
if "%RC%"=="0" (echo verify: OK) else (echo verify: FAILED %RC%)
if not "%MAHI_NO_PAUSE%"=="1" pause
exit /b %RC%
