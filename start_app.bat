@echo off
echo Starting Trans Bridge Application...
echo.

echo [1/2] Starting Backend Server...
cd /d "%~dp0proje\backend"
start "Backend Server" cmd /k "python app.py"

echo [2/2] Waiting 3 seconds for backend to start...
timeout /t 3 /nobreak >nul

echo Starting Flutter App...
cd /d "%~dp0proje\flutter"
start "Flutter App" cmd /k "flutter run"

echo.
echo Both services are starting...
echo - Backend: http://localhost:5000
echo - Flutter: Will open automatically
echo.
echo Press any key to exit this launcher...
pause >nul