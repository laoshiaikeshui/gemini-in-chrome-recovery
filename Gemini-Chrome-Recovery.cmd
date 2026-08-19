@echo off
setlocal
chcp 65001 >nul
title Gemini in Chrome Recovery

where pwsh.exe >nul 2>&1
if %errorlevel% equ 0 (
    pwsh.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0Gemini-Chrome-Recovery.ps1" %*
) else (
    powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0Gemini-Chrome-Recovery.ps1" %*
)

set "tool_exit=%errorlevel%"
if not "%tool_exit%"=="0" (
    echo.
    echo Tool exited with code %tool_exit%.
    if "%~1"=="" pause
)
exit /b %tool_exit%
