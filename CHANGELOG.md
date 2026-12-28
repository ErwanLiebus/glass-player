# Changelog

## 1.0.1

- Parcourir : tri des fichiers du dossier ouvert (A → Z, Z → A, récents d'abord, anciens d'abord, d'après la date d'ajout), choix mémorisé ; la sélection multiple et l'ajout en playlist suivent l'ordre affiché.
- Parcourir : recherche par nom de fichier dans le dossier ouvert, insensible aux accents ; recherche Titres également insensible aux accents.
- Luminosité automatique : le pourcentage après le délai est réglable de 1 à 100 % (1 % par défaut) au lieu d'être bloqué à 1 %, et le diaporama d'écran de veille conserve ce pourcentage.
- Ergonomie revue : explorateur et réglages avec zones d'appui d'au moins 44 px, boutons espacés et groupés, lignes de l'explorateur à 64 px ; écran principal épuré sur téléphone et sur PC (image de fond dégagée, file d'attente et réglages en panneaux à la demande, barre haute discrète, contrôles de lecture allégés) avec une plaque de verre réglable derrière le titre et les réglages Verre conservés (flou, saturation, opacité, brillance, teinte d'accent, réfraction), barres en verre réactives à ces réglages.
- Fonds animés par défaut (orbes, bulles, aurore, sans photo) : toujours rendus en qualité maximale 2K (résolution native de l'écran, côté long plafonné à 2560 px, détails et fluidité au niveau maximal), quel que soit le preset graphique choisi ; le preset ne contrôle plus que le verre, les reflets, la réfraction et les animations d'interface.
- Paroles synchronisées embarquées : si le fichier musique contient des paroles synchronisées dans ses métadonnées (LRC, par exemple écrites avec Automatag), elles s'affichent automatiquement à la place du titre, dans la plaque de verre, et défilent en suivant la lecture — aucun bouton, et sans paroles synchronisées le titre reste affiché comme avant. Formats lus : MP3 (ID3 USLT/SYLT), FLAC et OGG/Opus (LYRICS/SYNCEDLYRICS), M4A/MP4 (©lyr), WAV (chunk ID3).
- Documentation : avertissement explicite sur le mode graphique « Beau », réservé aux téléphones très puissants (exemple : inutilisable sur Redmi Note 15 Pro 5G).
- Tri Récents/Anciens : date d'ajout calculée comme la plus ancienne des dates de création et de modification du fichier, pour rester juste sous Windows quand un dossier copié en masse donne la même date de création à tous les fichiers.
- Windows (Tauri) : la version PC 1.0.1 embarque la même interface et les mêmes nouveautés que le mobile (interface épurée, plaque de verre et réglages Verre, fonds animés 2K, paroles synchronisées). Publication en installateur NSIS x64 et exe portable joints à la même Release GitHub, avec `checksums-windows.txt` ; build reproductible avec `build-windows.bat` (très verbeux, journal dans Documents).
- Windows : le voile d'assombrissement de la luminosité automatique reste appliqué pendant l'écran de veille diaporama, au pourcentage réglé, au lieu de revenir à pleine luminosité.
- Fond photo : nouveau réglage **Réglages → Fond → Remplissage du fond** (**Recadrer** / **Flou latéral**). En flou latéral, une image dont le format ne remplit pas l'écran (par exemple portrait 9:16 sur PC 16:9) s'affiche entière, nette et centrée, sans recadrage ni déformation, et les côtés vides sont remplis par la même image zoomée, floutée et assombrie, façon TikTok. Actif par défaut sur PC, recadrage par défaut sur téléphone ; s'applique au fond principal et au diaporama d'écran de veille, aucun script ni dépendance à installer.
- Windows : **F11** bascule le plein écran (permission Tauri limitée à `core:window:allow-set-fullscreen`), y compris pendant l'écran de veille diaporama sans le réveiller ; la barre de titre Windows à pleine luminosité est masquée et le voile couvre tout l'écran. F11 ou Échap (panneaux fermés d'abord) pour revenir en fenêtré. Jamais forcé automatiquement.

## 1.0.0 — première version publique envisagée

- Lecteur local audio, vidéo et diaporama photo.
- Interface Liquid Glass, modes graphiques Auto, Éco, Perfs et Beau.
- Android : bibliothèque Parcourir / Titres / Playlists, sélection multiple, notification média.
- Luminosité automatique native à 1 % après un délai réglable.
- Écran de veille diaporama après un second délai réglable : interface masquée, écran maintenu allumé, réveil au toucher.
- Fonctionnement hors ligne, sans publicité ni suivi.
- Publication prévue en APK signé sur GitHub Releases.
