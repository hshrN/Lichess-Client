// Renders every scene of every prototype, in light and dark, to renders/<file>--<scene>--<theme>.png.
// Usage:  npm i puppeteer   then   node tools/render.mjs [e02 e05 ...]
// Scene ids are read from each prototype itself, so there is no list to keep in step.
import { readdirSync, mkdirSync } from 'node:fs';
import { fileURLToPath, pathToFileURL } from 'node:url';
import path from 'node:path';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const only = process.argv.slice(2);
const files = readdirSync(path.join(root, 'prototypes')).filter((f) => /^e\d+.*\.html$/.test(f) && (!only.length || only.some((o) => f.startsWith(o))));
mkdirSync(path.join(root, 'renders'), { recursive: true });

async function launch() {
  try { const p = (await import('puppeteer')).default; return p.launch({ headless: true, args: ['--allow-file-access-from-files'] }); }
  catch { // fallback used in the cloud sandbox this package was made in
    const p = (await import('puppeteer-core')).default, c = (await import('@sparticuz/chromium')).default;
    return p.launch({ headless: true, executablePath: await c.executablePath(), args: [...c.args, '--allow-file-access-from-files'] });
  }
}
const browser = await launch();
const page = await browser.newPage();
await page.setViewport({ width: 390, height: 844, deviceScaleFactor: 2 });
for (const f of files) {
  const url = pathToFileURL(path.join(root, 'prototypes', f)).href;
  await page.goto(url, { waitUntil: 'load' });
  const scenes = await page.$$eval('[data-scene]', (b) => b.map((x) => x.dataset.scene));
  for (const s of scenes) for (const t of ['light', 'dark']) {
    await page.goto(`${url}?still=1&scene=${s}&theme=${t}`, { waitUntil: 'load' });
    await page.evaluate(() => document.fonts.ready);
    await new Promise((r) => setTimeout(r, 400));
    const out = path.join(root, 'renders', `${f.replace('.html', '')}--${s}--${t}.png`);
    await page.screenshot({ path: out, clip: { x: 0, y: 0, width: 390, height: 844 } });
    console.log('rendered', path.relative(root, out));
  }
}
await browser.close();
