// CI-only check that an exported Web build boots in Chromium.
// Usage: node tools/web_smoke/boot.mjs <export-dir> <evidence-dir>
// Proves: the engine starts, no page/JS/Godot errors, a non-blank frame.
// Does not prove gameplay, performance or protected hosting.
import {createServer} from 'node:http';
import {readFile, mkdir, writeFile} from 'node:fs/promises';
import {resolve, join, extname, sep} from 'node:path';
import {chromium} from 'playwright';

const BOOT_TIMEOUT_MS = 180_000;
const SETTLE_MS = 8_000;
const SHOT_TIMEOUT_MS = 90_000;
const MIN_COLOURS = 24;
const TYPES = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.wasm': 'application/wasm',
  '.pck': 'application/octet-stream',
  '.png': 'image/png',
};

const [exportArg, evidenceArg] = process.argv.slice(2);
if (!exportArg || !evidenceArg) {
  console.error('Usage: node boot.mjs <export-dir> <evidence-dir>');
  process.exit(2);
}
const root = resolve(exportArg);
const evidence = resolve(evidenceArg);
await mkdir(evidence, {recursive: true});

const server = createServer(async (request, response) => {
  const path = new URL(request.url, 'http://127.0.0.1').pathname;
  const file = resolve(join(root, path === '/' ? 'index.html' : decodeURIComponent(path)));
  const type = TYPES[extname(file)];
  if (!file.startsWith(root + sep) || !type) {
    response.writeHead(404).end();
    return;
  }
  try {
    const body = await readFile(file);
    response.writeHead(200, {'Content-Type': type, 'Cache-Control': 'no-store'}).end(body);
  } catch {
    response.writeHead(404).end();
  }
});
await new Promise((ready) => server.listen(0, '127.0.0.1', ready));
const origin = `http://127.0.0.1:${server.address().port}`;

const problems = [];
const log = [];
const browser = await chromium.launch({
  args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'],
});
try {
  const page = await browser.newPage({viewport: {width: 1280, height: 720}});
  page.on('console', (message) => {
    const line = `[${message.type()}] ${message.text()}`;
    log.push(line);
    if (message.type() === 'error' || /SCRIPT ERROR|Parse Error|^ERROR:/.test(message.text())) {
      problems.push(line);
    }
  });
  page.on('pageerror', (error) => problems.push(`[pageerror] ${error.message}`));
  page.on('requestfailed', (request) => problems.push(`[requestfailed] ${request.url()}`));
  page.on('response', (response) => {
    if (response.status() >= 400 && !response.url().endsWith('/favicon.ico')) {
      problems.push(`[http ${response.status()}] ${response.url()}`);
    }
  });

  await page.goto(`${origin}/index.html`, {waitUntil: 'load'});
  // The Godot shell removes or hides #status once the engine has started,
  // and shows #status-notice when startup fails.
  await page.waitForFunction(() => {
    const notice = document.getElementById('status-notice');
    if (notice && notice.offsetParent !== null && notice.textContent.trim()) {
      throw new Error('Godot startup notice: ' + notice.textContent.trim());
    }
    const status = document.getElementById('status');
    return !status || !status.isConnected || getComputedStyle(status).display === 'none'
      || getComputedStyle(status).visibility === 'hidden';
  }, null, {timeout: BOOT_TIMEOUT_MS, polling: 500});
  await page.waitForTimeout(SETTLE_MS);

  // Software GL draws the first scene at about a frame a second, and a screenshot
  // waits for several frames: the default 30 s is too close to that.
  const shot = await page.locator('#canvas').screenshot({timeout: SHOT_TIMEOUT_MS});
  await writeFile(join(evidence, 'web-boot.png'), shot);
  const colours = await page.evaluate(async (dataUrl) => {
    const image = new Image();
    image.src = dataUrl;
    await image.decode();
    const canvas = document.createElement('canvas');
    canvas.width = image.width;
    canvas.height = image.height;
    const context = canvas.getContext('2d');
    context.drawImage(image, 0, 0);
    const {data} = context.getImageData(0, 0, canvas.width, canvas.height);
    const seen = new Set();
    for (let i = 0; i < data.length; i += 4 * 97) {
      seen.add(((data[i] >> 3) << 10) | ((data[i + 1] >> 3) << 5) | (data[i + 2] >> 3));
    }
    return seen.size;
  }, 'data:image/png;base64,' + shot.toString('base64'));
  if (colours < MIN_COLOURS) {
    problems.push(`[blank] only ${colours} distinct colours in the first frame`);
  }
  log.push(`[smoke] distinct colours sampled: ${colours}`);
} catch (error) {
  problems.push(`[smoke] ${error.message}`);
} finally {
  await browser.close();
  server.close();
  await writeFile(join(evidence, 'web-boot-console.log'), log.join('\n') + '\n');
}

if (problems.length) {
  console.error('WEB_BOOT_FAILED');
  for (const line of problems) console.error(line);
  process.exit(1);
}
console.log('WEB_BOOT_OK: engine started, no errors, non-blank first frame');
