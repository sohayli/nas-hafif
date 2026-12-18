@echo off
chcp 65001 >nul
cd /d "%~dp0"
where py >/dev/null 2>nul
if errorlevel 1 (
  echo Python bulunamadi, Microsoft deposundan kuruluyor - birkac dakika surer...
  winget install -e --id Python.Python.3.12 --accept-package-agreements --accept-source-agreements
  set "PATH=%LOCALAPPDATA%\Programs\Python\Launcher;%PATH%"
)
py seagate_serinlet.py
echo.
pause
