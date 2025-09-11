# Trans Bridge App Launcher
Write-Host "🚀 Starting Trans Bridge Application..." -ForegroundColor Green
Write-Host ""

# Backend'i başlat
Write-Host "📡 [1/2] Starting Backend Server..." -ForegroundColor Yellow
$backendPath = Join-Path $PSScriptRoot "proje\backend"
Start-Process -FilePath "python" -ArgumentList "app.py" -WorkingDirectory $backendPath -WindowStyle Normal

# Backend'in başlaması için bekle
Write-Host "⏳ [2/2] Waiting for backend to initialize..." -ForegroundColor Yellow
Start-Sleep -Seconds 3

# Flutter'i başlat
Write-Host "📱 Starting Flutter App..." -ForegroundColor Yellow
$flutterPath = Join-Path $PSScriptRoot "proje\flutter"
Start-Process -FilePath "flutter" -ArgumentList "run" -WorkingDirectory $flutterPath -WindowStyle Normal

Write-Host ""
Write-Host "✅ Both services are starting!" -ForegroundColor Green
Write-Host "   • Backend: http://localhost:5000" -ForegroundColor Cyan
Write-Host "   • Flutter: Will open automatically" -ForegroundColor Cyan
Write-Host ""
Write-Host "Press any key to exit launcher..." -ForegroundColor Gray
$null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")