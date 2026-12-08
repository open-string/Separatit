@echo off
setlocal
set "report=%TEMP%\Separatit-GPU-report.json"
echo Testing GPU separation for 20 seconds. Please exit the mixer before running this test.
if exist "%report%" del /q "%report%"
start "" /wait "%~dp0Separatit.exe" --test-gpu "%report%"
set "result=%ERRORLEVEL%"
if exist "%report%" (
    type "%report%"
    echo.
    echo Report: "%report%"
)
pause
exit /b %result%
