@echo off
rem Spusti dashboard v PowerShellu 7 bez okna konzole. Dvojklik na .ps1 by otevrel starsi verzi 5.1.
where pwsh.exe >nul 2>nul
if errorlevel 1 (
    echo Chybi PowerShell 7. Nainstaluj ho z https://aka.ms/powershell
    pause
    exit /b 1
)
start "" conhost.exe --headless pwsh.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\StartupInfo.ps1"
