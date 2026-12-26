@echo off
setlocal DisableDelayedExpansion
title StudentCurriculum - Start
chcp 65001 >nul
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\run-local.ps1" -Action start %*
set "result=%errorlevel%"
if /i not "%~1"=="-Quiet" (
    echo.
    pause
)
exit /b %result%
