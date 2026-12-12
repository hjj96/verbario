// Helpers for repairing levels: tracked runs, release sweeps, landing tests, ablation, quick quality numbers.
const G = require('../../genlib.js');
const C = G.C, I = G.I;
const L = require('../../../src/levels.js');
const clone = (o) => JSON.parse(JSON.stringify(o));
const byId = (id) => clone(L.find((l) => l.id === id));
// a run that records torso every step, hook catches, every event and the moment each action fired
function trun(lv, acts, maxT, opt) {
  opt = opt || {};
  const w = new C.World(lv, { cosmetic: false });
  const A = acts.map((a) => ({ t: a[0], ids: a[1], done: false }));
  const tr = [], ev = [], catches = [];
  while (w.t < maxT) {
    for (const a of A) if (!a.done && w.t >= a.t) { a.done = true; a.ids.forEach((i) => w.cutAction(i)); }
    const before = w.hooks.map((h) => h.state);
    w.step();
    w.hooks.forEach((h, i) => { if (before[i] === 'ready' && h.state === 'holding') catches.push([i, +w.t.toFixed(3)]); });
    for (const e of w.events || []) ev.push([e.type, +w.t.toFixed(3), e]);
    if (w.events) w.events.length = 0;
    const p = w.puppets[opt.pup || 0];
    if (p.mode === 'phys') { const c = G.torso(p); tr.push([+w.t.toFixed(3), c[0], c[1], w.hasStrings(p.id) ? 1 : 0, p.x[I.LH], p.y[I.LH], p.x[I.RH], p.y[I.RH]]); }
    if (w.status === 'lost' || w.status === 'won') break;
    if (!opt.full && w.allSafe() && A.every((a) => a.done)) break;
  }
  return { w, tr, ev, catches, safe: w.allSafe(), all: w.allSafe() && w.sparks.every((s) => s.taken), t: w.t, sparks: w.sparks.filter((s) => s.taken).length };
}
const safe = (lv, acts, maxT) => trun(lv, acts, maxT || (lv.size ? 18 : 12)).safe;
// contiguous window of action k with the others fixed
function windowOf(lv, sol, k, step) {
  step = step || 0.02;
  const t0 = sol[k][0], prev = k ? sol[k - 1][0] : 0, next = k < sol.length - 1 ? sol[k + 1][0] : t0 + 3;
  const test = (t) => safe(lv, sol.map((a, j) => (j === k ? [t, a[1]] : a)));
  if (!test(t0)) return null;
  let lo = t0, hi = t0;
  for (let t = t0 - step; t >= Math.max(prev + 0.01, t0 - 1.2); t -= step) { if (test(t)) lo = t; else break; }
  for (let t = t0 + step; t <= Math.min(next - 0.01, t0 + 1.2); t += step) { if (test(t)) hi = t; else break; }
  return { lo: +lo.toFixed(2), hi: +hi.toFixed(2), w: +(hi - lo + step).toFixed(2) };
}
function centre(lv, sol) {
  const s = clone(sol), wins = [];
  for (let k = 0; k < s.length; k++) {
    const w = windowOf(lv, s, k);
    if (!w) return null;
    s[k][0] = +((w.lo + w.hi) / 2).toFixed(2);
    wins.push(w.w);
  }
  return safe(lv, s) ? { sol: s, wins } : null;
}
// random play like the audit: random strings and hooks, random grouping and moments
let seed = 4242;
const rnd = () => { seed = (seed * 16807) % 2147483647; return (seed - 1) / 2147483646; };
function randRate(lv, N, tEnd) {
  const base = new C.World(lv, { cosmetic: false });
  const pool = base.strings.filter((s) => !s.cable).map((s) => s.id).concat(base.hooks.map((h, k) => 'h' + k)).concat(base.master ? ['m'] : []);
  let wins = 0;
  for (let k = 0; k < N; k++) {
    const n = 1 + Math.floor(rnd() * Math.min(5, pool.length));
    const pick = pool.slice().sort(() => rnd() - 0.5).slice(0, n);
    const slots = 1 + Math.floor(rnd() * n);
    const times = Array.from({ length: slots }, () => 0.25 + rnd() * (tEnd - 0.25)).sort((a, b) => a - b);
    const acts = times.map((t) => [t, []]);
    pick.forEach((id, i) => acts[i < slots ? i : Math.floor(rnd() * slots)][1].push(id));
    base.harps.forEach((h, q) => { if (rnd() < 0.3) return; const t = 0.25 + rnd() * (tEnd - 0.25), d = h.d[Math.floor(rnd() * h.d.length)]; acts.push([t, ['g' + q + '=' + d]], [t + 0.3 + rnd() * 0.6, ['g' + q + '!']]); });
    acts.sort((a, b) => a[0] - b[0]);
    if (safe(lv, acts)) wins++;
  }
  return wins / N;
}
// one big swipe over every cuttable string at a few moments
function bigSwipe(lv) {
  const base = new C.World(lv, { cosmetic: false });
  const cuttable = base.strings.filter((s) => !s.cable).map((s) => s.id).concat(base.master ? ['m'] : []);
  if (cuttable.length < 2) return null;
  for (const T of [0.3, 0.6, 1, 1.5, 2, 3]) if (safe(lv, [[T, cuttable]])) return T;
  return null;
}
const layout = () => require('../../layout.js');
module.exports = { G, C, I, L, clone, byId, trun, safe, windowOf, centre, randRate, bigSwipe, layout };
// sparks at chosen moments of the intended run: picks = [[tFrom, tTo], ...] (seconds); each spark goes to the first
// torso point in its range that is clear of the layout; returns null if any range has no clear point
function sparksAt(lv, picks, opt) {
  opt = opt || {};
  const r = trun(lv, lv.solution, lv.size ? 20 : 14);
  const out = [];
  for (const [a, b] of picks) {
    const pts = r.tr.filter((q) => q[0] >= a && q[0] <= b);
    const order = opt.mid ? pts.slice().sort((p, q) => Math.abs(p[0] - (a + b) / 2) - Math.abs(q[0] - (a + b) / 2)) : pts;
    let got = null;
    for (const q of order) {
      const s = [Math.round(q[1]), Math.round(q[2])];
      if (out.some((o) => Math.hypot(o[0] - s[0], o[1] - s[1]) < 40)) continue;
      const test = clone(lv); test.sparks = out.concat([s]);
      if (layout().check(test).some((x) => /spark/.test(x.a + x.b))) continue;
      got = s; break;
    }
    if (!got) return null;
    out.push(got);
  }
  return out;
}
const tracePts = (lv, acts, every) => trun(lv, acts || lv.solution, lv.size ? 20 : 14).tr.filter((q, i) => i % (every || 12) === 0).map((q) => q[0].toFixed(2) + ':' + Math.round(q[1]) + ',' + Math.round(q[2]) + (q[3] ? 'h' : ''));
module.exports.sparksAt = sparksAt; module.exports.tracePts = tracePts;
// reactive window: action k may move if either the later actions stay put or they move with it (the player waits for
// what she sees); the contiguous range around the stored moment
function windowR(lv, sol, k, step) {
  step = step || 0.02;
  const t0 = sol[k][0], prev = k ? sol[k - 1][0] : 0;
  const test = (t) => safe(lv, sol.map((a, j) => (j === k ? [t, a[1]] : a))) || safe(lv, sol.map((a, j) => (j >= k ? [+(a[0] + t - t0).toFixed(3), a[1]] : a)));
  if (!test(t0)) return null;
  let lo = t0, hi = t0;
  for (let t = t0 - step; t >= Math.max(prev + 0.01, t0 - 1.2); t -= step) { if (test(t)) lo = t; else break; }
  for (let t = t0 + step; t <= t0 + 1.2; t += step) { if (test(t)) hi = t; else break; }
  return { lo: +lo.toFixed(2), hi: +hi.toFixed(2), w: +(hi - lo + step).toFixed(2) };
}
module.exports.windowR = windowR;
