@echo off
setlocal
if not exist "%~dp0Separatit.exe" (
    echo Extract the entire Windows test ZIP, then run Test-GPU.cmd beside Separatit.exe.
    pause
    exit /b 1
)
set "report=%TEMP%\Separatit-GPU-report.json"
echo Profiling all GPU tiers, then testing 20 seconds of real-time separation. Please exit the mixer before running this test.
if exist "%report%" del /q "%report%"
start "" /wait "%~dp0Separatit.exe" --test-gpu "%report%"
set "result=%ERRORLEVEL%"
if exist "%report%" (
    type "%report%"
    echo.
    copy /y "%report%" "%~dp0Separatit-GPU-report.json" >nul 2>&1
    if errorlevel 1 (
        echo Report: "%report%"
    ) else (
        echo Report: "%~dp0Separatit-GPU-report.json"
    )
)
pause
exit /b %result%
