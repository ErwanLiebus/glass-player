param(
    [string]$OutputDir = (Join-Path $env:USERPROFILE 'Documents\Glass-Player-Private'),
    [string]$Alias = 'glass-player'
)

$ErrorActionPreference = 'Stop'

function Find-Keytool {
    $candidates = @()
    if ($env:JAVA_HOME) { $candidates += (Join-Path $env:JAVA_HOME 'bin\keytool.exe') }
    $candidates += 'C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe'
    $command = Get-Command keytool.exe -ErrorAction SilentlyContinue
    if ($command) { $candidates += $command.Source }
    foreach ($candidate in $candidates) {
        if ($candidate -and (Test-Path -LiteralPath $candidate)) { return $candidate }
    }
    throw "keytool.exe introuvable. Installe Android Studio ou définis JAVA_HOME."
}

function Secure-To-Plain([Security.SecureString]$Secure) {
    $ptr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($Secure)
    try { return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr) }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr) }
}

$keytool = Find-Keytool
New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null
$keystore = Join-Path $OutputDir 'release.jks'
$properties = Join-Path $OutputDir 'key.properties'

if (Test-Path -LiteralPath $keystore) {
    throw "Refus d'écraser une clé existante : $keystore"
}
if (Test-Path -LiteralPath $properties) {
    throw "Refus d'écraser un fichier existant : $properties"
}

Write-Host ''
Write-Host 'Création de la clé de signature Glass Player'
Write-Host "Dossier privé : $OutputDir"
Write-Host "Alias : $Alias"
Write-Host ''
Write-Host 'keytool va demander les mots de passe et quelques informations.'
Write-Host 'Utilise des mots de passe longs, uniques, en caractères ASCII simples.'
Write-Host 'Ne mets pas cette clé sur GitHub, WhatsApp, e-mail ou dans le dossier du projet.'
Write-Host ''

& $keytool -genkeypair -v `
    -keystore $keystore `
    -alias $Alias `
    -keyalg RSA `
    -keysize 4096 `
    -validity 10000
if ($LASTEXITCODE -ne 0) { throw 'La création du keystore a échoué.' }

Write-Host ''
Write-Host 'Retape maintenant les mêmes mots de passe pour créer key.properties.'
Write-Host 'Ils ne seront pas affichés à l’écran.'
$storeSecure = Read-Host 'Mot de passe du keystore' -AsSecureString
$keySecure = Read-Host 'Mot de passe de la clé (souvent le même)' -AsSecureString
$storePassword = Secure-To-Plain $storeSecure
$keyPassword = Secure-To-Plain $keySecure

try {
    & $keytool -list -keystore $keystore -alias $Alias -storepass $storePassword | Out-Null
    if ($LASTEXITCODE -ne 0) {
        throw 'Le mot de passe du keystore ne correspond pas à la clé créée. Supprime release.jks puis relance ce script.'
    }

    $escapedPath = $keystore.Replace('\', '\\')
    $lines = @(
        "storeFile=$escapedPath",
        "storePassword=$storePassword",
        "keyAlias=$Alias",
        "keyPassword=$keyPassword"
    )
    $lines | Set-Content -LiteralPath $properties -Encoding ASCII

    # Restreindre l'accès Windows au compte courant.
    & icacls.exe $OutputDir /inheritance:r /grant:r "$($env:USERNAME):(OI)(CI)F" | Out-Null
    & icacls.exe $keystore /inheritance:r /grant:r "$($env:USERNAME):F" | Out-Null
    & icacls.exe $properties /inheritance:r /grant:r "$($env:USERNAME):F" | Out-Null

    Write-Host ''
    Write-Host '[OK] Clé créée :'
    Write-Host "  $keystore"
    Write-Host '[OK] Configuration locale créée :'
    Write-Host "  $properties"
    Write-Host ''
    Write-Host 'Empreinte publique du certificat :'
    & $keytool -list -v -keystore $keystore -alias $Alias -storepass $storePassword |
        Select-String -Pattern 'SHA256:|SHA-256|Valide|Valid from'
    Write-Host ''
    Write-Host 'IMPORTANT : sauvegarde release.jks, key.properties et les mots de passe'
    Write-Host 'dans au moins deux endroits chiffrés différents. Sans cette clé, aucune'
    Write-Host 'mise à jour ne pourra s’installer par-dessus les versions déjà publiées.'
    Write-Host ''
    Write-Host 'Ensuite, depuis le dossier Glass-Player Install :'
    Write-Host '  build-apk.bat release'
}
finally {
    $storePassword = $null
    $keyPassword = $null
    [GC]::Collect()
}
