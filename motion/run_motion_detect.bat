@echo off
setlocal
cd /d "%~dp0"
title Motion Detection

rem ---- 1. Python (same as ar_app: py -3 / python, else install 3.12) ----
set "PY="
where py >nul 2>&1 && set "PY=py -3"
if not defined PY where python >nul 2>&1 && set "PY=python"
if defined PY (
    %PY% -c "import sys; sys.exit(0 if (3,8)<=sys.version_info[:2]<=(3,12) else 1)" >nul 2>&1 || set "PY="
)
if not defined PY (
    echo [*] Python 3.8-3.12 not found. Installing 3.12 with winget...
    winget install -e --id Python.Python.3.12 --accept-package-agreements --accept-source-agreements
    if errorlevel 1 (
        echo [!] Install failed. Get Python 3.12 from https://www.python.org/downloads/ and run again.
        pause & exit /b 1
    )
    set "PY=py -3.12"
    where py >nul 2>&1 || set "PY=%LocalAppData%\Programs\Python\Python312\python.exe"
)
echo [OK] Python:
%PY% --version

rem ---- 2. pip ----
%PY% -m pip --version >nul 2>&1 || %PY% -m ensurepip --upgrade

rem ---- 3. Packages (shared with ar_app: opencv-contrib only) ----
%PY% -c "import numpy, cv2, mediapipe, pyautogui; cv2.aruco.ArucoDetector" >nul 2>&1
if errorlevel 1 (
    echo [*] Installing / fixing packages...
    %PY% -m pip uninstall -y opencv-python opencv-python-headless opencv-contrib-python-headless >nul 2>&1
    %PY% -m pip install --upgrade -r requirements.txt
    %PY% -c "import numpy, cv2, mediapipe, pyautogui" >nul 2>&1
    if errorlevel 1 (
        echo [!] Package install failed.
        pause & exit /b 1
    )
)
echo [OK] Packages ready.

rem ---- 4. Run ----
echo.
echo Camera source: press Enter for webcam, or type phone URL
echo   e.g. http://192.168.1.5:8080/video
set "SRC="
set /p "SRC=Source: "
if "%SRC%"=="" set "SRC=0"
%PY% motion_detect.py --source %SRC%
pause
