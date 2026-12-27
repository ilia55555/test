@echo off
setlocal
cd /d "%~dp0"
title AR Test App

rem ---- 1. Python ----
set "PY="
where py >nul 2>&1 && set "PY=py -3"
if not defined PY where python >nul 2>&1 && set "PY=python"
if defined PY (
    %PY% -c "import sys; sys.exit(0 if sys.version_info>=(3,8) else 1)" >nul 2>&1 || set "PY="
)
if not defined PY (
    echo [*] Python 3.8+ not found. Installing with winget...
    winget install -e --id Python.Python.3.12 --accept-package-agreements --accept-source-agreements
    if errorlevel 1 (
        echo [!] Install failed. Get Python from https://www.python.org/downloads/ and run again.
        pause & exit /b 1
    )
    set "PY=py -3"
    where py >nul 2>&1 || set "PY=%LocalAppData%\Programs\Python\Python312\python.exe"
)
echo [OK] Python:
%PY% --version

rem ---- 2. pip ----
%PY% -m pip --version >nul 2>&1 || %PY% -m ensurepip --upgrade

rem ---- 3. Packages (opencv with ArucoDetector = 4.7+ contrib) ----
%PY% -c "import numpy, cv2; cv2.aruco.ArucoDetector; cv2.aruco.generateImageMarker" >nul 2>&1
if errorlevel 1 (
    echo [*] Installing / fixing packages...
    %PY% -m pip uninstall -y opencv-python opencv-python-headless opencv-contrib-python-headless >nul 2>&1
    %PY% -m pip install --upgrade -r requirements.txt
    %PY% -c "import numpy, cv2; cv2.aruco.ArucoDetector" >nul 2>&1
    if errorlevel 1 (
        echo [!] Package install failed.
        pause & exit /b 1
    )
)
echo [OK] Packages ready.

rem ---- 4. Marker ----
if not exist marker_0.png %PY% ar_app.py --marker

rem ---- 5. Run ----
echo.
echo Camera source: press Enter = phone via SecretChat QR
echo   or type 0 for webcam, or a stream URL
echo   (allow Python in Windows Firewall if asked; phone and PC on same Wi-Fi)
set "SRC="
set /p "SRC=Source: "
if "%SRC%"=="" set "SRC=--phone"
%PY% ar_app.py %SRC%
pause
