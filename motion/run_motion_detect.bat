@echo off
cd /d "%~dp0"
where python >nul 2>nul || (echo Python not found. Install Python 3.10-3.12 from python.org & pause & exit /b)
if not exist .venv (
  python -m venv .venv
  call .venv\Scripts\activate.bat
  pip install -r requirements.txt
) else (
  call .venv\Scripts\activate.bat
)
set SRC=%1
if "%SRC%"=="" set SRC=0
python motion_detect.py --source %SRC%
pause
