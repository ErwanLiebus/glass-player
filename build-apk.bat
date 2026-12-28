@echo off
setlocal EnableExtensions EnableDelayedExpansion
chcp 65001 >nul
title Glass Player - reconstruction complete de l'APK (verbeux)

rem ============================================================
rem  PARAMETRES (modifie ici si besoin)
rem ============================================================
set "DOCS=%USERPROFILE%\Documents"
if exist "%USERPROFILE%\OneDrive\Documents" set "DOCS=%USERPROFILE%\OneDrive\Documents"
if defined GP_DOCS set "DOCS=%GP_DOCS%"
set "PROJ=C:\Projets\glass-player"
if defined GP_PROJ set "PROJ=%GP_PROJ%"
rem  Mode : build-apk.bat        = APK debug de test
rem         build-apk.bat release = APK release signe pour GitHub
if defined GP_MODE set "MODE=%GP_MODE%"
if not defined MODE set "MODE=%~1"
if not defined MODE set "MODE=debug"
if /i "%MODE%"=="debug" set "MODE=debug"
if /i "%MODE%"=="release" set "MODE=release"
if /i not "%MODE%"=="debug" if /i not "%MODE%"=="release" (
  echo [ERREUR] Mode inconnu : %MODE%
  echo Usage : build-apk.bat debug
  echo         build-apk.bat release
  pause
  exit /b 2
)
set "GP_MODE=%MODE%"
if "%MODE%"=="release" (
  set "GRADLE_TASK=assembleRelease"
  set "APK_REL=android\app\build\outputs\apk\release\app-release.apk"
) else (
  set "GRADLE_TASK=assembleDebug"
  set "APK_REL=android\app\build\outputs\apk\debug\app-debug.apk"
)
set "LOG=%DOCS%\glass-player-build.log"
rem  1 = supprime aussi le cache Gradle global : plus lent, mais regle les erreurs de cache corrompu
set "PURGE_GRADLE_CACHE=0"
rem  1 = Gradle en mode --info : TRES verbeux (des milliers de lignes, tout est dans le log)
set "GRADLE_INFO=0"

rem ============================================================
rem  JOURNAL : tout ce qui s'affiche est aussi ecrit dans %LOG%
rem  Le script se relance une fois sous PowerShell pour ca.
rem ============================================================
if not defined GP_LOGGED (
  set "GP_LOGGED=1"
  set "GP_BAT=%~f0"
  set "GP_LOG=%LOG%"
  echo Journal complet : %LOG%
  > "%TEMP%\gp_run.ps1" echo $ErrorActionPreference = 'Continue'
  >> "%TEMP%\gp_run.ps1" echo if ^(Test-Path $env:GP_LOG^) { Remove-Item $env:GP_LOG -Force }
  >> "%TEMP%\gp_run.ps1" echo ^& cmd /c "`"$env:GP_BAT`"" 2^>^&1 ^| ForEach-Object { $_; $_ ^| Out-File -LiteralPath $env:GP_LOG -Append -Encoding utf8 }
  >> "%TEMP%\gp_run.ps1" echo exit $LASTEXITCODE
  powershell -NoProfile -ExecutionPolicy Bypass -File "%TEMP%\gp_run.ps1"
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
echo   GLASS PLAYER - reconstruction propre de l'APK %MODE%
echo   Debut : %DATE% %TIME%
echo   Utilisateur : %USERNAME%   Machine : %COMPUTERNAME%
echo   Dossier du script : %~dp0
echo   Projet : %PROJ%
echo   Documents : %DOCS%
echo   Journal : %LOG%
echo ============================================================

rem ------------------------------------------------------------
set "STEP=1/11 Verification des outils"
echo.
echo [1/11] %TIME% - Verification des outils...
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
rem Capacitor 8 / Gradle 8.14.3 exige JDK 21. Le JBR d'Android Studio peut
rem etre Java 25, qui provoque : Unsupported class file major version 69.
set "GP_JDK21="
if defined GP_JAVA_HOME if exist "%GP_JAVA_HOME%\bin\java.exe" set "GP_JDK21=%GP_JAVA_HOME%"
if not defined GP_JDK21 for /d %%D in ("%ProgramFiles%\Eclipse Adoptium\jdk-21*") do if exist "%%~fD\bin\java.exe" set "GP_JDK21=%%~fD"
if not defined GP_JDK21 for /d %%D in ("%ProgramFiles%\Microsoft\jdk-21*") do if exist "%%~fD\bin\java.exe" set "GP_JDK21=%%~fD"
if not defined GP_JDK21 for /d %%D in ("%ProgramFiles%\Java\jdk-21*") do if exist "%%~fD\bin\java.exe" set "GP_JDK21=%%~fD"
if not defined GP_JDK21 for /d %%D in ("%ProgramFiles%\Amazon Corretto\jdk21*") do if exist "%%~fD\bin\java.exe" set "GP_JDK21=%%~fD"
if not defined GP_JDK21 for /d %%D in ("%USERPROFILE%\.jdks\*21*") do if exist "%%~fD\bin\java.exe" set "GP_JDK21=%%~fD"
if defined GP_JDK21 (
  set "JAVA_HOME=%GP_JDK21%"
) else if exist "C:\Program Files\Android\Android Studio\jbr\bin\java.exe" (
  set "JAVA_HOME=C:\Program Files\Android\Android Studio\jbr"
)
echo   JAVA_HOME = %JAVA_HOME%
if not exist "%JAVA_HOME%\bin\java.exe" (echo   [ERREUR] JDK introuvable. Installe Android Studio : https://developer.android.com/studio & goto :fail)
set "PATH=%JAVA_HOME%\bin;%PATH%"
echo   ^> cmd /c "java -version 2>&1"
cmd /c "java -version 2>&1"
set "JAVA_VERSION="
for /f "tokens=3" %%V in ('java -XshowSettings:properties -version 2^>^&1 ^| findstr /C:"java.version ="') do set "JAVA_VERSION=%%V"
set "JAVA_MAJOR="
for /f "delims=." %%V in ("%JAVA_VERSION%") do if not defined JAVA_MAJOR set "JAVA_MAJOR=%%V"
echo   Java detecte : %JAVA_VERSION% ^(majeure %JAVA_MAJOR%^)
if not "%JAVA_MAJOR%"=="21" (
  echo   [ERREUR] JDK 21 requis pour Capacitor 8 / Gradle 8.14.3.
  echo   Java %JAVA_MAJOR% provoque : Unsupported class file major version 69.
  echo   Installe JDK 21 avec cette commande PowerShell :
  echo     winget install --id EclipseAdoptium.Temurin.21.JDK -e
  echo   Puis relance build-apk.bat. Il detectera JDK 21 automatiquement.
  goto :fail
)
echo   [OK] JDK 21
if not defined ANDROID_HOME set "ANDROID_HOME=%LOCALAPPDATA%\Android\Sdk"
echo   ANDROID_HOME = %ANDROID_HOME%
if not exist "%ANDROID_HOME%\platform-tools" (echo   [ERREUR] SDK Android introuvable dans %ANDROID_HOME%. Ouvre Android Studio une fois pour installer le SDK. & goto :fail)
set "ANDROID_SDK_ROOT=%ANDROID_HOME%"
echo   Contenu du SDK :
dir /b "%ANDROID_HOME%"
echo   Espace libre sur C: :
powershell -NoProfile -Command "Get-PSDrive C | ForEach-Object { '  Libre : {0:N1} Go / {1:N1} Go' -f ($_.Free/1GB), (($_.Free+$_.Used)/1GB) }"
echo   [1/11] OK - %TIME%

rem ------------------------------------------------------------
set "STEP=2/11 Arret de Gradle"
echo.
echo [2/11] %TIME% - Arret des processus Gradle qui bloquent les fichiers...
if exist "%PROJ%\android\gradlew.bat" (
  echo   ^> gradlew.bat --stop
  pushd "%PROJ%\android" & call gradlew.bat --stop & echo   [code retour gradle --stop : !ERRORLEVEL!] & popd
) else (
  echo   Pas de projet Android existant, rien a arreter cote Gradle.
)
echo   Processus java restants :
tasklist /fi "imagename eq java.exe"
echo   [2/11] OK - %TIME%

rem ------------------------------------------------------------
set "STEP=3/11 Suppression de %PROJ%"
echo.
echo [3/11] %TIME% - Suppression de %PROJ% ...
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
  mkdir "%TEMP%\gp_empty" 2>nul
  echo   ^> robocopy "%TEMP%\gp_empty" "%PROJ%" /MIR
  robocopy "%TEMP%\gp_empty" "%PROJ%" /MIR /NP
  echo   [code retour robocopy : !ERRORLEVEL!]
  rmdir /s /q "%PROJ%"
  echo   [code retour rmdir final : !ERRORLEVEL!]
)
if exist "%PROJ%" (echo   [ERREUR] Impossible de supprimer %PROJ%. Ferme Android Studio, VS Code et les terminaux ouverts dessus, puis relance. & goto :fail)
if "%PURGE_GRADLE_CACHE%"=="1" (
  echo   Purge du cache Gradle global...
  rmdir /s /q "%USERPROFILE%\.gradle\caches"
  rmdir /s /q "%USERPROFILE%\.gradle\daemon"
  echo   Cache Gradle purge.
) else (
  echo   Cache Gradle global conserve ^(PURGE_GRADLE_CACHE=0^).
)
mkdir "%PROJ%"
echo   Dossier recree : %PROJ%
echo   [3/11] OK - %TIME%

rem ------------------------------------------------------------
set "STEP=4/11 Recuperation des fichiers depuis Documents"
echo.
echo [4/11] %TIME% - Recuperation des fichiers depuis %DOCS% ...
echo   Contenu de %DOCS% ^(fichiers glass*^) :
dir /b "%DOCS%\glass*" 2>nul
set "SRC="
if exist "%~dp0glass-player.zip" (
  echo   Archive glass-player.zip trouvee a cote du script : %~dp0glass-player.zip
  dir "%~dp0glass-player.zip"
  echo   Extraction vers %TEMP%\gp_extract ...
  rmdir /s /q "%TEMP%\gp_extract" 2>nul
  set "GP_ZIP=%~dp0glass-player.zip"
  set "GP_EXTRACT=%TEMP%\gp_extract"
  powershell -NoProfile -Command "Expand-Archive -LiteralPath $env:GP_ZIP -DestinationPath $env:GP_EXTRACT -Force; Get-ChildItem -LiteralPath $env:GP_EXTRACT -Recurse -File | ForEach-Object { '    extrait : ' + $_.FullName }"
  echo   [code retour extraction : !ERRORLEVEL!]
  if exist "%TEMP%\gp_extract\glass-player\package.json" set "SRC=%TEMP%\gp_extract\glass-player"
  if not defined SRC if exist "%TEMP%\gp_extract\package.json" set "SRC=%TEMP%\gp_extract"
)
if not defined SRC if exist "%DOCS%\glass-player\package.json" set "SRC=%DOCS%\glass-player"
if not defined SRC if exist "%DOCS%\glass-player.zip" (
  echo   Archive glass-player.zip trouvee dans Documents :
  dir "%DOCS%\glass-player.zip"
  echo   Extraction vers %TEMP%\gp_extract ...
  rmdir /s /q "%TEMP%\gp_extract" 2>nul
  set "GP_ZIP=%DOCS%\glass-player.zip"
  set "GP_EXTRACT=%TEMP%\gp_extract"
  powershell -NoProfile -Command "Expand-Archive -LiteralPath $env:GP_ZIP -DestinationPath $env:GP_EXTRACT -Force; Get-ChildItem -LiteralPath $env:GP_EXTRACT -Recurse -File | ForEach-Object { '    extrait : ' + $_.FullName }"
  echo   [code retour extraction : !ERRORLEVEL!]
  if exist "%TEMP%\gp_extract\glass-player\package.json" set "SRC=%TEMP%\gp_extract\glass-player"
  if not defined SRC if exist "%TEMP%\gp_extract\package.json" set "SRC=%TEMP%\gp_extract"
)
if not defined SRC if exist "%USERPROFILE%\Downloads\glass-player.zip" (
  echo   Archive trouvee dans Telechargements :
  dir "%USERPROFILE%\Downloads\glass-player.zip"
  echo   Extraction vers %TEMP%\gp_extract ...
  rmdir /s /q "%TEMP%\gp_extract" 2>nul
  set "GP_ZIP=%USERPROFILE%\Downloads\glass-player.zip"
  set "GP_EXTRACT=%TEMP%\gp_extract"
  powershell -NoProfile -Command "Expand-Archive -LiteralPath $env:GP_ZIP -DestinationPath $env:GP_EXTRACT -Force; Get-ChildItem -LiteralPath $env:GP_EXTRACT -Recurse -File | ForEach-Object { '    extrait : ' + $_.FullName }"
  echo   [code retour extraction : !ERRORLEVEL!]
  if exist "%TEMP%\gp_extract\glass-player\package.json" set "SRC=%TEMP%\gp_extract\glass-player"
  if not defined SRC if exist "%TEMP%\gp_extract\package.json" set "SRC=%TEMP%\gp_extract"
)
if not defined SRC (echo   [ERREUR] Aucun projet trouve : mets glass-player.zip a cote du script, dans %DOCS% ou dans Telechargements. & goto :fail)
echo   Source retenue : %SRC%
echo   ^> robocopy "%SRC%" "%PROJ%" /E ^(sans node_modules, android, target, .git, *.apk^)
robocopy "%SRC%" "%PROJ%" /E /XD "%SRC%\node_modules" "%SRC%\android" "%SRC%\src-tauri\target" "%SRC%\.git" "%SRC%\release-output" "%SRC%\assets" /XF *.apk *.aab *.jks *.keystore key.properties .env .env.* *.log /NP /TS /FP
set "RC=!ERRORLEVEL!"
echo   [code retour robocopy : !RC!]  ^(0 a 7 = OK, 8 et plus = erreur^)
if !RC! GEQ 8 (echo   [ERREUR] Echec de la copie. Si les fichiers sont dans OneDrive : clic droit sur le dossier, Toujours conserver sur cet appareil. & goto :fail)
if not exist "%PROJ%\package.json" (echo   [ERREUR] package.json absent apres copie. & goto :fail)
echo   Arbre du projet copie :
set "GP_PATH=%PROJ%"
powershell -NoProfile -Command "Get-ChildItem -LiteralPath $env:GP_PATH -Recurse -File | ForEach-Object { '    {0}  ({1:N0} octets, {2})' -f $_.FullName.Replace($env:GP_PATH + '\',''), $_.Length, $_.LastWriteTime }"
rem  Controle : le zip de Documents doit etre la derniere version
for %%F in (NativeBridge StoragePlugin BrightnessPlugin ScreenControl MediaControlPlugin MediaPlaybackService FolderAccessPlugin SafWebViewClient MainActivity) do (
  if exist "%PROJ%\native\android\%%F.java" (
    echo   [OK] native\android\%%F.java present
  ) else (
    echo   [ERREUR] Fichier manquant : native\android\%%F.java. Le zip dans Documents est ancien, remplace-le par le dernier glass-player.zip. & goto :fail
  )
)
findstr /c:"GlassNative" "%PROJ%\www\index.html" >nul
if errorlevel 1 (echo   [ERREUR] www\index.html ne contient pas le pont natif GlassNative : le zip dans Documents est ancien. & goto :fail)
echo   [OK] Pont natif GlassNative present dans www\index.html
findstr /c:"saverSec" "%PROJ%\www\index.html" >nul
if errorlevel 1 (echo   [ERREUR] Ecran de veille absent de www\index.html : le zip est ancien. & goto :fail)
echo   [OK] Luminosite automatique et ecran de veille presents
echo   [4/11] OK - %TIME%

rem ------------------------------------------------------------
set "STEP=5/11 Installation des dependances npm"
echo.
echo [5/11] %TIME% - npm install ...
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
echo   [5/11] OK - %TIME%

rem ------------------------------------------------------------
set "STEP=6/11 Generation des icones PNG"
echo.
echo [6/11] %TIME% - npm run icons ...
echo   ^> npm run icons
call npm run icons
set "RC=!ERRORLEVEL!"
echo   [code retour npm run icons : !RC!]
if !RC! NEQ 0 goto :fail
echo   Icones generees :
dir /s /b "%PROJ%\www\icons" "%PROJ%\assets" 2>nul
echo   [6/11] OK - %TIME%

rem ------------------------------------------------------------
set "STEP=7/11 Creation du projet Android"
echo.
echo [7/11] %TIME% - npx cap add android ^(projet Android neuf^) ...
echo   ^> npx cap add android
call npx cap add android
set "RC=!ERRORLEVEL!"
echo   [code retour cap add android : !RC!]
if !RC! NEQ 0 goto :fail
if not exist "%PROJ%\android\gradlew.bat" (echo   [ERREUR] Le projet Android n'a pas ete cree. & goto :fail)
set "SDKP=%ANDROID_HOME:\=/%"
> "%PROJ%\android\local.properties" echo sdk.dir=%SDKP%
echo   android\local.properties :
type "%PROJ%\android\local.properties"
echo   Versions Capacitor / Gradle du projet genere :
findstr /i /c:"capacitor" "%PROJ%\android\variables.gradle" 2>nul
findstr /i /c:"distributionUrl" "%PROJ%\android\gradle\wrapper\gradle-wrapper.properties" 2>nul
set "SDKM=%ANDROID_HOME%\cmdline-tools\latest\bin\sdkmanager.bat"
if exist "%SDKM%" (
  echo   Acceptation des licences du SDK ^(sortie complete^)...
  (for /l %%i in (1,1,40) do @echo y) | cmd /c call "%SDKM%" --licenses
  set "RC=!ERRORLEVEL!"
  echo   [code retour sdkmanager --licenses : !RC!]
  if !RC! NEQ 0 (
    if "%MODE%"=="release" (echo   [ERREUR] Licences SDK non acceptees : release annulee. & goto :fail)
    echo   [AVERTISSEMENT] Licences SDK non acceptees, Gradle peut echouer ensuite.
  )
) else (
  echo   [AVERTISSEMENT] sdkmanager absent : si Gradle parle de licences, ouvre Android Studio, SDK Manager, SDK Tools, Command-line Tools.
)
echo   [7/11] OK - %TIME%

rem ------------------------------------------------------------
set "STEP=8/11 Icones Android et code natif"
echo.
echo [8/11] %TIME% - npm run cap:assets ^(icones Android^) ...
echo   ^> npm run cap:assets
call npm run cap:assets
set "RC=!ERRORLEVEL!"
echo   [code retour cap:assets : !RC!]
if !RC! NEQ 0 (
  if "%MODE%"=="release" (echo   [ERREUR] Icones Android non generees : release annulee. & goto :fail)
  echo   [AVERTISSEMENT] Icones Android non generees, l'icone par defaut sera utilisee.
)
echo.
echo        npm run android:native ^(explorateur, notifications, luminosite, flux^) ...
echo   ^> npm run android:native
call npm run android:native
set "RC=!ERRORLEVEL!"
echo   [code retour android:native : !RC!]
if !RC! NEQ 0 goto :fail
echo   Fichiers natifs installes dans le projet Android :
dir /b "%PROJ%\android\app\src\main\java\com\glassplayer\app"
echo   [8/11] OK - %TIME%

rem ------------------------------------------------------------
set "STEP=9/11 npx cap sync android"
echo.
echo [9/11] %TIME% - npx cap sync android ...
echo   ^> npx cap sync android
call npx cap sync android
set "RC=!ERRORLEVEL!"
echo   [code retour cap sync : !RC!]
if !RC! NEQ 0 goto :fail
echo   Page copiee dans l'APK :
dir "%PROJ%\android\app\src\main\assets\public\index.html"
echo   ^> npm run check
call npm run check
set "RC=!ERRORLEVEL!"
echo   [code retour npm run check : !RC!]
if !RC! NEQ 0 goto :fail
if "%MODE%"=="release" (
  if not defined GLASS_PLAYER_KEY_PROPERTIES if exist "%~dp0glass-player-key.properties" set "GLASS_PLAYER_KEY_PROPERTIES=%~dp0glass-player-key.properties"
  if not defined GLASS_PLAYER_KEY_PROPERTIES if exist "%DOCS%\Glass-Player-Private\key.properties" set "GLASS_PLAYER_KEY_PROPERTIES=%DOCS%\Glass-Player-Private\key.properties"
  if not defined GLASS_PLAYER_KEY_PROPERTIES if exist "%USERPROFILE%\Documents\Glass-Player-Private\key.properties" set "GLASS_PLAYER_KEY_PROPERTIES=%USERPROFILE%\Documents\Glass-Player-Private\key.properties"
  if defined GLASS_PLAYER_KEY_PROPERTIES (
    echo   Signature release : fichier de proprietes trouve ^(contenu jamais affiche^).
  ) else (
    echo   [ERREUR] Signature release introuvable.
    echo   Cree d'abord la cle avec tools\create-release-key.bat, puis place key.properties hors du projet.
    echo   Emplacements cherches : a cote de build-apk.bat sous le nom glass-player-key.properties,
    echo   ou dans Documents\Glass-Player-Private\key.properties.
    goto :fail
  )
)
echo   ^> node tools\android-release.mjs --%MODE%
call node tools\android-release.mjs --%MODE%
set "RC=!ERRORLEVEL!"
echo   [code retour preparation Android %MODE% : !RC!]
if !RC! NEQ 0 goto :fail
echo   [9/11] OK - %TIME%

rem ------------------------------------------------------------
set "STEP=10/11 Controle du projet Android avant compilation"
echo.
echo [10/11] %TIME% - Controle du manifeste, des plugins et de la page copiee...
set "AND=%PROJ%\android\app\src\main"
echo   --- AndroidManifest.xml complet ---
type "%AND%\AndroidManifest.xml"
echo   --- fin du manifeste ---
for %%P in (MANAGE_EXTERNAL_STORAGE POST_NOTIFICATIONS FOREGROUND_SERVICE_MEDIA_PLAYBACK MediaPlaybackService) do (
  findstr /c:"%%P" "%AND%\AndroidManifest.xml" >nul
  if errorlevel 1 (echo   [ERREUR] AndroidManifest.xml : %%P manquant. & goto :fail) else (echo   [OK] Manifeste : %%P)
)
findstr /c:"android.permission.INTERNET" "%AND%\AndroidManifest.xml" >nul
if not errorlevel 1 (echo   [ERREUR] Permission INTERNET presente alors que Glass Player doit rester hors ligne. & goto :fail)
echo   [OK] Manifeste : aucune permission INTERNET
for %%P in (NativeBridge StoragePlugin BrightnessPlugin ScreenControl MediaControlPlugin FolderAccessPlugin SafWebViewClient) do (
  findstr /c:"%%P" "%AND%\java\com\glassplayer\app\MainActivity.java" >nul
  if errorlevel 1 (echo   [ERREUR] MainActivity.java : %%P non enregistre. & goto :fail) else (echo   [OK] MainActivity : %%P)
)
findstr /c:"GlassNative" "%AND%\assets\public\index.html" >nul
if errorlevel 1 (echo   [ERREUR] La page copiee dans l'APK est ancienne ^(pont GlassNative absent^). & goto :fail)
echo   [OK] Page copiee a jour ^(pont GlassNative present^)
echo   Tout est en place.
echo   [10/11] OK - %TIME%

rem ------------------------------------------------------------
set "STEP=11/11 Compilation Gradle"
echo.
echo [11/11] %TIME% - Compilation de l'APK %MODE% ^(la premiere fois, Gradle telecharge beaucoup : patience^)...
cd /d "%PROJ%\android"
echo   Dossier courant : %CD%
echo   ^> gradlew.bat --version
call gradlew.bat --version
echo   ^> gradlew.bat --stop
call gradlew.bat --stop
if "%GRADLE_INFO%"=="1" (
  echo   ^> gradlew.bat %GRADLE_TASK% --no-daemon --stacktrace --warning-mode all --info
  call gradlew.bat %GRADLE_TASK% --no-daemon --stacktrace --warning-mode all --info
) else (
  echo   ^> gradlew.bat %GRADLE_TASK% --no-daemon --stacktrace --warning-mode all
  call gradlew.bat %GRADLE_TASK% --no-daemon --stacktrace --warning-mode all
)
set "RC=!ERRORLEVEL!"
echo   [code retour Gradle %GRADLE_TASK% : !RC!]
if !RC! NEQ 0 goto :fail
echo   ^> gradlew.bat --stop
call gradlew.bat --stop

set "APK=%PROJ%\%APK_REL%"
if not exist "%APK%" (echo   [ERREUR] APK introuvable : %APK% & goto :fail)
echo   APK compile :
dir "%APK%"

rem Nom final et dossier de sortie selon release.json
set "GP_RELEASE_JSON=%PROJ%\release.json"
for /f "usebackq delims=" %%V in (`powershell -NoProfile -Command "(Get-Content -LiteralPath $env:GP_RELEASE_JSON -Raw | ConvertFrom-Json).versionName"`) do set "VERSION=%%V"
if not defined VERSION (echo   [ERREUR] Version illisible dans release.json. & goto :fail)
if "%MODE%"=="release" (
  set "APKNAME=Glass-Player-v%VERSION%-universal.apk"
  set "OUTDIR=%~dp0release-output\v%VERSION%"
) else (
  set "APKNAME=Glass-Player-debug.apk"
  set "OUTDIR=%~dp0release-output\debug"
)
if not exist "%OUTDIR%" mkdir "%OUTDIR%"
set "FINAL_APK=%OUTDIR%\%APKNAME%"
copy /y "%APK%" "%FINAL_APK%" >nul
if errorlevel 1 (echo   [ERREUR] Copie de l'APK final impossible. & goto :fail)

rem Outils de verification du SDK : derniere version de build-tools
set "AAPT2="
set "APKSIGNER="
for /f "delims=" %%D in ('dir /b /ad /o-n "%ANDROID_HOME%\build-tools" 2^>nul') do (
  if not defined AAPT2 if exist "%ANDROID_HOME%\build-tools\%%D\aapt2.exe" set "AAPT2=%ANDROID_HOME%\build-tools\%%D\aapt2.exe"
  if not defined APKSIGNER if exist "%ANDROID_HOME%\build-tools\%%D\apksigner.bat" set "APKSIGNER=%ANDROID_HOME%\build-tools\%%D\apksigner.bat"
)
if not defined AAPT2 (echo   [ERREUR] aapt2.exe introuvable dans le SDK Android. & goto :fail)
if not defined APKSIGNER (echo   [ERREUR] apksigner.bat introuvable dans le SDK Android. & goto :fail)
echo   aapt2 : %AAPT2%
echo   apksigner : %APKSIGNER%
echo   ^> apksigner verify --verbose --print-certs "%FINAL_APK%"
call "%APKSIGNER%" verify --verbose --print-certs "%FINAL_APK%"
set "RC=!ERRORLEVEL!"
echo   [code retour apksigner : !RC!]
if !RC! NEQ 0 (echo   [ERREUR] Signature APK invalide. & goto :fail)
echo   ^> aapt2 dump badging "%FINAL_APK%"
"%AAPT2%" dump badging "%FINAL_APK%" | findstr /b /c:"package:" /c:"application-label" /c:"sdkVersion" /c:"targetSdkVersion" /c:"native-code"
echo   ^> generation des metadonnees, du SHA-256 et des notes de version
powershell -NoProfile -ExecutionPolicy Bypass -File "%PROJ%\tools\release-metadata.ps1" -Apk "%FINAL_APK%" -OutputDir "%OUTDIR%" -Mode "%MODE%" -Aapt2 "%AAPT2%" -Apksigner "%APKSIGNER%" -ReleaseJson "%PROJ%\release.json"
set "RC=!ERRORLEVEL!"
echo   [code retour metadonnees : !RC!]
if !RC! NEQ 0 goto :fail

echo   ^> copy /y "%FINAL_APK%" "%DOCS%\%APKNAME%"
copy /y "%FINAL_APK%" "%DOCS%\%APKNAME%"
set "RC=!ERRORLEVEL!"
echo   [code retour copie APK Documents : !RC!]
if !RC! NEQ 0 (echo   [ERREUR] Copie vers %DOCS% impossible. L'APK reste ici : %FINAL_APK% & goto :fail)
copy /y "%FINAL_APK%" "%~dp0%APKNAME%" >nul
dir "%FINAL_APK%"
type "%OUTDIR%\checksums.txt"
echo   Metadonnees : %OUTDIR%\metadata.json
echo   Notes de version : %OUTDIR%\release-notes.md

echo.
echo ============================================================
echo   TERMINE - debut %T0%, fin %TIME%
echo   APK : %FINAL_APK%
echo   Copie Documents : %DOCS%\%APKNAME%
echo   Metadonnees et checksum : %OUTDIR%
echo   Journal complet : %LOG%
echo ============================================================
explorer /select,"%FINAL_APK%"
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
