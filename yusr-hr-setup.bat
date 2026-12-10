@echo off
title Yusr HR - setup
setlocal
echo.
echo  Yusr HR - downloading and unpacking. Please wait...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop'; $desk=[Environment]::GetFolderPath('Desktop'); $zip=Join-Path $env:TEMP 'yusr-hr-windows.zip'; $dir=Join-Path $desk 'yusr-hr'; Write-Host 'Downloading...'; Invoke-WebRequest -UseBasicParsing -Uri 'https://ahmedyousrygwaad-create.github.io/yusr-hr/yusr-hr-windows.zip' -OutFile $zip; if (Test-Path $dir) { Remove-Item $dir -Recurse -Force }; Write-Host 'Unpacking...'; Expand-Archive -Path $zip -DestinationPath $desk -Force; Write-Host ''; Write-Host 'Done. Folder yusr-hr is on your Desktop.'; Write-Host 'Open it and double-click start.bat.'"
echo.
pause
