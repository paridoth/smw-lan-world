@echo off
REM =============================================================================
REM SMW LAN World - Windows installer wrapper.
REM Forwards all arguments to install-windows.ps1, bypassing the execution
REM policy so a double-click works on stock Windows.
REM
REM Examples:
REM   install-windows.bat
REM   install-windows.bat -InstallDir "D:\Games\SMW-LAN-World"
REM   install-windows.bat -Uninstall
REM   install-windows.bat -DryRun
REM =============================================================================
setlocal
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0install-windows.ps1" %*
endlocal