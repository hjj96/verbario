// joint.js with robust windows: step 0.01; one failed sample in any 6 in a row is tolerated (a frame-edge artefact), two end it; --step --cand
// Coordinate search: each action in turn tries every moment between its neighbours; keeps the win, the sparks, the tempo.
// usage: node joint.js level.json [--passes 3] [--gap 2.5] [--T 7] [--out file] [--nosparks]
const fs = require('fs'); const F = require('../fix/fixlib.js');
const args = process.argv.slice(2);
const opt = (k, d) => { const i = args.indexOf('--' + k); return i >= 0 ? args[i + 1] : d; };
const lv = JSON.parse(fs.readFileSync(args[0], 'utf8'));
const PASSES = +opt('passes', 3), GAP = +opt('gap', 2.5), TM = +opt('T', 7), OUT = opt('out', null), SP = !args.includes('--nosparks');
const maxT = lv.size ? 18 : 12, STEP = +opt("step", 0.01), CAND = +opt("cand", 0.02);

const far = 5000;
function parts(l) {
  const out = [];
  (l.hooks || []).forEach((h, k) => { if (Array.isArray(h)) out.push(['h' + k, (c) => { const q = c.hooks[k]; q[0] += far; q[1] += far; if (q[2] != null) { q[2] += far; q[3] += far; } }]); });
  (l.platforms || []).forEach((p, k) => { const f = p.slice(4).filter((v) => typeof v === 'string').join(' '); if (/pad|slide/.test(f)) out.push([(/pad/.test(f) ? 'pad' : 'slide') + k, (c) => { const q = c.platforms[k]; q[0] += far; q[2] += far; q[1] += far; q[3] += far; }]); });
  (l.harps || []).forEach((h, k) => out.push(['harp' + k, (c) => { const q = c.harps[k]; q.x1 += far; q.x2 += far; q.y1 += far; q.y2 += far; }]));
  return out;
}
const spareOf = (s) => parts(lv).filter(([n, off]) => { const c = F.clone(lv); off(c); try { return F.trun(c, s, maxT).safe; } catch (e) { return false; } }).map((x) => x[0]);
const spare0 = spareOf(lv.solution);
const cache = new Map();
const sim = (s) => { const key = JSON.stringify(s); if (!cache.has(key)) { const r = F.trun(lv, s, maxT); cache.set(key, { safe: r.safe, all: r.all, t: r.t }); } return cache.get(key); };
function win(s, k) {
  const ta = s[k][0], prev = k ? s[k - 1][0] : 0, next = k < s.length - 1 ? s[k + 1][0] : ta + 3;
  const test = (t) => sim(s.map((b, j) => (j === k ? [+t.toFixed(2), b[1]] : b))).safe;
  let lo = ta, hi = ta;
  let last = []; for (let t = ta - STEP; t >= Math.max(prev + 0.01, ta - 1.2); t -= STEP) { const ok = test(t); last.push(ok); if (last.length > 6) last.shift(); if (last.filter((x) => !x).length > 1) break; if (ok) lo = t; }
  last = []; for (let t = ta + STEP; t <= Math.min(next - 0.01, ta + 1.2); t += STEP) { const ok = test(t); last.push(ok); if (last.length > 6) last.shift(); if (last.filter((x) => !x).length > 1) break; if (ok) hi = t; }
  const open = lo <= Math.max(prev + 0.01, ta - 1.2) + STEP && hi >= Math.min(next - 0.01, ta + 1.2) - STEP;
  return open ? 9 : +(hi - lo + STEP).toFixed(2);
}
function score(s, floor) {
  const r = sim(s); if (!r.safe || (SP && !r.all) || r.t > TM) return -1;
  const gaps = s.map((a, k) => a[0] - (k ? s[k - 1][0] : 0)); if (Math.max(...gaps) > GAP + 1e-9) return -1;
  let m = 9;
  for (let k = 0; k < s.length; k++) { const w = win(s, k); m = Math.min(m, w); if (m <= floor) return m; }
  return m;
}
let best = F.clone(lv.solution), bs = score(best, -1);
console.log('start', bs, JSON.stringify(best));
for (let pass = 0; pass < PASSES; pass++) {
  let improved = false;
  for (let k = 0; k < best.length; k++) {
    const prev = k ? best[k - 1][0] : 0.05, next = k < best.length - 1 ? best[k + 1][0] : best[k][0] + 1.5;
    for (let t = prev + 0.05; t <= next - 0.05; t += CAND) {
      const s = F.clone(best); s[k][0] = +t.toFixed(2);
      const sc = score(s, bs);
      if (sc > bs + 1e-9 && spareOf(s).every((n) => spare0.includes(n))) { bs = sc; best = s; improved = true; console.log('pass', pass, 'k', k, 'min', bs, JSON.stringify(best)); if (OUT) { const o = F.clone(lv); o.solution = best; fs.writeFileSync(OUT, JSON.stringify(o)); } }
    }
  }
  if (!improved) break;
}
console.log('best', bs, JSON.stringify(best));
