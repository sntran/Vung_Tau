// Report 0035, D-0035-06: the state of each pack of the web build (plan 0031,
// D5), for PT-85 (pt85.js). The page keeps the state of a download
// (window.vungTau.packState, page.js), and the game gives the times of a pack
// that it loaded (window.vungTau.packs, scripts/web/web_packs.gd).
'use strict';

const s1 = (ms) => Math.round(ms / 100) / 10;
const mb1 = (bytes) => Math.round(bytes / 1e5) / 10;

// The state of each pack: "not asked for", "asked for" (no byte is there yet),
// "in download", "loaded" (the game has its files), or "failed" (the page got
// an error; the game asks for the pack again). The times are in seconds from
// the start of the page: askedS, downloadedS (all the bytes are there), and
// loadedS (the game loaded it); loadMs is the frame of the load.
function packStates(ids, page, game) {
  const result = {};
  for (const id of ids) {
    const p = (page || {})[id], g = (game || {})[id];
    if (!p) { result[id] = { state: g ? 'loaded' : 'not asked for' }; continue; }
    if (p.state === 'error') { result[id] = { state: 'failed', error: p.error }; continue; }
    const r = { state: g ? 'loaded' : (p.bytes > 0 ? 'in download' : 'asked for') };
    if (p.startMs !== undefined) r.askedS = s1(p.startMs);
    if (p.size !== undefined) { r.mb = mb1(p.bytes || 0); r.ofMB = mb1(p.size); r.fromCacheMB = mb1(p.fromCache || 0); }
    if (p.ms !== undefined && p.startMs !== undefined) r.downloadedS = s1(p.startMs + p.ms);
    if (g) {
      if (g.downloadMs !== undefined && p.startMs !== undefined) r.loadedS = s1(p.startMs + g.downloadMs);
      if (g.loadMs !== undefined) r.loadMs = g.loadMs;
    }
    result[id] = r;
  }
  return result;
}

// The state of a pack in words.
function stateText(id, r) {
  const t = r || { state: 'not asked for' };
  const parts = [];
  if (t.askedS !== undefined) parts.push(`asked for at ${t.askedS} s`);
  if (t.ofMB !== undefined) parts.push(`${t.mb} MB of ${t.ofMB} MB${t.fromCacheMB ? ` (${t.fromCacheMB} MB from the cache)` : ''}`);
  if (t.downloadedS !== undefined) parts.push(`downloaded at ${t.downloadedS} s`);
  if (t.loadedS !== undefined) parts.push(`loaded at ${t.loadedS} s`);
  if (t.error) parts.push(t.error);
  return `${id}: ${t.state}${parts.length ? ` (${parts.join(', ')})` : ''}`;
}

// The packs that a page must get: each pack with no area, and each pack whose
// area the player came nearer to than near_m (as WebPacks). "entries": the
// packs of data/web/packs.json; "points": the places of the player ({x, z});
// "ids": the packs of the build.
function mustPacks(entries, points, ids) {
  return entries.filter((e) => ids.includes(e.id)).filter((e) => {
    const a = e.area || [], near = e.near_m === undefined ? 300 : e.near_m;
    if (a.length !== 4) return true;
    return points.some((p) => p.x >= a[0] - near && p.x <= a[2] + near && p.z >= a[1] - near && p.z <= a[3] + near);
  }).map((e) => e.id);
}

module.exports = { packStates, stateText, mustPacks };
