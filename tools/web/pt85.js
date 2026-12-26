// Plan 0031, PT-85 web_load: after each deploy, open the page at
// ?start=bai_truoc&ride and at ?start=hem in Chromium with an empty cache and
// a network of 50 Mbit/s (--mbps=). Wait for the first frame of the world,
// push the joystick with a real touch, and check that the scooter (or the
// player) moves. Keep a screenshot of the loading screen, of the first frame,
// and of the first move, with the times, the bytes, and the memory. On the
// scooter, ride 300 m along Quang Trung and Hạ Long with the stick and check that no
// model of the showcase waits for its files at the end ("waiting", step 2),
// and that the heap of the engine and the JavaScript heap have at most
// 1 000 MB then (R16), and no frame is longer than 500 ms while a pack loads (R18).
// A script error or an engine error in the console is a failure. With
// --targets (after step 2 of plan 0031), a time or a size over its target of
// D10 is a failure.
// Plan 0032, R7 and D11: then the ride of 300 m along Ba Cu at 17:00 with the
// streets of the data (look=data), one time with the traffic on "some" and one
// time with no traffic. With the traffic, vehicles are near me, and the
// traffic takes at most one frame in ten: on the main thread (the line of the
// times), and in the frames each second with and without the traffic.
// Report 0035, D-0035-06: PT-85 writes the state of each pack of the build (not
// asked for, asked for, in download, or loaded, with its times: pack_state.js)
// at each step of a page. At the end, PT-85 waits PACK_WAIT_S at most for the
// packs that the page must get. A page that does not get them is a failure.
// --only=LABEL,LABEL runs only these pages.
// Each page has "times" in its address: the build of main shows the line of
// the times only with it (plan 0031, D11; report 0034, section 6.3).
// Usage: node tools/web/check.js URL OUT --pt85
const fs = require('fs');
const path = require('path');

const ROOT = path.resolve(__dirname, '../..');
// Plan 0031, item 7: the window of PT-85 (--window=WxH). SwiftShader of the
// workspace draws on the processor: at 1280 × 720 it gave 0.4 frames a second,
// and the ride of 300 m did not end in 25 minutes. A smaller window of the same
// aspect gives more frames; the game scales its view (canvas_items, expand).
let WINDOW = { width: 640, height: 360 };
// The joystick in the base view of 1280 × 720: its rest place is the middle of
// its zone (Main.STICK_ZONE, 340 × 260 at the bottom left), its radius
// Joystick.RADIUS (80). On the screen it scales with the window.
const BASE_STICK = { x: 170, y: 720 - 130, radius: 80 };
let STICK = { ...BASE_STICK };
// The roads of the ride (OSM ways, as PT-80): Quang Trung to the south from
// the start of Bãi Trước, then Hạ Long to the west (Quang Trung ends at its
// junction with Hạ Long, before 300 m: item 7 rode into a building there).
const ROUTE_WAYS = [1558591261, 200554629, 1423071603];
const RIDE_M = 300;
// Plan 0032: Ba Cu from the start "ba_cu" to the west (the way 270015994), then
// its way 975192899 to the junction with Lê Lợi.
const BA_CU_WAYS = [270015994, 975192899];
const TRAFFIC_QUERY = '?start=ba_cu&ride&look=data&time=17:00';
// Plan 0037, section 6: the most draw calls and triangles of a frame on Low.
const DRAWS_MOST = 600;
const TRIANGLES_MOST = 300000;
// D11: the traffic takes at most one frame in ten.
const TRAFFIC_MOST_SHARE = 0.1;
// Report 0035, D-0035-13: on the ride, each street in front of the player has
// the parts of its houses, not only their painted fronts, to at least this distance (m).
const HOUSES_M = 40;
const RIDE_LIMIT_S = 600;
// Plan 0031, D18 and R18 (changed 2026-11-27): the longest frame while a pack
// loads is at most the median frame of the run plus 250 ms (frame_limit.js).
const { OVER_MEDIAN_MS, packFrameFailures } = require('./frame_limit');
const { packStates, stateText, mustPacks } = require('./pack_state');
// D-0035-06: the wait for the packs at the end of a page (s).
const PACK_WAIT_S = 120;
// Plan 0031, D16 and R16: the heap of the engine and the JavaScript heap at the end of the ride.
const PAGE_END_MB = 1000;

function route(ways = ROUTE_WAYS) {
  const data = JSON.parse(fs.readFileSync(path.join(ROOT, 'data/geo/build/roads.json'), 'utf8'));
  const roads = data.roads || data;
  const points = [];
  for (const id of ways) {
    const road = roads.find((r) => Number(r.id) === id);
    if (road) points.push(...road.points.map((p) => ({ x: p[0], z: p[2] })));
  }
  return points;
}

async function touch(cdp, type, x, y) {
  await cdp.send('Input.dispatchTouchEvent', { type, touchPoints: type === 'touchEnd' ? [] : [{ x, y, id: 1 }] });
}

async function state(page) {
  return page.evaluate(() => (window.vungTau && window.vungTau.state) ? window.vungTau.state : null).catch(() => null);
}

// The packs of the build (not the start pack): their ids, and their state now.
async function packsNow(page) {
  const seen = await page.evaluate(() => {
    const v = window.vungTau || {};
    return { ids: Object.keys((window.vungTauBuild || {}).packs || {}).filter((k) => k !== 'index'),
      page: v.packState || {}, game: v.packs || {} };
  }).catch(() => ({ ids: [], page: {}, game: {} }));
  return { ids: seen.ids, game: seen.game, states: packStates(seen.ids, seen.page, seen.game) };
}

// The stick for a ride along the route: the knob to the point 12 m ahead of the place where the scooter is
// "delayS" after the state "now". The page gives its state each 0.25 s or later, and with 3 frames each second the
// turn comes 0.5 s to 1 s late: at 36 km/h the scooter went from one side of Ba Cu to the other, up to a tree on
// the sidewalk, and over the end of the median of Quang Trung (2026-12-26). So the knob goes at most RIDE_UP up,
// 26 km/h. "before" is the state before "now", and "stepS" is the time between the two.
const RIDE_UP = 0.65;
const LOOK_M = 12;
const SIDE_ACCELERATION = 3.5; // scripts/scooter_motion.gd
function stickFor(route, now, before, stepS, delayS) {
  const speed = Math.max(0, now.speedKmh || 0) / 3.6;
  let turn = 0; // degrees each second
  if (before && stepS > 0.05) turn = (((now.heading - before.heading + 540) % 360 + 360) % 360 - 180) / stepS;
  turn = Math.max(-40, Math.min(40, turn));
  const middle = (now.heading + turn * delayS / 2) * Math.PI / 180;
  const at = { x: now.x - Math.sin(middle) * speed * delayS, z: now.z - Math.cos(middle) * speed * delayS };
  const heading = (now.heading + turn * delayS) * Math.PI / 180;
  let best = 0;
  for (let i = 0; i < route.length; i++) {
    if (Math.hypot(route[i].x - at.x, route[i].z - at.z) < Math.hypot(route[best].x - at.x, route[best].z - at.z)) best = i;
  }
  let target = route[Math.min(best + 1, route.length - 1)];
  for (let i = best; i < route.length; i++) {
    target = route[i];
    if (Math.hypot(route[i].x - at.x, route[i].z - at.z) > LOOK_M) break;
  }
  const front = { x: -Math.sin(heading), z: -Math.cos(heading) };
  const right = { x: -front.z, z: front.x };
  const to = { x: target.x - at.x, z: target.z - at.z };
  const far = Math.max(4, Math.hypot(to.x, to.z));
  const alpha = Math.atan2(to.x * right.x + to.z * right.z, to.x * front.x + to.z * front.z);
  // The turn of the circle through the target, as a part of the largest turn at this speed.
  const part = Math.sin(alpha) * 2 * Math.max(speed, 3) ** 2 / (far * SIDE_ACCELERATION);
  const side = Math.abs(alpha) > Math.PI / 2 ? 0.75 * Math.sign(alpha) : Math.max(-0.75, Math.min(0.75, part));
  return { side, up: Math.min(RIDE_UP, Math.sqrt(1 - side * side)) };
}

// Rides the route with the stick (stickFor(): the turn of the handlebars under
// 0.8, so no tight turn). Returns the meters ridden; "track" gets the places of the player.
async function rideAlong(page, cdp, route, meters, limitS, track) {
  let ridden = 0;
  let last = await state(page);
  let lastAt = Date.now();
  let before = null;
  let stepS = 0;
  const t0 = Date.now();
  await touch(cdp, 'touchStart', STICK.x, STICK.y);
  while (ridden < meters && Date.now() - t0 < limitS * 1000) {
    const now = await state(page);
    if (now && last) ridden += Math.hypot(now.x - last.x, now.z - last.z);
    if (now && last && now.frames !== last.frames) {
      before = last;
      stepS = (Date.now() - lastAt) / 1000;
      lastAt = Date.now();
    }
    last = now || last;
    if (now) track.push({ x: now.x, z: now.z });
    let stick = { side: 0, up: RIDE_UP };
    // The age of the state, and the frame that takes the touch.
    if (now && route.length > 1) stick = stickFor(route, now, before, stepS, Math.min(1, (Date.now() - lastAt) / 1000 + stepS));
    await touch(cdp, 'touchMove', STICK.x + stick.side * STICK.radius, STICK.y - stick.up * STICK.radius);
    await page.waitForTimeout(150);
  }
  await touch(cdp, 'touchEnd', 0, 0);
  return ridden;
}

// The pages of PT-85 for the URL of a build: the address, the query of the
// page, the label, and the options of the page. The query of the URL is not
// used, and each address gets "times" (plan 0031, D11).
function pages(url) {
  const base = url.replace(/[?#].*$/, '');
  return [
    ['?start=bai_truoc&ride', 'bai_truoc_ride', {}],
    ['?start=hem', 'hem', {}],
    [`${TRAFFIC_QUERY}&traffic=some`, 'ba_cu_traffic', { ways: BA_CU_WAYS, roadsText: 'Ba Cu', traffic: 'some' }],
    [`${TRAFFIC_QUERY}&traffic=off`, 'ba_cu_no_traffic', { ways: BA_CU_WAYS, roadsText: 'Ba Cu', traffic: 'off' }],
  ].map(([query, label, options]) => ({ address: `${base}${query}&times`, query, label, options }));
}

async function openPage(address, query, label, ctx, pageOptions = {}) {
  const { chromium } = require('playwright');
  const ways = pageOptions.ways || ROUTE_WAYS;
  const roadsText = pageOptions.roadsText || 'Quang Trung and Hạ Long';
  const { out, options, ARGS, WASM_HOOK, memoryOf } = ctx;
  const mbps = Number(options.mbps || 50);
  if (options.window) {
    const [width, height] = String(options.window).split('x').map(Number);
    WINDOW = { width, height };
  }
  const k = Math.min(WINDOW.width / 1280, WINDOW.height / 720);
  STICK = { x: BASE_STICK.x * k, y: BASE_STICK.y * k, radius: BASE_STICK.radius * k };
  const browser = await chromium.launch({ args: ARGS });
  const context = await browser.newContext({ viewport: WINDOW, hasTouch: true });
  await context.addInitScript(WASM_HOOK);
  const page = await context.newPage();
  const cdp = await context.newCDPSession(page);
  await cdp.send('Network.enable');
  await cdp.send('Network.setCacheDisabled', { cacheDisabled: true });
  await cdp.send('Network.emulateNetworkConditions', { offline: false, latency: 20, downloadThroughput: mbps * 1e6 / 8, uploadThroughput: 10e6 / 8 });
  let bytes = 0;
  cdp.on('Network.loadingFinished', (e) => { bytes += e.encodedDataLength; });
  const errors = [], log = [];
  page.on('console', (m) => {
    log.push(`${m.type()}: ${m.text()}`);
    if (/SCRIPT ERROR|^ERROR:|USER ERROR/.test(m.text())) errors.push(m.text().slice(0, 300));
  });
  page.on('pageerror', (e) => errors.push(String(e).slice(0, 300)));
  page.on('crash', () => errors.push('the page crashed'));
  const r = { label, url: address, mbps, window: `${WINDOW.width}x${WINDOW.height}`, errors, checks: [], packStates: {} };
  // D-0035-06: the places of the player, and the state of the packs at each step.
  const track = [];
  const writePacks = async (step) => {
    r.packStates[step] = (await packsNow(page)).states;
    console.log(`${label}, the packs, ${step}: ${Object.entries(r.packStates[step]).map(([id, s]) => stateText(id, s)).join('; ') || 'none in this build'}`);
  };
  const t0 = Date.now();
  const expect = (ok, text) => { r.checks.push({ ok: Boolean(ok), text }); if (!ok) console.log(`FAIL ${label}: ${text}`); };
  try {
    await page.goto(address, { waitUntil: 'commit', timeout: 600000 });
    await page.waitForTimeout(3000);
    await page.screenshot({ path: `${out}/${label}_1_loading.png`, timeout: 120000 }).catch(() => {});
    await page.waitForFunction(() => window.vungTau && window.vungTau.firstFrameMs >= 0, null, { timeout: 1800000, polling: 250 });
    r.firstFrameS = (Date.now() - t0) / 1000;
    r.bytesBeforeFirstFrameMB = Math.round(bytes / 1e5) / 10;
    r.memoryAtFirstFrame = await memoryOf(page);
    await writePacks('at the first frame');
    await page.screenshot({ path: `${out}/${label}_2_first_frame.png`, timeout: 120000 }).catch(() => {});
    await page.waitForFunction(() => window.vungTau.canMoveMs >= 0, null, { timeout: 1800000, polling: 250 });
    r.canMoveS = (Date.now() - t0) / 1000;
    await writePacks('when the player can move');
    // The first move: a real touch on the joystick, up.
    // The stick up until the scooter (or the player) moves 1 m, for 30 s at
    // most: SwiftShader of the workspace can give few frames a second, and
    // the test counts the time of the page, not of the game.
    const before = await state(page);
    let after = before;
    const moveStart = Date.now();
    await touch(cdp, 'touchStart', STICK.x, STICK.y);
    while (Date.now() - moveStart < 30000) {
      await touch(cdp, 'touchMove', STICK.x, STICK.y - STICK.radius);
      await page.waitForTimeout(150);
      after = await state(page) || after;
      if (before && after && Math.hypot(after.x - before.x, after.z - before.z) > 1.0) break;
    }
    r.firstMoveS = (Date.now() - moveStart) / 1000;
    const framesAt = after && before ? (after.frames - before.frames) / Math.max(r.firstMoveS, 0.1) : null;
    r.framesPerSecond = framesAt === null ? null : Math.round(framesAt * 10) / 10;
    await page.screenshot({ path: `${out}/${label}_3_first_move.png`, timeout: 120000 }).catch(() => {});
    await touch(cdp, 'touchEnd', 0, 0);
    for (const p of [before, after]) if (p) track.push({ x: p.x, z: p.z });
    const moved = before && after ? Math.hypot(after.x - before.x, after.z - before.z) : 0;
    r.firstMoveM = Math.round(moved * 100) / 100;
    expect(moved > 0.5, `a touch on the joystick moves the ${after && after.riding ? 'scooter' : 'player'}: ${r.firstMoveM} m`);
    // Plan 0018, R8: with ride, the page starts on the scooter of the start.
    if (/[?&]ride(&|$)/.test(query)) expect(after && after.riding, 'the page starts on the scooter of the start (ride)');
    // R11: the line of the times shows at the top after the first move (a build
    // of a branch, and the build of main with "times" in the address).
    r.timesLine = await page.evaluate(() => window.vungTau.timesLine || '').catch(() => '');
    r.parts = await page.evaluate(() => window.vungTau.marks || {}).catch(() => ({}));
    expect(r.timesLine !== '', `the line of the times shows after the first move: "${r.timesLine}"`);
    // R19: the line gives the longest frame after "can move" (my phone reads it there).
    expect(/longest frame \d+ ms/.test(r.timesLine), `the line of the times gives the longest frame after "can move": "${r.timesLine}"`);
    await page.screenshot({ path: `${out}/${label}_3b_times_line.png`, timeout: 120000 }).catch(() => {});
    if (after && after.riding) {
      // Item 7: the ride ends in 10 minutes in the workspace (the window of 640 × 360).
      const ridden = await rideAlong(page, cdp, route(ways), RIDE_M, RIDE_LIMIT_S, track);
      r.riddenM = Math.round(ridden);
      await writePacks('at the end of the ride');
      await page.waitForTimeout(1000);
      await page.screenshot({ path: `${out}/${label}_4_after_${RIDE_M}m.png`, timeout: 120000 }).catch(() => {});
      expect(ridden >= RIDE_M, `the scooter rides ${RIDE_M} m along ${roadsText}: ${r.riddenM} m`);
      const waiting = await page.evaluate(() => window.vungTau.waiting).catch(() => undefined);
      r.waitingModels = waiting === undefined ? 'no signal (before step 2)' : waiting;
      if (waiting !== undefined) expect(waiting === 0, `no model of the showcase waits for its files at the end: ${waiting}`);
    }
    r.houses = await page.evaluate(() => window.vungTau.houses).catch(() => undefined);
    if (pageOptions.traffic && r.houses) {
      expect(r.houses.distance >= HOUSES_M, `the houses in front of me are there to at least ${HOUSES_M} m in the ride: ` +
        (r.houses.block ? `${r.houses.block} had only its painted fronts at ${r.houses.distance} m, from (${r.houses.at})` : 'each place had its parts'));
    }
    // Plan 0032, D11: the time of the traffic on the main thread after "can move".
    r.traffic = await page.evaluate(() => window.vungTau.traffic).catch(() => undefined);
    if (pageOptions.traffic === 'some') {
      const most = r.traffic ? r.traffic.mostVehicles : 0;
      expect(most > 0, `vehicles of the traffic are near me on the ride: at most ${most} at one time`);
      const share = r.traffic && r.traffic.seconds > 0 ? r.traffic.trafficMs / (r.traffic.seconds * 1000) : null;
      r.trafficShare = share === null ? null : Math.round(share * 1000) / 1000;
      expect(share !== null && share <= TRAFFIC_MOST_SHARE,
        `the traffic takes at most one frame in ten on the main thread: ${share === null ? 'no signal' : (share * 100).toFixed(1) + ' %'}`);
    } else if (pageOptions.traffic === 'off') {
      expect(!r.traffic || r.traffic.mostVehicles === 0, `no vehicle with the traffic off: ${r.traffic ? r.traffic.mostVehicles : 0}`);
    }
    // Plan 0032, Q3: the draw calls and the triangles of a frame, at the end of the ride and the most.
    r.draws = await page.evaluate(() => window.vungTau.draws).catch(() => undefined);
    // Plan 0037, section 6: the budget of Low, on each page.
    if (r.draws) {
      expect(r.draws.mostCalls <= DRAWS_MOST && r.draws.mostTriangles <= TRIANGLES_MOST,
        `at most ${DRAWS_MOST} draw calls and ${TRIANGLES_MOST} triangles in a frame: ${r.draws.mostCalls} and ${r.draws.mostTriangles}`);
    }
    r.frames = await page.evaluate(() => window.vungTau.frames).catch(() => undefined);
    // D-0035-06: the packs that this page must get, with a wait of PACK_WAIT_S
    // at most until the game has their times (upgradesMs: the measure of the
    // pack is complete). The frames above are the frames without this wait.
    const entries = JSON.parse(fs.readFileSync(path.join(ROOT, 'data/web/packs.json'), 'utf8')).packs;
    let packsThere = await packsNow(page);
    r.mustPacks = mustPacks(entries, track, packsThere.ids);
    const waitStart = Date.now();
    const measured = () => r.mustPacks.every((id) => (packsThere.game[id] || {}).upgradesMs !== undefined);
    while (!measured() && Date.now() - waitStart < PACK_WAIT_S * 1000) {
      await page.waitForTimeout(1000);
      packsThere = await packsNow(page);
    }
    r.packWaitS = Math.round((Date.now() - waitStart) / 100) / 10;
    await writePacks('at the end');
    const missing = r.mustPacks.filter((id) => (packsThere.states[id] || {}).state !== 'loaded');
    expect(missing.length === 0, `the page gets its packs (${r.mustPacks.join(', ') || 'none'}), after a wait of ${r.packWaitS} s at the end: ` +
      (missing.length ? missing.map((id) => stateText(id, packsThere.states[id])).join('; ') : 'all are loaded'));
    r.memoryEnd = await memoryOf(page);
    // Plan 0031, D18 and R18 (changed 2026-11-27): no frame longer than the
    // median frame of the run plus 250 ms while a pack loads.
    const packs = await page.evaluate(() => window.vungTau.packs || {}).catch(() => ({}));
    r.packFrames = {};
    const row = { label: r.label, frames: r.frames, packs: {}, must: r.mustPacks, packStates: packsThere.states };
    for (const [id, t] of Object.entries(packs)) {
      if (t.longestFrameMs === undefined) continue;
      r.packFrames[id] = t.longestFrameMs;
      row.packs[id] = { times: t };
    }
    const over = packFrameFailures(row);
    const median = r.frames && r.frames.count ? `${Math.round(r.frames.medianMs)} ms` : 'none';
    expect(over.length === 0, `no frame longer than the median frame (${median}) plus ${OVER_MEDIAN_MS} ms while a pack loads: ` +
      (over.length ? over.join('; ') : JSON.stringify(r.packFrames)));
    // Plan 0031, D16 and R16 (changed 2026-11-27): at most 1 000 MB at the end
    // of the ride for the heap of the engine and the JavaScript heap (the
    // number "page" of the line of the times), not the memory of the page:
    // in the workspace most of that is the software graphics.
    r.gameEndMB = await page.evaluate(() => (window.vungTau.times() || {}).pageMB).catch(() => undefined);
    if (after && after.riding) {
      expect(r.gameEndMB !== undefined && r.gameEndMB <= PAGE_END_MB,
        `the heap of the engine and the JavaScript heap at most ${PAGE_END_MB} MB at the end of the ride: ${r.gameEndMB} MB (the page: ${r.memoryEnd.pageMB} MB)`);
    }
  } catch (e) {
    r.failure = String(e).slice(0, 300);
    expect(false, r.failure);
    await page.screenshot({ path: `${out}/${label}_failure.png` }).catch(() => {});
  }
  r.bytesAllMB = Math.round(bytes / 1e5) / 10;
  expect(r.errors.length === 0, `no script error or engine error in the console: ${r.errors.slice(0, 3).join(' | ')}`);
  if (options.targets) {
    const T = ctx.TARGETS;
    expect(r.bytesBeforeFirstFrameMB <= T.bytesMB, `at most ${T.bytesMB} MB before the first frame: ${r.bytesBeforeFirstFrameMB} MB`);
    expect(r.firstFrameS <= T.firstFrameS, `the first frame at most ${T.firstFrameS} s: ${r.firstFrameS} s`);
    expect(r.canMoveS <= T.canMoveS, `the player can move at most ${T.canMoveS} s: ${r.canMoveS} s`);
    expect(r.memoryAtFirstFrame && r.memoryAtFirstFrame.pageMB <= T.memoryMB, `the page at most ${T.memoryMB} MB at the first frame`);
  }
  fs.writeFileSync(`${out}/${label}_console.log`, log.join('\n'));
  await browser.close();
  return r;
}

// Plan 0032, D11: the frames each second with the traffic and without it (the
// median frame of each ride); with the traffic, at least nine frames of ten.
function trafficFrames(withTraffic, without) {
  const fps = (r) => (r && r.frames && r.frames.medianMs > 0 ? 1000 / r.frames.medianMs : null);
  const a = fps(withTraffic), b = fps(without);
  const result = { label: 'traffic_frames', withFps: a && Math.round(a * 10) / 10, withoutFps: b && Math.round(b * 10) / 10, checks: [] };
  const ok = a !== null && b !== null && a >= b * (1 - TRAFFIC_MOST_SHARE);
  result.checks.push({ ok, text: `the frames each second with the traffic (${result.withFps}) are at least ${100 - TRAFFIC_MOST_SHARE * 100} % of the frames without it (${result.withoutFps})` });
  if (!ok) console.log(`FAIL traffic_frames: ${result.checks[0].text}`);
  return result;
}

async function run(ctx) {
  const results = [];
  const only = ctx.options.only ? String(ctx.options.only).split(',') : null;
  for (const { address, query, label, options: pageOptions } of pages(ctx.url)) {
    if (only && !only.includes(label)) continue;
    const r = await openPage(address, query, label, ctx, pageOptions);
    results.push(r);
    console.log(JSON.stringify(r, null, 2));
  }
  const withTraffic = results.find((r) => r.label === 'ba_cu_traffic');
  const without = results.find((r) => r.label === 'ba_cu_no_traffic');
  if (withTraffic && without) {
    const r = trafficFrames(withTraffic, without);
    results.push(r);
    console.log(JSON.stringify(r, null, 2));
  }
  fs.writeFileSync(`${ctx.out}/pt85.json`, JSON.stringify(results, null, 2));
  const failed = results.flatMap((r) => r.checks.filter((c) => !c.ok));
  console.log(failed.length ? `PT-85 FAIL (${failed.length})` : 'PT-85 PASS');
  return failed.length ? 1 : 0;
}

module.exports = { run, pages, stickFor };
