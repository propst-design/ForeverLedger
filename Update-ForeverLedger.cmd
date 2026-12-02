@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Update-ForeverLedger.ps1" %*
exit /b %ERRORLEVEL%
