@echo off
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scnet-test\Test-SCNet.ps1"
echo.
pause
