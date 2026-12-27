@echo off
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\dojo.ps1" play %*
exit /b %errorlevel%
