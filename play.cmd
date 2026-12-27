@echo off
setlocal
rem Use the Bash bundled with Git for Windows, even if WSL owns bash.exe.
for /f "delims=" %%G in ('git --exec-path') do set "BASH_EXE=%%G/../../../bin/bash.exe"
if not exist "%BASH_EXE%" (
  echo Cannot find Git for Windows. Install Git for Windows and retry. 1>&2
  exit /b 1
)
"%BASH_EXE%" "%~dp0play.sh" %*
exit /b %ERRORLEVEL%
