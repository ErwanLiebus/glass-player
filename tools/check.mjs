// Contrôles rapides avant commit / release : JSON, syntaxe JS, cohérence des versions,
// absence de secrets évidents et présence des fichiers indispensables.
// Usage : npm run check
import { existsSync, readFileSync, readdirSync, statSync } from 'node:fs';
import { dirname, join, relative } from 'node:path';
import { fileURLToPath } from 'node:url';
import vm from 'node:vm';
import { spawnSync } from 'node:child_process';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const errors = [];
const warnings = [];
const read = path => readFileSync(join(root, path), 'utf8');
const json = path => {
  try { return JSON.parse(read(path)); }
  catch (error) { errors.push(`${path} : JSON invalide (${error.message})`); return {}; }
};

const pkg = json('package.json');
const release = json('release.json');
const capacitor = json('capacitor.config.json');
const tauri = json('src-tauri/tauri.conf.json');
json('www/manifest.json');
json('src-tauri/capabilities/default.json');

for (const path of [
  'www/index.html', 'www/sw.js', 'www/manifest.json', 'native/android/MainActivity.java',
  'native/android/NativeBridge.java', 'native/android/ScreenControl.java',
  'src-tauri/src/main.rs', 'build-apk.bat', 'build-windows.bat', 'README.md', 'PRIVACY.md', 'CHANGELOG.md'
]) {
  if (!existsSync(join(root, path))) errors.push(`Fichier manquant : ${path}`);
}

if (pkg.version !== release.versionName) errors.push(`Version package.json (${pkg.version}) != release.json (${release.versionName})`);
if (tauri.version !== release.versionName) errors.push(`Version Tauri (${tauri.version}) != release.json (${release.versionName})`);
if (capacitor.appId !== release.applicationId) errors.push(`applicationId Capacitor (${capacitor.appId}) != release.json (${release.applicationId})`);
if (tauri.identifier !== release.applicationId) errors.push(`Identifiant Tauri (${tauri.identifier}) != release.json (${release.applicationId})`);
if (!Number.isInteger(release.versionCode) || release.versionCode <= 0) errors.push('release.json : versionCode doit être un entier positif');
if (!Number.isInteger(release.minSdk) || release.minSdk < 21) errors.push('release.json : minSdk invalide');

function checkScript(name, code) {
  try { new vm.Script(code, { filename: name }); }
  catch (error) { errors.push(`${name} : syntaxe JS invalide (${error.message})`); }
}
const html = read('www/index.html');
const scripts = [...html.matchAll(/<script>([\s\S]*?)<\/script>/g)].map(match => match[1]);
if (!scripts.length) errors.push('www/index.html : aucun script trouvé');
scripts.forEach((code, index) => checkScript(`www/index.html script ${index + 1}`, code));
// Tauri injecte un nonce dans style-src : 'unsafe-inline' est alors ignoré et les
// attributs style inline générés en JS sont bloqués sous Windows (lignes superposées).
// Les positions des listes virtuelles doivent passer par CSSOM (el.style.top).
if (/style="top:\$\{/.test(html)) errors.push('www/index.html : top en attribut style inline (bloqué par la CSP Tauri), utiliser el.style.top');
for (const path of ['www/sw.js', 'tools/android-native.mjs', 'tools/android-release.mjs', 'tools/make-icons.mjs', 'tools/check.mjs']) {
  if (!existsSync(join(root, path))) continue;
  const result = spawnSync(process.execPath, ['--check', join(root, path)], { encoding: 'utf8' });
  if (result.status !== 0) errors.push(`${path} : syntaxe JS invalide (${(result.stderr || '').trim()})`);
}

function walk(dir) {
  for (const name of readdirSync(dir)) {
    if (['node_modules', 'android', 'target', '.git'].includes(name)) continue;
    const path = join(dir, name);
    const stat = statSync(path);
    if (stat.isDirectory()) walk(path);
    else {
      const rel = relative(root, path).replaceAll('\\', '/');
      if (/\.(jks|keystore|apk|aab)$/i.test(name)) errors.push(`Fichier à ne jamais committer : ${rel}`);
      if (/\.(html|js|mjs|java|rs|json|md|bat|toml|xml|svg)$/i.test(name) && stat.size < 2_000_000) {
        const text = readFileSync(path, 'utf8');
        if (/-----BEGIN (RSA |EC |OPENSSH )?PRIVATE KEY-----/.test(text)) errors.push(`Clé privée détectée : ${rel}`);
        if (/(storePassword|keyPassword)\s*[:=]\s*['"][^'"]+['"]/.test(text)) errors.push(`Mot de passe en dur détecté : ${rel}`);
      }
    }
  }
}
walk(root);

if (!existsSync(join(root, 'package-lock.json'))) warnings.push('package-lock.json absent : lance npm install une fois et committe le lockfile');
if (!existsSync(join(root, 'src-tauri/Cargo.lock'))) warnings.push('src-tauri/Cargo.lock absent : lance cargo generate-lockfile et committe-le');
if (!existsSync(join(root, 'LICENSE'))) warnings.push('LICENSE absent : choisis une licence avant de rendre le dépôt public');

for (const warning of warnings) console.warn('[AVERTISSEMENT]', warning);
if (errors.length) {
  for (const error of errors) console.error('[ERREUR]', error);
  process.exit(1);
}
console.log(`[OK] Contrôles Glass Player ${release.versionName} (${release.versionCode}) réussis.`);
