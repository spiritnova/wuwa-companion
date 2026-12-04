@echo off
cd /d "%~dp0"
if not exist "wuwa-pulls.ps1" (
    echo Can't find wuwa-pulls.ps1 in this folder:
    echo   %~dp0
    echo Make sure the .ps1 is next to this .bat and named exactly wuwa-pulls.ps1
    echo.
    pause
    exit /b 1
)
rem The game folder is found automatically and remembered in wuwa-data\game-path.txt.
rem If it isn't found, add it at the end of the next line, e.g.  -GamePath "D:\Games\Wuthering Waves"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0wuwa-pulls.ps1" %*
if errorlevel 1 (
    echo.
    echo Something went wrong - see the messages above ^(also saved in the wuwa-data\logs folder^).
    pause
)