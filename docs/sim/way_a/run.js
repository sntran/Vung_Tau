// The browser part of the test of plan 0032, D2 (way A): the page runs
// town.com in the WebAssembly runtime of beam.com, as a phone (the
// processor four times slower), and counts the steps of the boids.
const { chromium } = require('playwright');
const [url, cpu = '4', seconds = '40'] = process.argv.slice(2);
(async () => {
  const browser = await chromium.launch();
  const context = await browser.newContext({ viewport: { width: 360, height: 640 }, isMobile: true, hasTouch: true });
  const page = await context.newPage();
  const errors = [];
  page.on('console', (m) => { if (m.type() === 'error') errors.push(m.text()); });
  page.on('pageerror', (e) => errors.push(String(e)));
  const cdp = await context.newCDPSession(page);
  await cdp.send('Emulation.setCPUThrottlingRate', { rate: Number(cpu) });
  await page.addInitScript((s) => {
    window.MEASURE_S = s;
    // Keep each WebAssembly.Memory, for the heap of the VM (as check.js).
    const memories = window.__memories = [];
    const Memory = WebAssembly.Memory;
    WebAssembly.Memory = function (d) { const m = new Memory(d); memories.push(m); return m; };
    WebAssembly.Memory.prototype = Memory.prototype;
    const keep = (r) => { try { for (const v of Object.values((r.instance || r).exports || {})) if (v instanceof Memory) memories.push(v); } catch (e) {} return r; };
    const instantiate = WebAssembly.instantiate;
    WebAssembly.instantiate = function () { return instantiate.apply(this, arguments).then(keep); };
    window.__heap = () => ({ wasmMB: memories.length ? Math.round(Math.max(...memories.map((m) => m.buffer.byteLength)) / 1048576) : null,
      jsMB: performance.memory ? Math.round(performance.memory.usedJSHeapSize / 1048576) : null });
  }, Number(seconds));
  await page.goto(url);
  const deadline = Date.now() + (Number(seconds) + 240) * 1000;
  let result;
  for (;;) {
    result = await page.evaluate(() => window.result && { ...window.result });
    if (result && (result.phase === 'done' || result.phase === 'error')) break;
    if (Date.now() > deadline) break;
    await new Promise((d) => setTimeout(d, 2000));
  }
  const heap = await page.evaluate(() => window.__heap());
  const bytes = await (await fetch(new URL('/__bytes', url))).json();
  const s = result.samples || [];
  const out = { cpu: Number(cpu), phase: result.phase, error: result.error, startMs: result.startMs, readyMs: result.readyMs, errors: errors.slice(0, 5), heap, bytes, networkMB: +(Object.values(bytes).reduce((a, b) => a + b, 0) / 1048576).toFixed(2) };
  if (s.length > 10) {
    // The first 10 s are the start of the boids: the rate is over the rest.
    const a = s[10], b = s[s.length - 1];
    const steps = b.stats.steps - a.stats.steps, secs = (b.stats.ms - a.stats.ms) / 1000;
    out.boids = b.stats.boids;
    out.stepsPerSecond = Math.round(steps / secs);
    out.stepsOfEachBoidPerSecond = +(steps / secs / b.stats.boids).toFixed(2);
    const snaps = (result.snapshots || []).slice(10).map((x) => x.snapshotMs).sort((x, y) => x - y);
    out.snapshotMsMedian = Math.round(snaps[Math.floor(snaps.length / 2)]);
    out.snapshotMsLongest = Math.round(snaps[snaps.length - 1]);
    out.snapshotBytes = result.snapshots[result.snapshots.length - 1].bytes;
  }
  console.log(JSON.stringify(out));
  await browser.close();
})();
