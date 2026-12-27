@echo off
setlocal
cd /d "%~dp0"
echo [1/4] Checking Node.js and Rust...
where node >nul 2>nul || (echo Install Node.js from https://nodejs.org & goto fail)
where cargo >nul 2>nul || (echo Install Rust from https://rustup.rs & goto fail)
echo [2/4] Installing packages...
call npm install || goto fail
echo [3/4] Bundling UI...
call npm run build:web || goto fail
echo [4/4] Building Windows installer...
call npx tauri build || goto fail
echo.
echo Setup file: %~dp0src-tauri\target\release\bundle\nsis
explorer "%~dp0src-tauri\target\release\bundle\nsis"
pause
exit /b 0
:fail
echo [ERROR] Build failed.
pause
exit /b 1
