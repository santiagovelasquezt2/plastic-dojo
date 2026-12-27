@echo off
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\godot.ps1" %*
exit /b %errorlevel%
