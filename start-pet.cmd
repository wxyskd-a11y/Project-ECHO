@echo off
cd /d "%~dp0"
powershell.exe -NoLogo -NoProfile -STA -ExecutionPolicy Bypass -File "%~dp0src\Echo.Desktop\Desktop.ps1" -Pet
if errorlevel 1 pause
