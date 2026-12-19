// Plan 0034, D6: open a web export of this project in headless Chromium and
// print the console of the page.
//   node check.js FOLDER    (FOLDER has index.html of the export)
const { chromium } = require('playwright');
const http = require('http');
const fs = require('fs');
const path = require('path');

const folder = path.resolve(process.argv[2]);
const types = { '.html': 'text/html', '.js': 'text/javascript', '.wasm': 'application/wasm', '.pck': 'application/octet-stream', '.png': 'image/png' };
const server = http.createServer((req, res) => {
  const file = path.join(folder, decodeURIComponent(req.url.split('?')[0]).replace(/^\/$/, '/index.html'));
  if (!file.startsWith(folder) || !fs.existsSync(file)) { res.writeHead(404); res.end(); return; }
  res.writeHead(200, { 'Content-Type': types[path.extname(file)] || 'application/octet-stream' });
  fs.createReadStream(file).pipe(res);
});

(async () => {
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const browser = await chromium.launch({ args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
  const page = await browser.newPage();
  const lines = [];
  page.on('console', (m) => lines.push(`${m.type()}: ${m.text()}`));
  await page.goto(`http://127.0.0.1:${server.address().port}/index.html`);
  for (let i = 0; i < 120 && !lines.some((l) => l.includes('CHECK classes ')); i++) {
    await page.waitForTimeout(500);
  }
  await browser.close();
  server.close();
  console.log(lines.join('\n'));
})();
