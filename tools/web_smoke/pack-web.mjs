// Shrinks what a player downloads. The host sends every file as stored
// (no-store, no-transform: nothing gets compressed on the way), so the two big
// ones are gzipped in place and index.html learns to unpack them.
// Usage: node pack-web.mjs <export-dir>
import {readFile, writeFile} from 'node:fs/promises';
import {join} from 'node:path';
import {pathToFileURL} from 'node:url';
import {gzipSync} from 'node:zlib';

export const PACKED = Object.freeze(['index.wasm', 'index.pck']);

export function inject(html, loader) {
  if (typeof html !== 'string' || typeof loader !== 'string' || html.includes('id="bp-unpack"') ||
      /<\/script/i.test(loader) || (html.match(/<\/head>/gi) || []).length !== 1) {
    throw Error('Invalid loader inputs');
  }
  return html.replace(/<\/head>/i, () => '<script id="bp-unpack">\n' + loader + '</script>\n</head>');
}

export async function packExport(dir, log = console.log) {
  const loader = await readFile(new URL('./unpack-loader.js', import.meta.url), 'utf8');
  const page = join(dir, 'index.html');
  const html = inject(await readFile(page, 'utf8'), loader);
  for (const name of PACKED) {
    const plain = await readFile(join(dir, name));
    if (plain[0] === 0x1f && plain[1] === 0x8b) throw Error(name + ' is already packed');
    const packed = gzipSync(plain, {level: 9});
    await writeFile(join(dir, name), packed);
    log(`PACKED ${name} ${plain.length} -> ${packed.length}`);
  }
  // Last: a page that unpacks is only published once there is something packed.
  await writeFile(page, html);
}

if (process.argv[1] && pathToFileURL(process.argv[1]).href === import.meta.url) {
  if (!process.argv[2]) throw Error('Export directory required');
  await packExport(process.argv[2]);
}
