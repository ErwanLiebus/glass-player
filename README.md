# Glass Player

Lecteur multimédia local au style **Liquid Glass** pour Android, Windows et navigateur.

Glass Player lit vos fichiers audio, vidéo et photos directement depuis vos dossiers. Il fonctionne **hors ligne**, sans compte, sans publicité et sans suivi. Les fichiers ne sont ni copiés dans l'application ni envoyés vers un serveur.

## Fonctionnalités

- Lecture audio et vidéo locale
- File d'attente, playlists, recherche et sélection multiple
- Bibliothèque Android **Parcourir / Titres / Playlists**
- Diaporama photo en fond avec fondu et mouvement léger ; remplissage du fond réglable (**Réglages → Fond → Remplissage du fond**) : **Recadrer** remplit l'écran en coupant les bords, **Flou latéral** affiche l'image entière et nette au centre (par exemple une image portrait 9:16 sur un écran PC 16:9) avec les côtés remplis par la même image zoomée et floutée, façon TikTok. Flou latéral par défaut sur PC, recadrage par défaut sur téléphone
- Interface en verre dépoli, modes graphiques **Auto / Éco / Perfs / Beau** (voir l'avertissement ci-dessous)
- Dans **Parcourir** : tri des fichiers **A → Z / Z → A / récents d'abord / anciens d'abord** et recherche par nom de fichier dans le dossier ouvert
- Fondu enchaîné, vitesse de lecture, graves/aigus et minuterie d'arrêt
- Paroles synchronisées embarquées : si le fichier musique contient des paroles synchronisées dans ses métadonnées (LRC, par exemple écrites avec Automatag), elles s'affichent automatiquement à la place du titre, dans la plaque de verre, et défilent en suivant la lecture — aucun bouton, et sans paroles synchronisées le titre reste affiché comme avant.
- Notification média Android et contrôles sur l'écran de verrouillage
- Luminosité automatique native après un délai réglable, au pourcentage choisi (**1 %** par défaut, réglable de 1 à 100 %, par exemple 20 % ou 30 %)
- Écran de veille diaporama après un second délai réglable : textes et interface masqués, écran maintenu allumé, réveil au toucher
- Aucune permission Internet dans l'APK Android

## ⚠️ Avertissement : mode graphique « Beau »

> **⚠️ Mode graphique « Beau » : téléphones très puissants uniquement.**
> Le preset **Beau** (Réglages → Système → Mode graphique) pousse les effets de verre, reflets et animations au maximum. Ne l'activez que sur un téléphone **haut de gamme très puissant**. Sur un téléphone milieu de gamme, il provoque de forts ralentissements et des bugs d'affichage : par exemple, sur un **Redmi Note 15 Pro 5G**, le mode Beau rame beaucoup et n'est pas utilisable au quotidien. Sur ce type d'appareil, laissez le mode sur **Auto** (recommandé), **Éco** ou **Perfs**.

## Quelle version choisir ?

La **v1.0.0 fonctionne parfaitement** : c'est l'interface **verre classique**, complète, avec la file d'attente et tous les boutons affichés en permanence, et l'effet de verre bien présent partout. Elle reçoit quand même les mises à jour de personnalisation : tri et recherche dans Parcourir, boutons espacés dans l'explorateur et pourcentage de luminosité automatique réglable. Seule la nouvelle interface épurée n'y est pas. Si vous préférez cette interface d'origine, téléchargez la **v1.0.0**.

La **v1.0.1** reprend la même base, avec une interface **beaucoup mieux travaillée et plus épurée**, sur téléphone comme sur PC : image de fond dégagée, titre seul sur l'image, file d'attente et réglages en panneaux à la demande et boutons espacés dans l'explorateur. Elle garde une plaque de verre réglable derrière le titre, les barres en verre et tous les réglages Verre (flou, saturation, opacité, brillance, teinte d'accent, réfraction). Elle ajoute aussi le tri et la recherche dans Parcourir et le pourcentage de luminosité automatique réglable. Les fonds animés par défaut (orbes, bulles, aurore, quand aucune photo n'est affichée) sont toujours en qualité maximale 2K, quel que soit le preset graphique choisi. Paroles synchronisées embarquées : si le fichier musique contient des paroles synchronisées dans ses métadonnées (LRC, par exemple écrites avec Automatag), elles s'affichent automatiquement à la place du titre, dans la plaque de verre, et défilent en suivant la lecture — aucun bouton, et sans paroles synchronisées le titre reste affiché comme avant. Si vous préférez l'interface épurée, téléchargez la **v1.0.1**.

## Installer l'APK Android depuis GitHub

1. Ouvrez la page **Releases** du dépôt.
2. Téléchargez le fichier `Glass-Player-vX.Y.Z-universal.apk`.
3. Ouvrez-le sur le téléphone.
4. Si Android le demande, autorisez temporairement l'installation depuis le navigateur ou le gestionnaire de fichiers utilisé.
5. Pour mettre à jour, installez le nouvel APK par-dessus l'ancien, sans désinstaller Glass Player.

Chaque version publie aussi :

- `checksums.txt` : checksum SHA-256 de l'APK ;
- `metadata.json` : nom, version, versionCode, ABI, Android minimum et cible ;
- `release-notes.md` : notes et informations techniques de la version.

L'APK est universel. La version Android minimale exacte est indiquée dans les notes de chaque Release et dans `metadata.json`.

## Installer la version Windows depuis GitHub

La version PC (Tauri) est publiée dans la **même Release** que l'APK Android, avec la même interface et les mêmes nouveautés.

1. Ouvrez la page **Releases** du dépôt.
2. Téléchargez `Glass-Player-vX.Y.Z-windows-x64-setup.exe` et lancez-le (installation pour l'utilisateur courant, sans droits administrateur). Une version portable sans installation, `Glass-Player-vX.Y.Z-windows-x64-portable.exe`, est aussi jointe.
3. Windows 10/11 64 bits. Le moteur **WebView2** est requis : il est déjà présent sur Windows 11 et la plupart des Windows 10 ; sinon, l'installateur le télécharge automatiquement (connexion requise uniquement dans ce cas).
4. L'installateur Windows n'est **pas signé** : si Windows SmartScreen affiche un avertissement, cliquez sur **Informations complémentaires** puis **Exécuter quand même**.
5. En cas de doute, vérifiez le SHA-256 du fichier téléchargé par rapport à `checksums-windows.txt` joint à la Release :

```powershell
Get-FileHash .\Glass-Player-vX.Y.Z-windows-x64-setup.exe -Algorithm SHA256
```

Sur Windows, choisissez vos dossiers musique et photos avec le sélecteur de dossier : seuls les dossiers choisis sont lus, les fichiers ne sont ni copiés ni envoyés. La luminosité automatique y est un voile d'assombrissement dans la fenêtre (la baisse native de luminosité est propre à Android) et l'écran de veille diaporama fonctionne de la même façon. Les images de fond portrait s'affichent entières avec le flou latéral par défaut, sans script ni dépendance à installer. Appuyez sur **F11** pour passer en plein écran (la barre de titre Windows, qui resterait à pleine luminosité pendant le diaporama assombri, est alors masquée) ; **F11** ou **Échap** pour revenir en fenêtré.

## Permissions Android

Glass Player peut demander :

- **Notifications** : contrôles de lecture dans le volet et sur l'écran de verrouillage.
- **Accès aux fichiers** : uniquement pour parcourir les dossiers choisis dans l'explorateur intégré.
- **Service de lecture / wake lock** : continuer la musique écran éteint ou application en arrière-plan.

Il ne demande pas la permission Internet. Voir [PRIVACY.md](PRIVACY.md).

Sur certains téléphones Xiaomi/HyperOS, il peut falloir régler l'économiseur de batterie de Glass Player sur **Aucune restriction** et autoriser le démarrage automatique pour éviter les coupures en arrière-plan.

## Luminosité automatique et écran de veille

Dans **Réglages → Système** :

1. Activez **Luminosité automatique après un délai**.
2. Réglez **Délai avant baisse de luminosité**, par exemple 60 secondes.
3. Réglez **Luminosité après le délai (diaporama inclus)**, par exemple 1 %, 20 % ou 30 %.
4. Activez ou non **Écran de veille diaporama ensuite**.
5. Réglez **Délai après la baisse avant écran de veille**, par exemple 30 secondes.

Après le premier délai, Android baisse la luminosité de la fenêtre Glass Player au pourcentage choisi, sans modifier la luminosité globale du téléphone. Après le second délai, tous les textes, boutons et panneaux disparaissent : il ne reste que le diaporama, qui conserve le même pourcentage de luminosité. L'écran est maintenu allumé et les barres système Android sont masquées. Un toucher réveille l'interface sans actionner de bouton.

## Développement

Prérequis :

- Node.js 22 ou plus
- Android Studio et SDK Android pour l'APK
- Rust + outils de génération Visual Studio C++ pour Windows/Tauri

```powershell
npm ci
npm run icons
npm run check
```

### PWA locale

```powershell
npm run serve
```

Puis ouvrir `http://127.0.0.1:8080`.

### APK debug

Depuis le dossier contenant `glass-player.zip` et `build-apk.bat` :

```powershell
.\build-apk.bat debug
```

Le script reconstruit le projet, génère les icônes, installe le code natif, compile, vérifie la signature et produit les métadonnées et le SHA-256.

### APK release signé pour GitHub

Créer la clé une seule fois, hors du dépôt :

```powershell
.\tools\create-release-key.bat
```

Puis compiler :

```powershell
.\build-apk.bat release
```

Le résultat est placé dans `release-output\vX.Y.Z\` à côté de `build-apk.bat`, avec l'APK, `checksums.txt`, `metadata.json` et `release-notes.md`.

Ne jamais committer ni publier `release.jks`, `key.properties` ou les mots de passe. Sans la même clé, les mises à jour ne pourront pas s'installer par-dessus les versions déjà publiées.

Le mode d'emploi complet est dans [docs/PUBLICATION-GITHUB.md](docs/PUBLICATION-GITHUB.md).

### Windows

Prérequis : Node.js 22 ou plus, Rust (cible `x86_64-pc-windows-msvc`) et les outils de génération Visual Studio C++.

```powershell
winget install --id Rustlang.Rustup -e
rustup target add x86_64-pc-windows-msvc
```

Build de publication, depuis le dossier contenant `glass-player.zip` et `build-windows.bat` :

```powershell
.\build-windows.bat
```

Le script reconstruit le projet dans `C:\Projets\glass-player`, installe les dépendances, lance les contrôles, compile Tauri en release (installateur NSIS) et place dans `release-output\vX.Y.Z\` à côté du script : `Glass-Player-vX.Y.Z-windows-x64-setup.exe`, `Glass-Player-vX.Y.Z-windows-x64-portable.exe`, `checksums-windows.txt`, `metadata-windows.json` et `release-notes-windows.md` (paragraphe à ajouter dans la description de la Release). Journal complet dans `Documents\glass-player-windows-build.log`.

Pour développer :

```powershell
npm run icons
npm run tauri:dev
npm run tauri:build
```

## Structure

```text
glass-player/
├─ www/                  Interface unique PWA / Android / Windows
├─ native/android/       Code Java Android : fichiers, média, luminosité, écran de veille
├─ src-tauri/            Application Windows Tauri
├─ tools/                Icônes, contrôles, signature et métadonnées
├─ docs/                 Publication GitHub
├─ release.json          Nom, applicationId, version, versionCode, Android minimum
├─ build-apk.bat         Reconstruction complète Android debug/release
├─ build-windows.bat     Reconstruction complète Windows Tauri release
└─ package.json
```

## Versions

La source unique des numéros est `release.json`. Avant chaque publication, augmenter `versionName` et `versionCode`, puis synchroniser `package.json`, `src-tauri/tauri.conf.json` et `src-tauri/Cargo.toml`. `npm run check` signale les incohérences principales.

## Licence

Glass Player est distribué sous licence **GNU General Public License v3.0 ou ultérieure** (`GPL-3.0-or-later`). Le texte complet est dans le fichier `LICENSE`.
