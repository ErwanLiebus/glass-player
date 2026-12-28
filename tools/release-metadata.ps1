param(
    [Parameter(Mandatory = $true)][string]$Apk,
    [Parameter(Mandatory = $true)][string]$OutputDir,
    [Parameter(Mandatory = $true)][string]$Mode,
    [Parameter(Mandatory = $true)][string]$Aapt2,
    [Parameter(Mandatory = $true)][string]$Apksigner,
    [Parameter(Mandatory = $true)][string]$ReleaseJson
)

$ErrorActionPreference = 'Stop'

if (-not (Test-Path -LiteralPath $Apk)) { throw "APK introuvable : $Apk" }
New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null

$release = Get-Content -LiteralPath $ReleaseJson -Raw | ConvertFrom-Json
$badging = & $Aapt2 dump badging $Apk
if ($LASTEXITCODE -ne 0) { throw "aapt2 dump badging a échoué" }

function Match-One([string]$Pattern, [string]$Default = '') {
    foreach ($line in $badging) {
        if ($line -match $Pattern) { return $Matches[1] }
    }
    return $Default
}

$applicationId = Match-One "package: name='([^']+)'" $release.applicationId
$versionCode = [int](Match-One "versionCode='(\d+)'" ([string]$release.versionCode))
$versionName = Match-One "versionName='([^']+)'" $release.versionName
$minSdk = [int](Match-One "sdkVersion:'(\d+)'" ([string]$release.minSdk))
$targetSdk = [int](Match-One "targetSdkVersion:'(\d+)'" '0')
$label = Match-One "application-label:'([^']+)'" $release.name
$nativeLine = $badging | Where-Object { $_ -like 'native-code:*' } | Select-Object -First 1
$abis = @()
if ($nativeLine) {
    $abis = [regex]::Matches($nativeLine, "'([^']+)'") | ForEach-Object { $_.Groups[1].Value }
}
$abiText = if ($abis.Count -gt 0) { $abis -join ', ' } else { 'universal (aucune bibliothèque native)' }

$androidNames = @{
    24 = 'Android 7.0'; 25 = 'Android 7.1'; 26 = 'Android 8.0'; 27 = 'Android 8.1'
    28 = 'Android 9'; 29 = 'Android 10'; 30 = 'Android 11'; 31 = 'Android 12'
    32 = 'Android 12L'; 33 = 'Android 13'; 34 = 'Android 14'; 35 = 'Android 15'
    36 = 'Android 16'
}
$minAndroid = if ($androidNames.ContainsKey($minSdk)) { $androidNames[$minSdk] } else { "API $minSdk" }

$signerOutput = & $Apksigner verify --verbose --print-certs $Apk 2>&1
if ($LASTEXITCODE -ne 0) { throw "apksigner verify a échoué" }
$certSha256 = ''
foreach ($line in $signerOutput) {
    if ($line -match 'certificate SHA-256 digest:\s*([0-9a-fA-F:]+)') {
        $certSha256 = $Matches[1].ToLowerInvariant()
        break
    }
}

$file = Get-Item -LiteralPath $Apk
$hash = (Get-FileHash -LiteralPath $Apk -Algorithm SHA256).Hash.ToLowerInvariant()
$sizeMb = [Math]::Round($file.Length / 1MB, 2)

$metadata = [ordered]@{
    name = $label
    applicationId = $applicationId
    versionName = $versionName
    versionCode = $versionCode
    mode = $Mode
    abi = $abiText
    minSdk = $minSdk
    minAndroid = $minAndroid
    targetSdk = $targetSdk
    fileName = $file.Name
    sizeBytes = $file.Length
    sizeMiB = $sizeMb
    sha256 = $hash
    signingCertificateSha256 = $certSha256
    offline = $true
    ads = $false
    tracking = $false
    generatedAt = (Get-Date).ToString('yyyy-MM-ddTHH:mm:ssK')
}

$metadata | ConvertTo-Json -Depth 4 |
    Set-Content -LiteralPath (Join-Path $OutputDir 'metadata.json') -Encoding UTF8

"$hash  $($file.Name)" |
    Set-Content -LiteralPath (Join-Path $OutputDir 'checksums.txt') -Encoding ASCII

$notes = @"
## Glass Player v$versionName

Lecteur multimédia local hors ligne : audio, vidéo et diaporama photo, sans compte, sans publicité et sans suivi.

### Nouveautés

- Parcourir : tri des fichiers du dossier (A → Z, Z → A, récents d'abord, anciens d'abord) et recherche par nom de fichier dans le dossier ouvert.
- Luminosité automatique : pourcentage réglable de 1 à 100 % après le délai (1 % par défaut), conservé pendant le diaporama d'écran de veille.
- Fond photo : réglage **Remplissage du fond** (Réglages → Fond) : **Flou latéral** affiche une image dont le format ne remplit pas l'écran entière et nette au centre, côtés remplis par la même image zoomée et floutée, façon TikTok (par défaut sur PC) ; **Recadrer** garde l'ancien comportement (par défaut sur téléphone).

### Quelle version choisir ?

La **v1.0.0 fonctionne parfaitement** : c'est l'interface **verre classique**, complète, avec la file d'attente et tous les boutons affichés en permanence, et l'effet de verre bien présent partout. Elle reçoit quand même les mises à jour de personnalisation : tri et recherche dans Parcourir, boutons espacés dans l'explorateur et pourcentage de luminosité automatique réglable. Seule la nouvelle interface épurée n'y est pas. Si vous préférez cette interface d'origine, téléchargez la **v1.0.0**.

La **v1.0.1** reprend la même base, avec une interface **beaucoup mieux travaillée et plus épurée**, sur téléphone comme sur PC : image de fond dégagée, titre seul sur l'image, file d'attente et réglages en panneaux à la demande et boutons espacés dans l'explorateur. Elle garde une plaque de verre réglable derrière le titre, les barres en verre et tous les réglages Verre (flou, saturation, opacité, brillance, teinte d'accent, réfraction). Elle ajoute aussi le tri et la recherche dans Parcourir et le pourcentage de luminosité automatique réglable. Les fonds animés par défaut (orbes, bulles, aurore, quand aucune photo n'est affichée) sont toujours en qualité maximale 2K, quel que soit le preset graphique choisi. Paroles synchronisées embarquées : si le fichier musique contient des paroles synchronisées dans ses métadonnées (LRC, par exemple écrites avec Automatag), elles s'affichent automatiquement à la place du titre, dans la plaque de verre, et défilent en suivant la lecture — aucun bouton, et sans paroles synchronisées le titre reste affiché comme avant. Si vous préférez l'interface épurée, téléchargez la **v1.0.1**.

### ⚠️ Mode graphique « Beau » : téléphones très puissants uniquement

Le preset **Beau** (Réglages → Système → Mode graphique) pousse les effets de verre, reflets et animations au maximum. Ne l'activez que sur un téléphone **haut de gamme très puissant**. Sur un téléphone milieu de gamme, il provoque de forts ralentissements et des bugs d'affichage : par exemple, sur un **Redmi Note 15 Pro 5G**, le mode Beau rame beaucoup et n'est pas utilisable au quotidien. Sur ce type d'appareil, laissez le mode sur **Auto** (recommandé), **Éco** ou **Perfs**.

### Installation Android

1. Téléchargez ``$($file.Name)`` depuis les fichiers de cette version.
2. Ouvrez le fichier APK sur le téléphone.
3. Si Android le demande, autorisez temporairement l'installation depuis le navigateur ou le gestionnaire de fichiers utilisé.
4. Pour une mise à jour, installez le nouvel APK par-dessus l'ancien sans désinstaller Glass Player.

### Installation Windows

Téléchargez ``Glass-Player-v$versionName-windows-x64-setup.exe`` depuis les fichiers de cette version et lancez-le. Version portable sans installation : ``Glass-Player-v$versionName-windows-x64-portable.exe``. Windows 10/11 64 bits, WebView2 requis (déjà présent sur Windows 11 et la plupart des Windows 10, sinon l'installateur le télécharge). Même interface et mêmes nouveautés que la version mobile. F11 bascule le plein écran (utile pendant l'écran de veille diaporama assombri : la barre de titre Windows est masquée), F11 ou Échap pour revenir en fenêtré. Les images de fond portrait s'affichent entières avec le flou latéral par défaut, sans rien à installer.

L'installateur Windows n'est pas signé : si Windows SmartScreen affiche un avertissement, cliquez sur Informations complémentaires puis Exécuter quand même. Vérifiez le SHA-256 dans ``checksums-windows.txt`` en cas de doute.

### Informations techniques

- Nom : $label
- Version : $versionName
- VersionCode : $versionCode
- ApplicationId : ``$applicationId``
- ABI : $abiText
- Android minimum : $minAndroid (API $minSdk)
- Android cible : API $targetSdk
- Taille : $sizeMb Mio
- Publicité : aucune
- Compte : aucun
- Tracking : aucun
- Fonctionnement : hors ligne, aucune permission Internet

### SHA-256 de l'APK

``$hash``

### Empreinte SHA-256 du certificat de signature

``$certSha256``
"@

$notes | Set-Content -LiteralPath (Join-Path $OutputDir 'release-notes.md') -Encoding UTF8

Write-Host "[OK] APK : $($file.Name)"
Write-Host "[OK] Taille : $sizeMb Mio"
Write-Host "[OK] SHA-256 : $hash"
Write-Host "[OK] Certificat SHA-256 : $certSha256"
Write-Host "[OK] Métadonnées : $(Join-Path $OutputDir 'metadata.json')"
Write-Host "[OK] Checksum : $(Join-Path $OutputDir 'checksums.txt')"
Write-Host "[OK] Notes : $(Join-Path $OutputDir 'release-notes.md')"
