// Installe le code natif Android dans le projet généré par « cap add android » et complète le manifeste.
// Usage : npm run android:native   (idempotent : peut être relancé sans risque)
import { copyFileSync, existsSync, mkdirSync, readdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const nativeDir = join(root, 'native', 'android');
const pkgDir = join(root, 'android', 'app', 'src', 'main', 'java', 'com', 'glassplayer', 'app');
const manifest = join(root, 'android', 'app', 'src', 'main', 'AndroidManifest.xml');

if (!existsSync(manifest)) {
  console.error("Projet Android introuvable : lance d'abord  npx cap add android");
  process.exit(1);
}

mkdirSync(pkgDir, { recursive: true });
for (const file of readdirSync(nativeDir).filter(name => name.endsWith('.java')).sort()) {
  copyFileSync(join(nativeDir, file), join(pkgDir, file));
  console.log('copié', file);
}

let xml = readFileSync(manifest, 'utf8');

// Glass Player est hors ligne : retirer les permissions réseau ajoutées par défaut.
xml = xml
  .replace(/\s*<uses-permission[^>]*android:name="android\.permission\.INTERNET"[^>]*\/>/g, '')
  .replace(/\s*<uses-permission[^>]*android:name="android\.permission\.ACCESS_NETWORK_STATE"[^>]*\/>/g, '');

// Permissions : service de lecture, notifications, accès aux fichiers (explorateur).
const perms = [
  ['android.permission.FOREGROUND_SERVICE', ''],
  ['android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK', ''],
  ['android.permission.POST_NOTIFICATIONS', ''],
  ['android.permission.WAKE_LOCK', ''],
  ['android.permission.MANAGE_EXTERNAL_STORAGE', ''],
  ['android.permission.READ_EXTERNAL_STORAGE', ' android:maxSdkVersion="32"']
];
const missing = perms
  .filter(([permission]) => !xml.includes(`"${permission}"`))
  .map(([permission, extra]) => `    <uses-permission android:name="${permission}"${extra} />\n`)
  .join('');
if (missing) xml = xml.replace('</manifest>', missing + '</manifest>');

// Service de lecture au premier plan, non exporté.
if (!xml.includes('MediaPlaybackService')) {
  xml = xml.replace(
    '</application>',
    '        <service android:name=".MediaPlaybackService" android:exported="false" android:foregroundServiceType="mediaPlayback" />\n    </application>'
  );
}

// Stockage hérité pour les anciennes versions Android encore prises en charge.
if (!xml.includes('requestLegacyExternalStorage')) {
  xml = xml.replace('<application', '<application android:requestLegacyExternalStorage="true"');
}

// Pas de sauvegarde cloud des réglages/playlists : tout reste sur l'appareil.
if (/android:allowBackup="[^"]*"/.test(xml)) {
  xml = xml.replace(/android:allowBackup="[^"]*"/, 'android:allowBackup="false"');
} else {
  xml = xml.replace('<application', '<application android:allowBackup="false"');
}

writeFileSync(manifest, xml);
console.log('AndroidManifest.xml vérifié / mis à jour (aucune permission Internet)');
console.log('OK. Lance maintenant : npx cap sync android');
