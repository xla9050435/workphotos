@echo off
setlocal EnableExtensions
cd /d "%~dp0"

REM ============================================================
REM  work_photos - Windows release build script
REM  Run this by double-clicking, or from a terminal.
REM ============================================================

set "FLUTTER_BIN=D:/flutter/bin/flutter.bat"
if not exist "%FLUTTER_BIN%" (
  where flutter >nul 2>&1
  if errorlevel 1 (
    echo [ERROR] flutter not found.
    echo         Edit FLUTTER_BIN in this script, or add flutter to PATH.
    pause
    exit /b 1
  )
  set "FLUTTER_BIN=flutter"
)

echo [preflight] checking symlink permission...
net session >nul 2>&1
if %errorlevel%==0 goto :ok
reg query "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock" /v AllowDevelopmentWithoutDevLicense 2>nul | find "0x1" >nul
if %errorlevel%==0 goto :ok

echo.
echo [BLOCKER] Flutter needs to create directory symlinks for plugins.
echo           That requires EITHER an elevated terminal
echo           OR Windows Developer Mode.
echo.
echo           Enable it: Settings ^> System ^> For developers ^> Developer Mode ON
echo           Then run this script again.
echo.
pause
exit /b 1

:ok
echo [1/4] flutter pub get
call "%FLUTTER_BIN%" pub get
if errorlevel 1 goto :fail

echo [2/4] regenerating drift code
call "%FLUTTER_BIN%" pub run build_runner build
if errorlevel 1 goto :fail

echo [3/4] flutter build windows --release
call "%FLUTTER_BIN%" build windows --release
if errorlevel 1 goto :fail

echo [4/4] done
echo.
echo ============================================================
echo  Output: build\windows\x64\runner\Release\
echo  Run   : build\windows\x64\runner\Release\work_photos.exe
echo ============================================================
pause
exit /b 0

:fail
echo.
echo [FAILED] See the log above.
pause
exit /b 1
