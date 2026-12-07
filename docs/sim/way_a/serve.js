// A static server for the test of way A (plan 0032, R1): Range requests,
// gzip for the types that a CDN compresses, and a count of the bytes that
// go over the network for each path (GET /__bytes gives them).
const http = require('http'), fs = require('fs'), path = require('path'), zlib = require('zlib');
const [dir, port] = [process.argv[2], Number(process.argv[3])];
const types = { '.html': 'text/html', '.js': 'text/javascript', '.mjs': 'text/javascript', '.wasm': 'application/wasm', '.com': 'application/octet-stream' };
const compress = new Set(['.html', '.js', '.mjs', '.wasm']);
let bytes = {};
http.createServer((req, res) => {
  const url = new URL(req.url, 'http://x');
  if (url.pathname === '/__bytes') { res.end(JSON.stringify(bytes)); return; }
  if (url.pathname === '/__reset') { bytes = {}; res.end('{}'); return; }
  const file = path.join(dir, url.pathname === '/' ? 'index.html' : decodeURIComponent(url.pathname));
  let data;
  try { data = fs.readFileSync(file); } catch { res.statusCode = 404; res.end(); return; }
  const ext = path.extname(file);
  const count = (n) => { if (req.method !== 'HEAD') bytes[url.pathname] = (bytes[url.pathname] || 0) + n; };
  res.setHeader('Content-Type', types[ext] || 'application/octet-stream');
  res.setHeader('Accept-Ranges', 'bytes');
  res.setHeader('Cache-Control', 'no-store');
  const range = /bytes=(\d*)-(\d*)/.exec(req.headers.range || '');
  if (range) {
    let a, b;
    if (range[1] === '') { a = Math.max(0, data.length - Number(range[2])); b = data.length - 1; }
    else { a = Number(range[1]); b = range[2] === '' ? data.length - 1 : Math.min(Number(range[2]), data.length - 1); }
    const part = data.subarray(a, b + 1);
    res.statusCode = 206;
    res.setHeader('Content-Range', `bytes ${a}-${b}/${data.length}`);
    res.setHeader('Content-Length', part.length);
    count(part.length);
    res.end(part);
    return;
  }
  if (compress.has(ext) && /gzip/.test(req.headers['accept-encoding'] || '')) {
    const z = zlib.gzipSync(data, { level: 9 });
    res.setHeader('Content-Encoding', 'gzip');
    res.setHeader('Content-Length', z.length);
    count(z.length);
    res.end(z);
    return;
  }
  res.setHeader('Content-Length', data.length);
  count(data.length);
  res.end(data);
}).listen(port, '127.0.0.1');
