// Hill-climb a level's geometry towards a higher difficulty index (the audit's), keeping it fair:
// the intended moves still win with all sparks (moments re-centred), windows (others fixed) stay >= MINW,
// random play stays rare, nothing new becomes unneeded, layout passes, tempo limits hold.
// usage: node harden.js level.json spec.json [--iters 40] [--seed 3] [--minw 0.3] [--maxrand 0.05] [--t0min 0.3] [--ease] [--out f]
// --ease: the other way, towards a lower index (wider windows, more forgiving moments), random play still rare
// spec.params: [path, delta, decimals?] or {"group":[paths], "d":delta}  (a group moves together)
const fs = require('fs'); const F = require('../fix/fixlib.js'); const H = require('./hardlib.js'); const M = require('../../mechcheck.js');
const args = process.argv.slice(2);
const opt = (k, d) => { const i = args.indexOf('--' + k); return i >= 0 ? args[i + 1] : d; };
const lv0 = JSON.parse(fs.readFileSync(args[0], 'utf8')); const spec = JSON.parse(fs.readFileSync(args[1], 'utf8'));
const ITERS = +opt('iters', 40), MINW = +opt('minw', 0.3), OUT = opt('out', null), MAXR = +opt('maxrand', 0.05), EASE = args.includes('--ease'), T0 = +opt('t0min', 0.3);
let seed = +opt('seed', 3);
const rnd = () => { seed = (seed * 16807) % 2147483647; return (seed - 1) / 2147483646; };
const get = (o, p) => p.split('.').reduce((a, k) => a[k], o);
const set = (o, p, v) => { const ks = p.split('.'); const last = ks.pop(); ks.reduce((a, k) => a[k], o)[last] = v; };
const maxT = lv0.size ? 18 : 12;
const far = 5000;
function parts(l) {
  const out = [];
  (l.hooks || []).forEach((h, k) => { if (Array.isArray(h)) out.push(['h' + k, (c) => { const q = c.hooks[k]; q[0] += far; q[1] += far; if (q[2] != null) { q[2] += far; q[3] += far; } }]); });
  (l.platforms || []).forEach((p, k) => { const f = p.slice(4).filter((v) => typeof v === 'string').join(' '); if (/pad|slide/.test(f)) out.push([(/pad/.test(f) ? 'pad' : 'slide') + k, (c) => { const q = c.platforms[k]; q[0] += far; q[2] += far; q[1] += far; q[3] += far; }]); });
  (l.harps || []).forEach((h, k) => out.push(['harp' + k, (c) => { const q = c.harps[k]; q.x1 += far; q.x2 += far; q.y1 += far; q.y2 += far; }]));
  return out;
}
const spareOf = (l) => parts(l).filter(([n, off]) => { const c = F.clone(l); off(c); try { return F.trun(c, c.solution, maxT).safe; } catch (e) { return false; } }).map((x) => x[0]);
const spare0 = spareOf(lv0);
const sig0 = M.runSig(lv0, lv0.solution).sig;  // the mechanics the level is built around must stay in play
function evaluate(lv) {
  if (F.layout().check(lv).length) return null;
  const orig = lv.solution;
  const okOrig = F.trun(lv, orig, maxT).all;
  {
    // re-time: centre each action's window; keep the old moments if the centred set no longer wins
    const c = F.centre(lv, lv.solution); if (!c && !okOrig) return null; if (c) lv.solution = c.sol;
  }
  if (lv.solution[0][0] < T0) { lv.solution = lv.solution.map((a) => [+(a[0] + T0 - lv.solution[0][0]).toFixed(2), a[1]]); }
  let r = F.trun(lv, lv.solution, maxT);
  if (!r.all) { if (!okOrig || orig[0][0] < T0) return null; lv.solution = orig; r = F.trun(lv, orig, maxT); }
  const tempoOk = (sol, rr) => { const g = sol.map((a, k) => a[0] - (k ? sol[k - 1][0] : 0)); return rr.t <= (spec.maxT || 7) && Math.max(...g) <= (spec.maxGap || 2.5); };
  if (!tempoOk(lv.solution, r)) {
    if (!okOrig || orig[0][0] < T0 || lv.solution === orig) return null;
    lv.solution = orig; r = F.trun(lv, orig, maxT); if (!r.all || !tempoOk(orig, r)) return null;
  }
  if (!spareOf(lv).every((n) => spare0.includes(n))) return null;
  { const ms = M.runSig(lv, lv.solution); if (ms.empty.length || ms.sig !== sig0) return null; }
  const h = H.hardness(lv);
  if (h.minW < MINW || h.rand > MAXR) return null;
  return h;
}
let best = F.clone(lv0); let bestE = evaluate(best);
if (!bestE) { console.log('base fails'); process.exit(1); }
console.log('base', JSON.stringify(bestE));
for (let it = 0; it < ITERS; it++) {
  const lv = F.clone(best); const n = 1 + Math.floor(rnd() * 2); const changed = [];
  for (let q = 0; q < n; q++) {
    const P = spec.params[Math.floor(rnd() * spec.params.length)];
    if (Array.isArray(P)) { const [p, d, dec] = P; const v = get(lv, p) + (rnd() * 2 - 1) * d; set(lv, p, dec ? +v.toFixed(dec) : Math.round(v)); changed.push(p); }
    else { const dv = Math.round((rnd() * 2 - 1) * P.d); for (const p of P.group) set(lv, p, get(lv, p) + dv); changed.push(P.group[0] + '+' + dv); }
  }
  const e = evaluate(lv);
  if (e && (EASE ? e.hard < bestE.hard - 0.05 : e.hard > bestE.hard + 0.05)) { best = lv; bestE = e; console.log('it', it, JSON.stringify(e), 'changed', changed.join(','), 'sol', JSON.stringify(lv.solution)); if (OUT) fs.writeFileSync(OUT, JSON.stringify(best)); }
}
console.log('best', JSON.stringify(bestE));
if (OUT) fs.writeFileSync(OUT, JSON.stringify(best));
