@echo off
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\dojo.ps1" check %*
exit /b %errorlevel%
