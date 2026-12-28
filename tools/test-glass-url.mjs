// Vérifie le contrat d'URL du protocole glass sur Windows :
// convertFileSrc produit http://glass.localhost/<chemin encodé>, et la CSP
// doit autoriser cette origine, sinon WebView2 bloque images et audio.
import { readFileSync } from 'node:fs';
import assert from 'node:assert';

const conf = JSON.parse(readFileSync(new URL('../src-tauri/tauri.conf.json', import.meta.url), 'utf8'));
const csp = conf.app.security.csp;
for (const directive of ['img-src', 'media-src', 'connect-src']) {
  const part = csp.split(';').map(s => s.trim()).find(s => s.startsWith(directive));
  assert(part && part.includes('http://glass.localhost'), directive + ' doit autoriser http://glass.localhost');
}

// Chemin Windows avec espaces, accents et préfixe verbatim \\?\ (canonicalize)
for (const path of [
  'C:\\Users\\Shadow\\Musique\\été à la plage.mp3',
  '\\\\?\\C:\\Users\\Shadow\\Images\\fond écran (1).jpg',
]) {
  const url = 'http://glass.localhost/' + encodeURIComponent(path);
  const decoded = decodeURIComponent(new URL(url).pathname.slice(1));
  assert.strictEqual(decoded, path, 'aller-retour URL glass : ' + path);
}
console.log('test-glass-url OK');
