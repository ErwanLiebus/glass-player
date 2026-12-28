# Publier Glass Player sur GitHub — mode d'emploi complet

Ce document décrit la publication de l'APK Android signé sur GitHub Releases, sans Google Play, sans publicité et sans compte utilisateur dans l'application.

## Vue d'ensemble

Il y a deux choses différentes sur GitHub :

1. **Le dépôt** : code source, README, captures, documentation et historique Git.
2. **Les Releases** : une page par version, avec l'APK téléchargeable, `checksums.txt`, `metadata.json` et les notes de version.

L'APK ne doit pas être commité dans le dépôt. Il doit être joint à une Release.

La clé `release.jks` et `key.properties` ne doivent jamais aller sur GitHub.

## 1. Choisir les informations définitives

Dans `release.json` :

```json
{
  "name": "Glass Player",
  "applicationId": "com.glassplayer.app",
  "versionName": "1.0.0",
  "versionCode": 10000,
  "minSdk": 24,
  "abi": "universal",
  "offline": true,
  "ads": false,
  "tracking": false
}
```

Points critiques :

- `applicationId` ne doit plus changer après la première publication. Sinon Android voit une autre application et les mises à jour ne s'installent pas par-dessus.
- `versionName` est la version visible : `1.0.0`, `1.0.1`, `1.1.0`…
- `versionCode` est un entier qui doit augmenter à chaque APK publié, même pour une petite correction.
- `minSdk` est la version Android minimale. API 24 correspond à Android 7.0. Les métadonnées finales sont relues depuis l'APK construit.
- `universal` signifie un seul APK pour tous les téléphones compatibles, au lieu d'un fichier par ABI.

Synchroniser aussi :

- `package.json` → `version`
- `src-tauri/tauri.conf.json` → `version`
- `src-tauri/Cargo.toml` → `version`
- `www/sw.js` → nom du cache, à augmenter quand l'interface PWA change

Puis lancer :

```powershell
npm run check
```

## 2. Licence choisie : GPL-3.0

Glass Player est distribué sous **GNU General Public License v3.0 ou ultérieure** (`GPL-3.0-or-later`).

Le fichier `LICENSE` à la racine contient le texte officiel complet. Les versions modifiées distribuées doivent respecter la GPL, notamment fournir le code source correspondant sous la même licence.

Ne pas retirer le fichier `LICENSE` du dépôt public.

## 3. Créer la clé de signature release

À faire une seule fois.

Depuis le dossier du projet décompressé :

```powershell
.\tools\create-release-key.bat
```

Par défaut, le script crée :

```text
C:\Users\<utilisateur>\Documents\Glass-Player-Private\release.jks
C:\Users\<utilisateur>\Documents\Glass-Player-Private\key.properties
```

Il utilise RSA 4096 bits et une validité de 10 000 jours. L'alias par défaut est `glass-player`.

Règles absolues :

- Ne jamais mettre `release.jks` sur GitHub.
- Ne jamais envoyer la clé ou les mots de passe par WhatsApp, e-mail ou messagerie.
- Ne jamais écrire les mots de passe dans le code, le README ou les notes de version.
- Sauvegarder la clé, `key.properties` et les mots de passe dans au moins deux endroits chiffrés différents.
- Tester que les sauvegardes sont lisibles.

Si la clé est perdue, il sera impossible de publier une mise à jour installable par-dessus les versions déjà installées. Les utilisateurs devront désinstaller l'ancienne application, perdre ses données locales, puis installer la nouvelle.

Si la clé est volée avec son mot de passe, quelqu'un pourra signer de fausses mises à jour acceptées par Android comme venant de Glass Player.

La première version release ne s'installera pas par-dessus l'APK debug actuel, car la signature debug et la signature release sont différentes. Il faudra désinstaller la version debug une fois, puis installer la première release. Ensuite, toutes les mises à jour signées avec la même clé s'installeront par-dessus.

## 4. Tester avant de construire la release

Tester au minimum :

- installation propre ;
- premier choix d'un dossier musique ;
- choix d'un dossier photos ;
- lecture, pause, suivant, précédent ;
- fondu enchaîné ;
- lecture écran éteint ;
- notification et écran de verrouillage ;
- sélection multiple ;
- playlists ;
- luminosité automatique au pourcentage choisi (tester 1 % et 30 %) ;
- tri et recherche dans Parcourir (A → Z, Z → A, récents, anciens) ;
- écran de veille diaporama et réveil au toucher ;
- rotation portrait/paysage ;
- redémarrage de l'application ;
- mise à jour depuis la version release précédente, dès qu'elle existe.

Vérifier aussi qu'aucune donnée personnelle ne se trouve dans le dépôt : chemins privés, captures avec noms de fichiers personnels, journaux, mots de passe, keystore, APK de test.

## 5. Construire l'APK release signé

Placer dans le même dossier :

```text
Glass-Player Install\
├─ build-apk.bat
└─ glass-player.zip
```

Puis lancer :

```powershell
.\build-apk.bat release
```

Le script :

1. vérifie Node, npm, Java et le SDK Android ;
2. reconstruit le projet dans `C:\Projets\glass-player` ;
3. installe les dépendances avec `npm ci` si `package-lock.json` existe ;
4. génère les icônes ;
5. crée le projet Android Capacitor ;
6. installe le code natif Glass Player ;
7. retire la permission Internet du manifeste ;
8. lance `npm run check` ;
9. injecte version, versionCode, minSdk et signature release ;
10. compile avec Gradle `assembleRelease` ;
11. vérifie l'APK avec `apksigner` ;
12. lit les métadonnées avec `aapt2` ;
13. calcule le SHA-256 ;
14. génère les fichiers de publication.

Résultat attendu :

```text
Glass-Player Install\
└─ release-output\
   └─ v1.0.0\
      ├─ Glass-Player-v1.0.0-universal.apk
      ├─ checksums.txt
      ├─ metadata.json
      └─ release-notes.md
```

Une copie de l'APK est aussi placée à côté de `build-apk.bat` et dans Documents.

Le journal complet est écrit dans :

```text
Documents\glass-player-build.log
```

Ne jamais publier ce journal sans le relire : il contient des chemins locaux. Il ne doit pas contenir les mots de passe de signature.

## 6. Vérifier les métadonnées générées

Ouvrir `metadata.json` et contrôler :

- `name`
- `applicationId`
- `versionName`
- `versionCode`
- `abi`
- `minSdk`
- `minAndroid`
- `targetSdk`
- `fileName`
- `sizeBytes`
- `sha256`
- `signingCertificateSha256`

Ouvrir `checksums.txt` : il doit contenir une ligne du type :

```text
a1b2c3d4...  Glass-Player-v1.0.0-universal.apk
```

Le SHA-256 de l'APK change à chaque build différent. L'empreinte du certificat de signature, elle, doit rester identique à chaque version si la même clé est utilisée.

Compléter `release-notes.md`, surtout la partie « Nouveautés », avant de la coller dans GitHub.

## 7. Créer le dépôt GitHub

Sur GitHub :

1. Cliquer sur **New repository**.
2. Choisir un nom, par exemple `glass-player`.
3. Écrire une description courte : « Lecteur multimédia local hors ligne, sans publicité ni suivi ».
4. Choisir **Public** seulement quand le code, la licence et les captures sont prêts.
5. Ne pas demander à GitHub de créer un README, un `.gitignore` ou une licence si ces fichiers existent déjà localement, pour éviter les conflits.

Dans le dossier du projet décompressé, pas dans `C:\Projets\glass-player` reconstruit par le script :

```powershell
git init
git add .
git status
```

Relire attentivement `git status`. Il ne doit contenir ni :

- `release.jks`
- `key.properties`
- `.env`
- `node_modules/`
- `android/`
- APK/AAB
- journaux
- fichiers personnels

Puis :

```powershell
git commit -m "Première version publique de Glass Player"
git branch -M main
git remote add origin https://github.com/<pseudo>/glass-player.git
git push -u origin main
```

Remplacer `<pseudo>` par le vrai nom d'utilisateur GitHub.

## 8. Publier la première Release GitHub

Sur la page du dépôt :

1. Cliquer sur **Releases**.
2. Cliquer sur **Draft a new release**.
3. Dans **Choose a tag**, créer `v1.0.0`.
4. Titre : `Glass Player v1.0.0`.
5. Coller le contenu de `release-notes.md`.
6. Joindre ces fichiers :
   - `Glass-Player-v1.0.0-universal.apk`
   - `checksums.txt`
   - `metadata.json`
7. Relire la page.
8. Cliquer sur **Publish release**.

Ne pas joindre `release.jks`, `key.properties`, le journal de build ou le zip complet du projet si le code est déjà dans le dépôt. GitHub fournit automatiquement les archives du code source du tag.

Avec GitHub CLI, l'équivalent est :

```powershell
gh release create v1.0.0 `
  ".\release-output\v1.0.0\Glass-Player-v1.0.0-universal.apk" `
  ".\release-output\v1.0.0\checksums.txt" `
  ".\release-output\v1.0.0\metadata.json" `
  --title "Glass Player v1.0.0" `
  --notes-file ".\release-output\v1.0.0\release-notes.md"
```

## 9. Tester le téléchargement public

Après publication :

1. Ouvrir la Release dans un navigateur sans être connecté à GitHub.
2. Télécharger l'APK.
3. Vérifier son SHA-256 sous PowerShell :

```powershell
Get-FileHash .\Glass-Player-v1.0.0-universal.apk -Algorithm SHA256
```

4. Comparer avec `checksums.txt`.
5. Installer l'APK sur le téléphone.
6. Vérifier le nom, l'icône, la version et les permissions.
7. Vérifier qu'Android ne liste pas de permission Internet pour Glass Player.

Android ou Play Protect peut avertir qu'une application installée hors Google Play vient d'une source inconnue. C'est normal pour une distribution GitHub, mais il faut expliquer aux utilisateurs de ne télécharger l'APK que depuis le dépôt officiel et de vérifier le checksum en cas de doute.

## 10. Publier une mise à jour

Pour chaque nouvelle version :

1. Modifier le code.
2. Augmenter `versionName` et `versionCode` dans `release.json`.
3. Synchroniser les autres fichiers de version.
4. Mettre à jour `CHANGELOG.md`.
5. Lancer `npm run check`.
6. Tester l'APK debug.
7. Lancer `build-apk.bat release` avec la même clé.
8. Tester l'installation par-dessus la version précédente.
9. Vérifier `metadata.json`, `checksums.txt` et l'empreinte du certificat.
10. Committer et pousser le code.
11. Créer un nouveau tag, par exemple `v1.0.1`.
12. Créer une nouvelle Release GitHub avec le nouvel APK et ses fichiers de métadonnées.

Ne jamais réutiliser le même `versionCode` pour un APK différent publié publiquement.

## 10bis. Version Windows (Tauri) dans la même Release

La version PC se publie dans la **même Release** que l'APK de la même version (même tag, fichiers joints supplémentaires), pas dans une Release séparée : un seul numéro de version, une seule page à partager.

Prérequis sur le PC de build : Node.js 22 ou plus, Rust avec la cible `x86_64-pc-windows-msvc`, outils de génération Visual Studio C++.

```powershell
winget install --id Rustlang.Rustup -e
rustup target add x86_64-pc-windows-msvc
```

Placer dans le même dossier `glass-player.zip` et `build-windows.bat`, puis lancer :

```powershell
.\build-windows.bat
```

Le script reconstruit le projet dans `C:\Projets\glass-player`, lance `npm run check`, compile Tauri en release et produit dans `release-output\vX.Y.Z\` :

- `Glass-Player-vX.Y.Z-windows-x64-setup.exe` : installateur NSIS (utilisateur courant, sans administrateur) ;
- `Glass-Player-vX.Y.Z-windows-x64-portable.exe` : exe portable sans installation ;
- `checksums-windows.txt` : SHA-256 des deux exe (fichier séparé, pour ne pas toucher au `checksums.txt` Android déjà publié) ;
- `metadata-windows.json` ;
- `release-notes-windows.md` : paragraphe « Installation Windows » à ajouter dans la description de la Release existante.

Journal complet dans `Documents\glass-player-windows-build.log`.

Ensuite, sur GitHub : ouvrir la Release de la version, cliquer sur le crayon d'édition, joindre les deux exe et `checksums-windows.txt`, ajouter le paragraphe de `release-notes-windows.md` dans la description, puis **Update release**.

L'installateur Windows n'est pas signé : SmartScreen affichera un avertissement chez les utilisateurs (« Informations complémentaires » → « Exécuter quand même »). C'est expliqué dans la description. WebView2 est requis : présent sur Windows 11 et la plupart des Windows 10, sinon l'installateur le télécharge.

Tester avant publication : installation propre, premier choix des dossiers musique/photos, lecture, paroles synchronisées, écran de veille, désinstallation.

## 11. Mises à jour automatiques sans Google Play

Les utilisateurs peuvent installer chaque nouvel APK manuellement par-dessus l'ancien.

Ils peuvent aussi utiliser **Obtainium** pour suivre les Releases GitHub de Glass Player et être prévenus des nouvelles versions. Pour que cela fonctionne bien, garder des tags propres (`v1.0.0`, `v1.0.1`…) et un APK universel joint à chaque Release.

## 12. GitHub Actions

Le dépôt contient un workflow de contrôle qui lance `npm run check`. Il ne construit pas l'APK release et ne contient aucun secret.

Construire l'APK release localement est recommandé : la clé reste sur l'ordinateur de l'auteur. Mettre le keystore dans les secrets GitHub Actions est possible, mais cela ajoute un risque et n'est pas nécessaire pour publier sur GitHub Releases.

## 13. Liste de contrôle finale

Avant de cliquer sur **Publish release** :

- [ ] Licence choisie et fichier `LICENSE` présent
- [ ] Aucun secret dans le dépôt
- [ ] `npm run check` réussi
- [ ] APK release signé avec `release.jks`
- [ ] Installation propre testée
- [ ] Mise à jour depuis la version précédente testée, si elle existe
- [ ] Luminosité automatique et écran de veille testés
- [ ] Aucune permission Internet dans l'APK
- [ ] `metadata.json` relu
- [ ] `checksums.txt` relu
- [ ] Notes de version complétées
- [ ] Tag correspondant à la version
- [ ] APK, checksum et métadonnées joints à la Release
- [ ] Téléchargement public et SHA-256 vérifiés après publication
