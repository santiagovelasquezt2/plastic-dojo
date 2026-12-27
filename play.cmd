@echo off
setlocal
rem Use Git for Windows' Bash and utilities, even from PowerShell or Explorer.
cd /d "%~dp0" || exit /b 1
if not defined HOME set "HOME=%USERPROFILE%"
for %%G in (git.exe) do set "gitdir=%%~dp$PATH:G"
set "bash=%ProgramFiles%\Git\bin\bash.exe"
if defined gitdir if exist "%gitdir%..\bin\bash.exe" set "bash=%gitdir%..\bin\bash.exe"
if not exist "%bash%" (
  echo Cannot find Git for Windows. Run ./play.sh in Git Bash. 1>&2
  exit /b 1
)
for %%B in ("%bash%") do set "PATH=%%~dpB..\usr\bin;%%~dpB..\mingw64\bin;%PATH%"
"%bash%" ./play.sh %*
exit /b %errorlevel%
