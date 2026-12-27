import test from 'node:test';
import assert from 'node:assert/strict';
import {mkdtemp, readFile, writeFile, rm} from 'node:fs/promises';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {randomBytes} from 'node:crypto';
import {inject, packExport} from './pack-web.mjs';

const loader = await readFile(new URL('./unpack-loader.js', import.meta.url), 'utf8');

// A server that hands the stored bytes out in pieces of the given size.
function host(body, size) {
  const window = {DecompressionStream, fetch: async () => {
    let at = 0;
    return new Response(new ReadableStream({pull(controller) {
      if (at >= body.length) return controller.close();
      controller.enqueue(new Uint8Array(body.subarray(at, at += size)));
    }}), {headers: {'Content-Type': 'application/wasm'}});
  }};
  new Function('window', loader)(window);
  return window;
}

async function exported() {
  const dir = await mkdtemp(join(tmpdir(), 'bp-pack-'));
  const files = {
    'index.wasm': Buffer.concat([Buffer.from('\0asm'), randomBytes(3000), Buffer.alloc(90000)]),
    'index.pck': Buffer.concat([Buffer.from('GDPC'), randomBytes(500)]),
    'index.html': Buffer.from('<html><head></head><body><script src="index.js"></script></body></html>'),
  };
  for (const [name, data] of Object.entries(files)) await writeFile(join(dir, name), data);
  return {dir, files};
}

test('what is packed comes out byte for byte, however it arrives', async () => {
  const {dir, files} = await exported();
  try {
    await packExport(dir, () => {});
    for (const name of ['index.wasm', 'index.pck']) {
      const packed = await readFile(join(dir, name));
      assert.equal(packed.readUInt16BE(0), 0x1f8b);
      for (const size of [1, 7, packed.length]) {
        const answer = await host(packed, size).fetch(name);
        assert.equal(answer.headers.get('Content-Type'), 'application/wasm');
        assert.deepEqual(Buffer.from(await answer.arrayBuffer()), files[name], `${name} in ${size}s`);
      }
    }
    const html = await readFile(join(dir, 'index.html'), 'utf8');
    assert.ok(html.indexOf('id="bp-unpack"') < html.indexOf('src="index.js"'));
    await assert.rejects(packExport(dir, () => {}), /Invalid loader inputs/);
  } finally {
    await rm(dir, {recursive: true, force: true});
  }
});

test('plain files and other requests are left alone', async () => {
  const plain = Buffer.from('GDPC plain package');
  const answer = await host(plain, 3).fetch('index.pck');
  assert.deepEqual(Buffer.from(await answer.arrayBuffer()), plain);
  const notes = Buffer.from([0x1f, 0x8b, 1, 2]);
  const other = await host(notes, 4).fetch('release-notes.json');
  assert.deepEqual(Buffer.from(await other.arrayBuffer()), notes);
});

test('the loader goes into one head, once', () => {
  assert.throws(() => inject('<body></body>', loader));
  assert.throws(() => inject('<head></head>', 'x="</script>"'));
});
