@echo off
setlocal
chcp 65001 >nul
title Glass Player - creation de la cle de signature release
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0create-release-key.ps1" %*
set "RC=%ERRORLEVEL%"
echo.
if "%RC%"=="0" (
  echo Termine. Sauvegarde la cle avant de publier la premiere version.
) else (
  echo [ECHEC] Code de retour : %RC%
)
pause
exit /b %RC%
