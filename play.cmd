@echo off
setlocal DisableDelayedExpansion
set "BASH_EXE="
rem Use the Bash bundled with Git for Windows, even if WSL owns bash.exe.
for /f "delims=" %%G in ('git --exec-path') do set "BASH_EXE=%%G/../../../bin/bash.exe"
if not exist "%BASH_EXE%" (
  echo Cannot find Git for Windows. Install Git for Windows and retry. 1>&2
  exit /b 1
)
pushd "%~dp0" || exit /b 1
"%BASH_EXE%" ./play.sh %*
set "result=%ERRORLEVEL%"
popd
exit /b %result%
