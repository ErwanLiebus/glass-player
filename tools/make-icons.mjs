// Génère toutes les icônes PNG/ICO à partir des SVG, quel que soit le dossier courant.
// Usage : npm run icons
import sharp from 'sharp';
import { existsSync, mkdirSync, readFileSync, statSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const path = (...parts) => join(root, ...parts);

for (const dir of ['www/icons', 'assets', 'src-tauri/icons']) {
  mkdirSync(path(dir), { recursive: true });
}

async function png(svgFile, size, out) {
  await sharp(readFileSync(path(svgFile)), { density: 384 })
    .resize(size, size)
    .png()
    .toFile(path(out));
  if (!existsSync(path(out)) || statSync(path(out)).size === 0) {
    throw new Error(`Icône non générée : ${out}`);
  }
  console.log('généré', out);
}

// ICO Windows contenant des PNG 16/32/48/64/128/256.
async function ico(svgFile, out) {
  const sizes = [16, 32, 48, 64, 128, 256];
  const images = [];
  for (const size of sizes) {
    images.push(await sharp(readFileSync(path(svgFile)), { density: 384 })
      .resize(size, size)
      .png()
      .toBuffer());
  }
  const header = Buffer.alloc(6 + sizes.length * 16);
  header.writeUInt16LE(0, 0);
  header.writeUInt16LE(1, 2);
  header.writeUInt16LE(sizes.length, 4);
  let offset = header.length;
  sizes.forEach((size, index) => {
    const entry = 6 + index * 16;
    header[entry] = size === 256 ? 0 : size;
    header[entry + 1] = size === 256 ? 0 : size;
    header[entry + 2] = 0;
    header[entry + 3] = 0;
    header.writeUInt16LE(1, entry + 4);
    header.writeUInt16LE(32, entry + 6);
    header.writeUInt32LE(images[index].length, entry + 8);
    header.writeUInt32LE(offset, entry + 12);
    offset += images[index].length;
  });
  writeFileSync(path(out), Buffer.concat([header, ...images]));
  console.log('généré', out);
}

await png('www/icons/icon.svg', 192, 'www/icons/icon-192.png');
await png('www/icons/icon.svg', 512, 'www/icons/icon-512.png');
await png('www/icons/icon-maskable.svg', 512, 'www/icons/icon-maskable-512.png');
await png('www/icons/icon.svg', 1024, 'assets/icon-1024.png');
await png('www/icons/icon.svg', 1024, 'assets/icon-only.png');
await png('tools/icon-fg.svg', 1024, 'assets/icon-foreground.png');
await png('tools/icon-bg.svg', 1024, 'assets/icon-background.png');
await png('www/icons/icon.svg', 32, 'src-tauri/icons/32x32.png');
await png('www/icons/icon.svg', 128, 'src-tauri/icons/128x128.png');
await png('www/icons/icon.svg', 256, 'src-tauri/icons/128x128@2x.png');
await ico('www/icons/icon.svg', 'src-tauri/icons/icon.ico');
console.log('[OK] Icônes PWA, Android et Windows générées.');
