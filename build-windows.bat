@echo off
setlocal EnableExtensions EnableDelayedExpansion
chcp 65001 >nul
title Glass Player - reconstruction complete Windows Tauri (verbeux)

rem ============================================================
rem  PARAMETRES (modifie ici si besoin)
rem ============================================================
set "DOCS=%USERPROFILE%\Documents"
if exist "%USERPROFILE%\OneDrive\Documents" set "DOCS=%USERPROFILE%\OneDrive\Documents"
if defined GP_DOCS set "DOCS=%GP_DOCS%"
set "PROJ=C:\Projets\glass-player"
if defined GP_PROJ set "PROJ=%GP_PROJ%"
set "LOG=%DOCS%\glass-player-windows-build.log"
rem  Cible Rust Windows 64 bits (MSVC, comme l'installateur 1.0.0)
set "RUST_TARGET=x86_64-pc-windows-msvc"

rem ============================================================
rem  JOURNAL : tout ce qui s'affiche est aussi ecrit dans %LOG%
rem  Le script se relance une fois sous PowerShell pour ca.
rem ============================================================
if not defined GP_WIN_LOGGED (
  set "GP_WIN_LOGGED=1"
  set "GP_WIN_BAT=%~f0"
  set "GP_WIN_LOG=%LOG%"
  echo Journal complet : %LOG%
  > "%TEMP%\gp_win_run.ps1" echo $ErrorActionPreference = 'Continue'
  >> "%TEMP%\gp_win_run.ps1" echo if ^(Test-Path $env:GP_WIN_LOG^) { Remove-Item $env:GP_WIN_LOG -Force }
  >> "%TEMP%\gp_win_run.ps1" echo ^& cmd /c "`"$env:GP_WIN_BAT`"" 2^>^&1 ^| ForEach-Object { $_; $_ ^| Out-File -LiteralPath $env:GP_WIN_LOG -Append -Encoding utf8 }
  >> "%TEMP%\gp_win_run.ps1" echo exit $LASTEXITCODE
  powershell -NoProfile -ExecutionPolicy Bypass -File "%TEMP%\gp_win_run.ps1"
  set "RC=!ERRORLEVEL!"
  echo.
  echo Code de retour du build : !RC!
  echo Journal complet : %LOG%
  pause
  exit /b !RC!
)

rem  On ne reste JAMAIS dans le dossier a supprimer
cd /d "%USERPROFILE%"
set "STEP=0"
set "T0=%TIME%"

echo.
echo ============================================================
echo   GLASS PLAYER - reconstruction propre Windows Tauri release
echo   Debut : %DATE% %TIME%
echo   Utilisateur : %USERNAME%   Machine : %COMPUTERNAME%
echo   Dossier du script : %~dp0
echo   Projet : %PROJ%
echo   Documents : %DOCS%
echo   Journal : %LOG%
echo   Cible Rust : %RUST_TARGET%
echo ============================================================

rem ------------------------------------------------------------
set "STEP=1/8 Verification des outils"
echo.
echo [1/8] %TIME% - Verification des outils...
echo   ^> where node
where node
if errorlevel 1 (echo   [ERREUR] Node.js introuvable. Installe Node 22 ou plus : https://nodejs.org & goto :fail)
echo   ^> node -v
call node -v
echo   [code retour node : !ERRORLEVEL!]
for /f "delims=" %%V in ('node -p "process.versions.node.split('.')[0]"') do set "NODE_MAJOR=%%V"
if not defined NODE_MAJOR (echo   [ERREUR] Version Node illisible. & goto :fail)
if !NODE_MAJOR! LSS 22 (echo   [ERREUR] Node 22 ou plus requis, version majeure detectee : !NODE_MAJOR!. & goto :fail)
echo   [OK] Node !NODE_MAJOR!
echo   ^> where npm
where npm
if errorlevel 1 (echo   [ERREUR] npm introuvable. Reinstalle Node.js. & goto :fail)
echo   ^> npm -v
call npm -v
echo   ^> where npx
where npx
if errorlevel 1 (echo   [ERREUR] npx introuvable. Reinstalle Node.js. & goto :fail)
rem Rust peut etre installe mais absent du PATH dans un vieux terminal
if exist "%USERPROFILE%\.cargo\bin\cargo.exe" set "PATH=%USERPROFILE%\.cargo\bin;%PATH%"
echo   ^> where rustc
where rustc
if errorlevel 1 (
  echo   [ERREUR] rustc introuvable. Installe Rust avec cette commande PowerShell :
  echo     winget install --id Rustlang.Rustup -e
  echo   Puis ferme et rouvre PowerShell, et relance build-windows.bat.
  goto :fail
)
echo   ^> rustc --version
call rustc --version
echo   [code retour rustc : !ERRORLEVEL!]
echo   ^> where cargo
where cargo
if errorlevel 1 (echo   [ERREUR] cargo introuvable. Reinstalle Rust via rustup. & goto :fail)
echo   ^> cargo --version
call cargo --version
echo   [code retour cargo : !ERRORLEVEL!]
echo   ^> rustup target list --installed
call rustup target list --installed
call rustup target list --installed | findstr /b /c:"%RUST_TARGET%" >nul
if errorlevel 1 (
  echo   [ERREUR] Cible Rust %RUST_TARGET% absente. Installe-la avec :
  echo     rustup target add %RUST_TARGET%
  echo   Puis relance build-windows.bat.
  goto :fail
)
echo   [OK] Cible Rust %RUST_TARGET%
rem Outils C++ Visual Studio : Tauri en a besoin pour linker l'exe
set "VSWHERE=%ProgramFiles(x86)%\Microsoft Visual Studio\Installer\vswhere.exe"
if exist "%VSWHERE%" (
  echo   ^> vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
  "%VSWHERE%" -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
  if errorlevel 1 (
    echo   [AVERTISSEMENT] Composant C++ Visual Studio non detecte par vswhere.
    echo   Si le build echoue sur link.exe, installe les outils C++ avec :
    echo     winget install --id Microsoft.VisualStudio.2022.BuildTools -e --override "--wait --passive --add Microsoft.VisualStudio.Workload.VCTools --includeRecommended"
  ) else (
    echo   [OK] Outils C++ Visual Studio detectes
  )
) else (
  echo   [AVERTISSEMENT] vswhere.exe introuvable, impossible de verifier les outils C++.
  echo   Si le build echoue sur link.exe, installe les outils C++ avec :
  echo     winget install --id Microsoft.VisualStudio.2022.BuildTools -e --override "--wait --passive --add Microsoft.VisualStudio.Workload.VCTools --includeRecommended"
)
rem rc.exe (compilateur de ressources du SDK Windows) : tauri-winres en a besoin
where rc >nul 2>nul
if errorlevel 1 (
  set "RC_DIR="
  for /d %%D in ("%ProgramFiles(x86)%\Windows Kits\10\bin\10.*") do if exist "%%D\x64\rc.exe" set "RC_DIR=%%D\x64"
  if defined RC_DIR (
    set "PATH=!RC_DIR!;!PATH!"
    set "RC=!RC_DIR!\rc.exe"
    echo   [OK] rc.exe ajoute au PATH : !RC_DIR!
  ) else (
    echo   [ERREUR] rc.exe introuvable dans le SDK Windows.
    echo   Installe le SDK Windows 10/11 avec Visual Studio Installer, composant Windows 10 SDK ou Windows 11 SDK, puis relance.
    goto :fail
  )
) else (
  echo   [OK] rc.exe present dans le PATH
)
echo   Espace libre sur C: :
powershell -NoProfile -Command "Get-PSDrive C | ForEach-Object { '  Libre : {0:N1} Go / {1:N1} Go' -f ($_.Free/1GB), (($_.Free+$_.Used)/1GB) }"
echo   [1/8] OK - %TIME%

rem ------------------------------------------------------------
set "STEP=2/8 Suppression de %PROJ%"
echo.
echo [2/8] %TIME% - Suppression de %PROJ% ...
if /i not "%PROJ%"=="C:\Projets\glass-player" (echo   [ERREUR] Securite : chemin inattendu, arret. & goto :fail)
if exist "%PROJ%" (
  echo   Taille actuelle du projet :
  set "GP_PATH=%PROJ%"
  powershell -NoProfile -Command "$s=(Get-ChildItem -LiteralPath $env:GP_PATH -Recurse -File -ErrorAction SilentlyContinue | Measure-Object Length -Sum); '  {0} fichiers, {1:N1} Mo' -f $s.Count, ($s.Sum/1MB)"
  echo   ^> rmdir /s /q "%PROJ%"
  rmdir /s /q "%PROJ%"
  echo   [code retour rmdir : !ERRORLEVEL!]
) else (
  echo   Le dossier n'existe pas encore, rien a supprimer.
)
if exist "%PROJ%" (
  echo   Suppression classique incomplete, nettoyage force avec robocopy /MIR...
  mkdir "%TEMP%\gp_win_empty" 2>nul
  echo   ^> robocopy "%TEMP%\gp_win_empty" "%PROJ%" /MIR
  robocopy "%TEMP%\gp_win_empty" "%PROJ%" /MIR /NP
  echo   [code retour robocopy : !ERRORLEVEL!]
  rmdir /s /q "%PROJ%"
  echo   [code retour rmdir final : !ERRORLEVEL!]
)
if exist "%PROJ%" (echo   [ERREUR] Impossible de supprimer %PROJ%. Ferme Glass Player, VS Code et les terminaux ouverts dessus, puis relance. & goto :fail)
echo   Cache Cargo global conserve ^(%USERPROFILE%\.cargo^).
mkdir "%PROJ%"
echo   Dossier recree : %PROJ%
echo   [2/8] OK - %TIME%

rem ------------------------------------------------------------
set "STEP=3/8 Recuperation des fichiers depuis le zip"
echo.
echo [3/8] %TIME% - Recuperation des fichiers depuis %DOCS% ...
echo   Contenu de %DOCS% ^(fichiers glass*^) :
dir /b "%DOCS%\glass*" 2>nul
set "SRC="
if exist "%~dp0glass-player.zip" (
  echo   Archive glass-player.zip trouvee a cote du script : %~dp0glass-player.zip
  dir "%~dp0glass-player.zip"
  echo   Extraction vers %TEMP%\gp_win_extract ...
  rmdir /s /q "%TEMP%\gp_win_extract" 2>nul
  set "GP_ZIP=%~dp0glass-player.zip"
  set "GP_EXTRACT=%TEMP%\gp_win_extract"
  powershell -NoProfile -Command "Expand-Archive -LiteralPath $env:GP_ZIP -DestinationPath $env:GP_EXTRACT -Force; Get-ChildItem -LiteralPath $env:GP_EXTRACT -Recurse -File | ForEach-Object { '    extrait : ' + $_.FullName }"
  echo   [code retour extraction : !ERRORLEVEL!]
  if exist "%TEMP%\gp_win_extract\glass-player\package.json" set "SRC=%TEMP%\gp_win_extract\glass-player"
  if not defined SRC if exist "%TEMP%\gp_win_extract\package.json" set "SRC=%TEMP%\gp_win_extract"
)
if not defined SRC if exist "%DOCS%\glass-player\package.json" set "SRC=%DOCS%\glass-player"
if not defined SRC if exist "%DOCS%\glass-player.zip" (
  echo   Archive glass-player.zip trouvee dans Documents :
  dir "%DOCS%\glass-player.zip"
  echo   Extraction vers %TEMP%\gp_win_extract ...
  rmdir /s /q "%TEMP%\gp_win_extract" 2>nul
  set "GP_ZIP=%DOCS%\glass-player.zip"
  set "GP_EXTRACT=%TEMP%\gp_win_extract"
  powershell -NoProfile -Command "Expand-Archive -LiteralPath $env:GP_ZIP -DestinationPath $env:GP_EXTRACT -Force; Get-ChildItem -LiteralPath $env:GP_EXTRACT -Recurse -File | ForEach-Object { '    extrait : ' + $_.FullName }"
  echo   [code retour extraction : !ERRORLEVEL!]
  if exist "%TEMP%\gp_win_extract\glass-player\package.json" set "SRC=%TEMP%\gp_win_extract\glass-player"
  if not defined SRC if exist "%TEMP%\gp_win_extract\package.json" set "SRC=%TEMP%\gp_win_extract"
)
if not defined SRC if exist "%USERPROFILE%\Downloads\glass-player.zip" (
  echo   Archive trouvee dans Telechargements :
  dir "%USERPROFILE%\Downloads\glass-player.zip"
  echo   Extraction vers %TEMP%\gp_win_extract ...
  rmdir /s /q "%TEMP%\gp_win_extract" 2>nul
  set "GP_ZIP=%USERPROFILE%\Downloads\glass-player.zip"
  set "GP_EXTRACT=%TEMP%\gp_win_extract"
  powershell -NoProfile -Command "Expand-Archive -LiteralPath $env:GP_ZIP -DestinationPath $env:GP_EXTRACT -Force; Get-ChildItem -LiteralPath $env:GP_EXTRACT -Recurse -File | ForEach-Object { '    extrait : ' + $_.FullName }"
  echo   [code retour extraction : !ERRORLEVEL!]
  if exist "%TEMP%\gp_win_extract\glass-player\package.json" set "SRC=%TEMP%\gp_win_extract\glass-player"
  if not defined SRC if exist "%TEMP%\gp_win_extract\package.json" set "SRC=%TEMP%\gp_win_extract"
)
if not defined SRC (echo   [ERREUR] Aucun projet trouve : mets glass-player.zip a cote du script, dans %DOCS% ou dans Telechargements. & goto :fail)
echo   Source retenue : %SRC%
echo   ^> robocopy "%SRC%" "%PROJ%" /E ^(sans node_modules, android, target, .git, exe, secrets^)
robocopy "%SRC%" "%PROJ%" /E /XD "%SRC%\node_modules" "%SRC%\android" "%SRC%\src-tauri\target" "%SRC%\src-tauri\gen" "%SRC%\.git" "%SRC%\release-output" /XF *.apk *.aab *.exe *.msi *.jks *.keystore key.properties .env .env.* *.log /NP /TS /FP
set "RC=!ERRORLEVEL!"
echo   [code retour robocopy : !RC!]  ^(0 a 7 = OK, 8 et plus = erreur^)
if !RC! GEQ 8 (echo   [ERREUR] Echec de la copie. Si les fichiers sont dans OneDrive : clic droit sur le dossier, Toujours conserver sur cet appareil. & goto :fail)
for %%F in (package.json release.json www\index.html src-tauri\tauri.conf.json src-tauri\Cargo.toml src-tauri\src\main.rs src-tauri\capabilities\default.json src-tauri\icons\icon.ico build-windows.bat) do (
  if exist "%PROJ%\%%F" (
    echo   [OK] %%F present
  ) else (
    echo   [ERREUR] Fichier manquant : %%F. Le zip est ancien, remplace-le par le dernier glass-player.zip. & goto :fail
  )
)
findstr /c:"parseLRC" "%PROJ%\www\index.html" >nul
if errorlevel 1 (echo   [ERREUR] Paroles synchronisees absentes de www\index.html : le zip est ancien. & goto :fail)
echo   [OK] Paroles synchronisees presentes dans www\index.html
findstr /c:"saverSec" "%PROJ%\www\index.html" >nul
if errorlevel 1 (echo   [ERREUR] Ecran de veille absent de www\index.html : le zip est ancien. & goto :fail)
echo   [OK] Luminosite automatique et ecran de veille presents
echo   [3/8] OK - %TIME%

rem ------------------------------------------------------------
set "STEP=4/8 Installation des dependances npm"
echo.
echo [4/8] %TIME% - npm install ...
cd /d "%PROJ%"
echo   Dossier courant : %CD%
echo   Contenu de package.json :
type "%PROJ%\package.json"
echo.
if exist "%PROJ%\package-lock.json" (
  echo   ^> npm ci --no-audit --no-fund
  call npm ci --no-audit --no-fund
) else (
  echo   [AVERTISSEMENT] package-lock.json absent, installation non figee.
  echo   ^> npm install --no-audit --no-fund
  call npm install --no-audit --no-fund
)
set "RC=!ERRORLEVEL!"
echo   [code retour npm : !RC!]
if !RC! NEQ 0 goto :fail
echo   Paquets installes ^(premier niveau^) :
call npm ls --depth=0
echo   [4/8] OK - %TIME%

rem ------------------------------------------------------------
set "STEP=5/8 Controles et icones"
echo.
echo [5/8] %TIME% - npm run check puis npm run icons ...
echo   ^> npm run check
call npm run check
set "RC=!ERRORLEVEL!"
echo   [code retour npm run check : !RC!]
if !RC! NEQ 0 goto :fail
echo   ^> npm run icons
call npm run icons
set "RC=!ERRORLEVEL!"
echo   [code retour npm run icons : !RC!]
if !RC! NEQ 0 goto :fail
echo   Icones Windows generees :
dir "%PROJ%\src-tauri\icons"
set "GP_RELEASE_JSON=%PROJ%\release.json"
for /f "usebackq delims=" %%V in (`powershell -NoProfile -Command "(Get-Content -LiteralPath $env:GP_RELEASE_JSON -Raw | ConvertFrom-Json).versionName"`) do set "VERSION=%%V"
if not defined VERSION (echo   [ERREUR] Version illisible dans release.json. & goto :fail)
echo   Version a construire : %VERSION%
echo   tauri.conf.json :
type "%PROJ%\src-tauri\tauri.conf.json"
echo   [5/8] OK - %TIME%

rem ------------------------------------------------------------
set "STEP=6/8 Compilation Tauri release NSIS"
echo.
echo [6/8] %TIME% - Compilation Tauri release ^(la premiere fois, Cargo telecharge et compile beaucoup : patience^)...
cd /d "%PROJ%"
echo   Dossier courant : %CD%
echo   ^> npx tauri --version
call npx tauri --version
echo   [code retour tauri --version : !ERRORLEVEL!]
rem RC a ete ecrase par les codes retour : le remettre sur rc.exe pour tauri-winres
if defined RC_DIR set "RC=!RC_DIR!\rc.exe"
echo   ^> npx tauri build --bundles nsis --verbose
call npx tauri build --bundles nsis --verbose
set "RC=!ERRORLEVEL!"
echo   [code retour tauri build : !RC!]
if !RC! NEQ 0 goto :fail
echo   [6/8] OK - %TIME%

rem ------------------------------------------------------------
set "STEP=7/8 Recuperation installateur et exe portable"
echo.
echo [7/8] %TIME% - Recuperation de l'installateur NSIS et de l'exe portable...
set "NSIS_DIR=%PROJ%\src-tauri\target\release\bundle\nsis"
set "SETUP_SRC="
for /f "delims=" %%F in ('dir /b /o-d "%NSIS_DIR%\*_x64-setup.exe" 2^>nul') do if not defined SETUP_SRC set "SETUP_SRC=%NSIS_DIR%\%%F"
if not defined SETUP_SRC (echo   [ERREUR] Installateur NSIS introuvable dans %NSIS_DIR%. Contenu du dossier bundle : & dir /s /b "%PROJ%\src-tauri\target\release\bundle" & goto :fail)
set "PORTABLE_SRC=%PROJ%\src-tauri\target\release\glass-player.exe"
if not exist "%PORTABLE_SRC%" (echo   [ERREUR] Exe portable introuvable : %PORTABLE_SRC% & goto :fail)
echo   Installateur produit :
dir "%SETUP_SRC%"
echo   Exe portable produit :
dir "%PORTABLE_SRC%"
set "OUTDIR=%~dp0release-output\v%VERSION%"
if not exist "%OUTDIR%" mkdir "%OUTDIR%"
set "SETUP_NAME=Glass-Player-v%VERSION%-windows-x64-setup.exe"
set "PORTABLE_NAME=Glass-Player-v%VERSION%-windows-x64-portable.exe"
set "FINAL_SETUP=%OUTDIR%\%SETUP_NAME%"
set "FINAL_PORTABLE=%OUTDIR%\%PORTABLE_NAME%"
echo   ^> copy /y "%SETUP_SRC%" "%FINAL_SETUP%"
copy /y "%SETUP_SRC%" "%FINAL_SETUP%"
set "RC=!ERRORLEVEL!"
echo   [code retour copie installateur : !RC!]
if !RC! NEQ 0 goto :fail
echo   ^> copy /y "%PORTABLE_SRC%" "%FINAL_PORTABLE%"
copy /y "%PORTABLE_SRC%" "%FINAL_PORTABLE%"
set "RC=!ERRORLEVEL!"
echo   [code retour copie portable : !RC!]
if !RC! NEQ 0 goto :fail
echo   [7/8] OK - %TIME%

rem ------------------------------------------------------------
set "STEP=8/8 SHA-256 et metadonnees Windows"
echo.
echo [8/8] %TIME% - SHA-256, checksums-windows.txt et metadonnees...
set "GP_OUTDIR=%OUTDIR%"
set "GP_SETUP=%FINAL_SETUP%"
set "GP_PORTABLE=%FINAL_PORTABLE%"
set "GP_VERSION=%VERSION%"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop'; $setup=Get-Item -LiteralPath $env:GP_SETUP; $port=Get-Item -LiteralPath $env:GP_PORTABLE; $hs=(Get-FileHash -LiteralPath $setup.FullName -Algorithm SHA256).Hash.ToLowerInvariant(); $hp=(Get-FileHash -LiteralPath $port.FullName -Algorithm SHA256).Hash.ToLowerInvariant(); Write-Host ('  SHA-256 installateur : ' + $hs); Write-Host ('  SHA-256 portable     : ' + $hp); $lines=@(($hs + '  ' + $setup.Name), ($hp + '  ' + $port.Name)); Set-Content -LiteralPath (Join-Path $env:GP_OUTDIR 'checksums-windows.txt') -Value $lines -Encoding ASCII; $meta=[ordered]@{name='Glass Player'; versionName=$env:GP_VERSION; platform='Windows x64'; installer=$setup.Name; installerSizeBytes=$setup.Length; installerSha256=$hs; portable=$port.Name; portableSizeBytes=$port.Length; portableSha256=$hp; signed=$false; webview2='downloadBootstrapper'; offline=$true; ads=$false; tracking=$false; generatedAt=(Get-Date).ToString('yyyy-MM-ddTHH:mm:ssK')}; $meta | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $env:GP_OUTDIR 'metadata-windows.json') -Encoding UTF8; $notes=@('### Installation Windows', '', ('Telechargez `' + $setup.Name + '` depuis les fichiers de cette version et lancez-le. Version portable sans installation : `' + $port.Name + '`. Windows 10/11 64 bits, WebView2 requis (deja present sur Windows 11 et la plupart des Windows 10, sinon l''installateur le telecharge).'), '', 'L''installateur Windows n''est pas signe : si Windows SmartScreen affiche un avertissement, cliquez sur Informations complementaires puis Executer quand meme. Verifiez le SHA-256 dans checksums-windows.txt en cas de doute. F11 bascule le plein ecran (barre de titre masquee pendant le diaporama assombri), F11 ou Echap pour revenir en fenetre. Images de fond portrait affichees entieres avec le flou lateral par defaut (Reglages, Fond, Remplissage du fond), sans rien a installer.', '', ('SHA-256 installateur : `' + $hs + '`'), ('SHA-256 portable : `' + $hp + '`')); Set-Content -LiteralPath (Join-Path $env:GP_OUTDIR 'release-notes-windows.md') -Value $notes -Encoding UTF8"
set "RC=!ERRORLEVEL!"
echo   [code retour SHA-256/metadonnees : !RC!]
if !RC! NEQ 0 goto :fail
echo   Contenu de checksums-windows.txt :
type "%OUTDIR%\checksums-windows.txt"
echo   Contenu de metadata-windows.json :
type "%OUTDIR%\metadata-windows.json"
echo   Paragraphe a ajouter dans la description de la Release GitHub :
type "%OUTDIR%\release-notes-windows.md"
echo   ^> copy /y "%FINAL_SETUP%" "%DOCS%\%SETUP_NAME%"
copy /y "%FINAL_SETUP%" "%DOCS%\%SETUP_NAME%"
set "RC=!ERRORLEVEL!"
echo   [code retour copie installateur Documents : !RC!]
if !RC! NEQ 0 (echo   [ERREUR] Copie vers %DOCS% impossible. L'installateur reste ici : %FINAL_SETUP% & goto :fail)
copy /y "%FINAL_SETUP%" "%~dp0%SETUP_NAME%" >nul
copy /y "%FINAL_PORTABLE%" "%~dp0%PORTABLE_NAME%" >nul
dir "%FINAL_SETUP%" "%FINAL_PORTABLE%"
echo   [8/8] OK - %TIME%

echo.
echo ============================================================
echo   TERMINE - debut %T0%, fin %TIME%
echo   Installateur : %FINAL_SETUP%
echo   Portable     : %FINAL_PORTABLE%
echo   Checksums    : %OUTDIR%\checksums-windows.txt
echo   Metadonnees  : %OUTDIR%\metadata-windows.json
echo   Paragraphe Release : %OUTDIR%\release-notes-windows.md
echo   Copie Documents : %DOCS%\%SETUP_NAME%
echo   Journal complet : %LOG%
echo ============================================================
echo   A joindre a la Release GitHub v%VERSION% existante :
echo     %SETUP_NAME%
echo     %PORTABLE_NAME%
echo     checksums-windows.txt
echo   Puis ajouter le paragraphe de release-notes-windows.md
echo   dans la description de la Release.
explorer /select,"%FINAL_SETUP%"
exit /b 0

:fail
echo.
echo ============================================================
echo   [ECHEC] Etape : %STEP%
echo   Heure : %TIME%
echo   Lis les messages [ERREUR] juste au-dessus, corrige, puis relance ce fichier.
echo   Tout l'historique est dans le journal : %LOG%
echo   Astuce : envoie-moi ce fichier log si tu veux que je regarde l'erreur.
echo ============================================================
cd /d "%USERPROFILE%"
exit /b 1
