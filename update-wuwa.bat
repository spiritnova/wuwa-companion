@echo off
cd /d "%~dp0"
rem Installs the newest version of WuWa Companion. Your data in wuwa-data is kept.
rem Everything runs from one block, because the update may replace this file while it runs.
(
    powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0wuwa-pulls.ps1" -Update
    echo.
    pause
    exit /b
)