// Prépare le projet Android généré par Capacitor pour un build debug ou release.
// - versionName / versionCode / minSdk viennent de release.json
// - en release, la signature vient de variables d'environnement ou d'un fichier
//   key.properties situé HORS du dépôt (GLASS_PLAYER_KEY_PROPERTIES)
// - aucun mot de passe n'est affiché
// Usage : node tools/android-release.mjs --debug | --release
import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const mode = process.argv.includes('--release') ? 'release' : 'debug';
const release = JSON.parse(readFileSync(join(root, 'release.json'), 'utf8'));
const appGradlePath = join(root, 'android', 'app', 'build.gradle');
const variablesPath = join(root, 'android', 'variables.gradle');
const proguardPath = join(root, 'android', 'app', 'proguard-rules.pro');

for (const path of [appGradlePath, variablesPath]) {
  if (!existsSync(path)) {
    console.error(`Projet Android introuvable : ${path}`);
    console.error("Lance d'abord : npx cap add android");
    process.exit(1);
  }
}

function groovyString(value) {
  return `'${String(value).replaceAll('\\', '\\\\').replaceAll("'", "\\'")}'`;
}

function readKeyProperties() {
  const values = {
    storeFile: process.env.GLASS_PLAYER_KEYSTORE || '',
    storePassword: process.env.GLASS_PLAYER_STORE_PASSWORD || '',
    keyAlias: process.env.GLASS_PLAYER_KEY_ALIAS || '',
    keyPassword: process.env.GLASS_PLAYER_KEY_PASSWORD || ''
  };
  const propertiesPath = process.env.GLASS_PLAYER_KEY_PROPERTIES;
  if (propertiesPath) {
    if (!existsSync(propertiesPath)) {
      console.error(`Fichier de signature introuvable : ${propertiesPath}`);
      process.exit(1);
    }
    for (const line of readFileSync(propertiesPath, 'utf8').split(/\r?\n/)) {
      const match = line.match(/^\s*(storeFile|storePassword|keyAlias|keyPassword)\s*=\s*(.*?)\s*$/);
      if (match && !values[match[1]]) values[match[1]] = match[2];
    }
  }
  return values;
}

// Versions et SDK minimal : une seule source de vérité, release.json.
let variables = readFileSync(variablesPath, 'utf8');
if (/minSdkVersion\s*=\s*\d+/.test(variables)) {
  variables = variables.replace(/minSdkVersion\s*=\s*\d+/, `minSdkVersion = ${release.minSdk}`);
} else {
  variables += `\n    minSdkVersion = ${release.minSdk}\n`;
}
writeFileSync(variablesPath, variables);

let gradle = readFileSync(appGradlePath, 'utf8');
gradle = gradle
  .replace(/applicationId\s+["'][^"']+["']/, `applicationId ${groovyString(release.applicationId)}`)
  .replace(/versionCode\s+\d+/, `versionCode ${release.versionCode}`)
  .replace(/versionName\s+["'][^"']*["']/, `versionName ${groovyString(release.versionName)}`);

// Retire un ancien bloc injecté pour rester idempotent.
gradle = gradle.replace(/\n\s*\/\/ GP_SIGNING_START[\s\S]*?\/\/ GP_SIGNING_END\n/, '\n');

if (mode === 'release') {
  const key = readKeyProperties();
  const missing = Object.entries(key).filter(([, value]) => !value).map(([name]) => name);
  if (missing.length) {
    console.error(`Signature release incomplète, valeurs manquantes : ${missing.join(', ')}`);
    console.error('Utilise GLASS_PLAYER_KEY_PROPERTIES vers un key.properties hors dépôt,');
    console.error('ou les variables GLASS_PLAYER_KEYSTORE / STORE_PASSWORD / KEY_ALIAS / KEY_PASSWORD.');
    process.exit(1);
  }
  const keystore = resolve(key.storeFile);
  if (!existsSync(keystore)) {
    console.error(`Keystore introuvable : ${keystore}`);
    process.exit(1);
  }
  if (keystore.startsWith(root)) {
    console.error('Refus de sécurité : le keystore ne doit pas être dans le dossier du projet.');
    process.exit(1);
  }

  const signing = `
    // GP_SIGNING_START
    // Les secrets sont lus au moment du build, jamais écrits dans ce fichier.
    def gpKeyProps = new Properties()
    def gpKeyFile = System.getenv('GLASS_PLAYER_KEY_PROPERTIES')
    if (gpKeyFile) {
        new File(gpKeyFile).withInputStream { gpKeyProps.load(it) }
    }
    signingConfigs {
        release {
            storeFile file(System.getenv('GLASS_PLAYER_KEYSTORE') ?: gpKeyProps.getProperty('storeFile'))
            storePassword System.getenv('GLASS_PLAYER_STORE_PASSWORD') ?: gpKeyProps.getProperty('storePassword')
            keyAlias System.getenv('GLASS_PLAYER_KEY_ALIAS') ?: gpKeyProps.getProperty('keyAlias')
            keyPassword System.getenv('GLASS_PLAYER_KEY_PASSWORD') ?: gpKeyProps.getProperty('keyPassword')
        }
    }
    // GP_SIGNING_END
`;
  if (!gradle.includes('buildTypes')) {
    console.error('android/app/build.gradle : bloc buildTypes introuvable');
    process.exit(1);
  }
  gradle = gradle.replace(/\n\s*buildTypes\s*\{/, `${signing}\n    buildTypes {`);

  // Active R8 et la signature dans le premier bloc release rencontré.
  gradle = gradle.replace(/minifyEnabled\s+false/, 'minifyEnabled true');
  if (!/shrinkResources\s+true/.test(gradle)) {
    gradle = gradle.replace(/minifyEnabled\s+true/, 'minifyEnabled true\n            shrinkResources true');
  }
  const buildTypesAt = gradle.indexOf('buildTypes');
  const buildTypes = gradle.slice(buildTypesAt);
  if (!/signingConfig\s+signingConfigs\.release/.test(buildTypes)) {
    const patchedBuildTypes = buildTypes.replace(
      /(release\s*\{)/,
      '$1\n            signingConfig signingConfigs.release'
    );
    if (patchedBuildTypes === buildTypes) {
      console.error('android/app/build.gradle : bloc buildTypes.release introuvable');
      process.exit(1);
    }
    gradle = gradle.slice(0, buildTypesAt) + patchedBuildTypes;
  }
}

writeFileSync(appGradlePath, gradle);

// Règles R8 prudentes : pont JavaScript, plugins Capacitor et code natif Glass Player.
const keep = `
# Glass Player : ne pas renommer/supprimer le pont natif ni les plugins.
-keep class com.glassplayer.app.** { *; }
-keep class com.getcapacitor.** { *; }
-keepattributes JavascriptInterface
-keepclassmembers class * {
    @android.webkit.JavascriptInterface <methods>;
}
`;
const existingProguard = existsSync(proguardPath) ? readFileSync(proguardPath, 'utf8') : '';
if (!existingProguard.includes('com.glassplayer.app')) {
  writeFileSync(proguardPath, existingProguard + keep);
}

console.log(`[OK] Android ${mode} préparé : ${release.name} ${release.versionName} (${release.versionCode}), minSdk ${release.minSdk}, ABI ${release.abi}.`);
if (mode === 'release') console.log('[OK] Signature release injectée sans afficher les secrets.');
