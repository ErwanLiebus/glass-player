// Test du parseur de paroles synchronisées embarquées (section LYRICS de www/index.html).
// Usage : node tools/test-lyrics.mjs
import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import assert from 'node:assert';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const html = readFileSync(join(root, 'www/index.html'), 'utf8');
const begin = html.indexOf('/* LYRICS-BEGIN');
const end = html.indexOf('/* LYRICS-END */');
assert(begin >= 0 && end > begin, 'section LYRICS introuvable');
const code = html.slice(html.indexOf('\n', begin) + 1, end);
const { parseLRC, extractLyrics } = new Function(code + ';return {parseLRC, extractLyrics}')();

const enc = new TextEncoder();
const cat = (...parts) => {
  const bufs = parts.map(p => typeof p === 'string' ? enc.encode(p) : Uint8Array.from(p));
  const out = new Uint8Array(bufs.reduce((a, b) => a + b.length, 0));
  let o = 0; bufs.forEach(b => { out.set(b, o); o += b.length });
  return out;
};
const u32be = n => [(n >>> 24) & 255, (n >>> 16) & 255, (n >>> 8) & 255, n & 255];
const u32le = n => [n & 255, (n >>> 8) & 255, (n >>> 16) & 255, (n >>> 24) & 255];
const syncsafe = n => [(n >>> 21) & 127, (n >>> 14) & 127, (n >>> 7) & 127, n & 127];

const LRC = '[ti:Ma chanson]\n[ar:Erwan]\n[offset:+500]\n[00:01.00]Première ligne\n' +
  '[00:05.250][00:20.00]Refrain répété\n[00:10.5]Troisième <00:10.80>ligne\n[00:15.00]\n';

// --- parseLRC ---
let lines = parseLRC(LRC);
assert(lines && lines.length === 5, 'LRC : 5 lignes horodatées');
assert(Math.abs(lines[0].t - 1.5) < 1e-9 && lines[0].txt === 'Première ligne', 'LRC : offset appliqué');
assert(lines[1].txt === 'Refrain répété' && lines[4].txt === 'Refrain répété', 'LRC : timestamps multiples');
assert(lines[2].txt === 'Troisième ligne', 'LRC : balises mot à mot retirées');
assert(parseLRC('Paroles sans aucun timestamp\nDeuxième ligne') === null, 'texte seul rejeté');
assert(parseLRC('[00:01.00]Une seule ligne') === null, 'une seule ligne rejetée');

// --- MP3 ID3v2.3 USLT (UTF-8) ---
function id3Frame(id, body) { return cat(id, u32be(body.length), [0, 0], body) }
function id3(frames, ver = 3) {
  const tag = cat(...frames);
  return cat('ID3', [ver, 0, 0], syncsafe(tag.length), tag, [0xFF, 0xFB, 0, 0]);
}
let buf = id3([id3Frame('USLT', cat([3], 'fra', [0], LRC))]);
lines = extractLyrics(buf).lines;
assert(lines && lines.length === 5 && lines[0].txt === 'Première ligne', 'MP3 USLT');

// USLT non synchronisé seul -> rien (le titre reste)
buf = id3([id3Frame('USLT', cat([3], 'fra', [0], 'Juste du texte\nsans timestamps'))]);
assert(extractLyrics(buf) === null, 'MP3 USLT non synchronisé rejeté');

// --- MP3 ID3v2.4 SYLT ---
const syltBody = cat([3], 'fra', [2, 1], [0],
  'Un', [0], u32be(1000), 'Deux', [0], u32be(2500), 'Trois', [0], u32be(4000));
const syltFrame = cat('SYLT', syncsafe(syltBody.length), [0, 0], syltBody);
buf = id3([syltFrame], 4);
lines = extractLyrics(buf).lines;
assert(lines && lines.length === 3 && lines[1].t === 2.5 && lines[1].txt === 'Deux', 'MP3 SYLT');

// --- FLAC commentaire Vorbis LYRICS ---
function vorbisComment(entries) {
  const parts = [u32le(6), 'vendor', u32le(entries.length)];
  for (const e of entries) parts.push(u32le(enc.encode(e).length), e);
  return cat(...parts);
}
const vc = vorbisComment(['TITLE=Test', 'LYRICS=' + LRC]);
buf = cat('fLaC', [0x84, (vc.length >>> 16) & 255, (vc.length >>> 8) & 255, vc.length & 255], vc);
lines = extractLyrics(buf).lines;
assert(lines && lines.length === 5, 'FLAC LYRICS');

// FLAC tronqué -> demande la suite
assert(extractLyrics(buf.subarray(0, 20)).need > 20, 'FLAC tronqué : need');

// --- OGG OpusTags ---
function oggPage(payload, serial = 1) {
  const segs = [];
  let left = payload.length;
  while (left >= 255) { segs.push(255); left -= 255 }
  segs.push(left);
  return cat('OggS', [0, 2], [0, 0, 0, 0, 0, 0, 0, 0], u32le(serial), u32le(0), [0, 0, 0, 0],
    [segs.length], segs, payload);
}
buf = cat(oggPage(cat('OpusHead', new Uint8Array(11))),
  oggPage(cat('OpusTags', vorbisComment(['SYNCEDLYRICS=' + LRC]))));
lines = extractLyrics(buf).lines;
assert(lines && lines.length === 5, 'OGG/Opus SYNCEDLYRICS');

// --- MP4/M4A ©lyr ---
function atom(type, body) { return cat(u32be(8 + body.length), type, body) }
const lyrAtom = atom([0xA9,0x6C,0x79,0x72], atom('data', cat(u32be(1), u32be(0), LRC)));
buf = cat(atom('ftyp', 'M4A '),
  atom('moov', atom('udta', atom('meta', cat([0, 0, 0, 0], atom('ilst', lyrAtom))))));
lines = extractLyrics(buf).lines;
assert(lines && lines.length === 5, 'MP4 ©lyr');

// MP4 moov en fin de fichier : tête sans moov -> tail, puis queue parsée
const head = cat(atom('ftyp', 'M4A '), atom('mdat', new Uint8Array(64)));
assert(extractLyrics(head).tail === true, 'MP4 sans moov en tête : tail');
lines = extractLyrics(cat(new Uint8Array(32), buf.subarray(12)), true).lines;
assert(lines && lines.length === 5, 'MP4 moov dans la queue');

// --- WAV chunk id3 ---
const id3tag = id3([id3Frame('USLT', cat([3], 'fra', [0], LRC))]);
const wavBody = cat('WAVE', 'fmt ', u32le(4), [1, 0, 2, 0],
  'id3 ', u32le(id3tag.length), id3tag, id3tag.length & 1 ? [0] : []);
buf = cat('RIFF', u32le(wavBody.length), wavBody);
lines = extractLyrics(buf).lines;
assert(lines && lines.length === 5, 'WAV id3 USLT');

// --- Rien du tout ---
assert(extractLyrics(cat('RIFF', u32le(4), 'WAVE')) === null, 'WAV sans paroles');
assert(extractLyrics(new Uint8Array(64)) === null, 'buffer vide');

console.log('test-lyrics : OK (LRC, MP3 USLT/SYLT, FLAC, OGG/Opus, MP4 ©lyr, WAV)');
