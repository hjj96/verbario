// The audit's difficulty index for one level object, computed the same way as aud.js + score.py
// (random play, right moves at random moments, windows with the others fixed, needed actions).
// Common random numbers: every call restarts the same seed, so two variants of a level are compared fairly.
const C = require('../../../src/core.js');
function sim(lv, actions, maxT) {
  const w = new C.World(lv, { cosmetic: false });
  const acts = actions.map((a) => ({ t: a[0], ids: a[1], done: false })).sort((a, b) => a.t - b.t);
  while (w.t < maxT) {
    for (const a of acts) if (!a.done && w.t >= a.t) { a.done = true; for (const id of a.ids) w.cutAction(id); }
    w.step();
    if (w.events) w.events.length = 0;
    if (w.status === 'lost' || w.status === 'won') break;
    if (w.allSafe() && acts.every((a) => a.done)) break;
  }
  const safe = w.allSafe();
  return { safe, all: safe && w.sparks.every((s) => s.taken), t: w.t };
}
function hardness(lv, opt) {
  opt = opt || {};
  const N = opt.N || 300;
  let seed = 12345;
  const rnd = () => { seed = (seed * 16807) % 2147483647; return (seed - 1) / 2147483646; };
  const base = new C.World(lv, { cosmetic: false });
  const sol = lv.solution;
  const solRun = sim(lv, sol, lv.size ? 20 : 16);
  const maxT = Math.max(lv.size ? 18 : 12, solRun.t + 3);
  const pool = base.strings.filter((s) => !s.cable).map((s) => s.id).concat(base.hooks.map((h, k) => 'h' + k)).concat(base.master ? ['m'] : []);
  const last = sol[sol.length - 1][0];
  const tEnd = Math.max(3, last + 1.2);
  const cars = (lv.rigs || []).map((r, k) => (r.t === 'car' && r.notches ? { k, n: r.notches } : null)).filter(Boolean);
  const handles = base.handles || [];
  let rWins = 0;
  for (let k = 0; k < N; k++) {
    const n = 1 + Math.floor(rnd() * Math.min(5, pool.length));
    const pick = pool.slice().sort(() => rnd() - 0.5).slice(0, n);
    const slots = 1 + Math.floor(rnd() * n);
    const times = Array.from({ length: slots }, () => 0.25 + rnd() * (tEnd - 0.25)).sort((a, b) => a - b);
    const acts = times.map((t) => [t, []]);
    pick.forEach((id, i) => acts[i < slots ? i : Math.floor(rnd() * slots)][1].push(id));
    base.harps.forEach((h, q) => {
      if (rnd() < 0.3) return;
      const t = 0.25 + rnd() * (tEnd - 0.25), d = h.d[Math.floor(rnd() * h.d.length)];
      acts.push([t, ['g' + q + '=' + d]], [t + 0.3 + rnd() * 0.6, ['g' + q + '!']]);
    });
    handles.forEach((h, q) => { for (let m = 0; m < 2; m++) { if (rnd() < (m ? 0.6 : 0.25)) continue; acts.push([0.25 + rnd() * (tEnd - 0.25), ['r' + q + '=' + h.notches[Math.floor(rnd() * h.notches.length)]]]); } });
    cars.forEach((c) => { for (let m = 0; m < 2; m++) { if (rnd() < (m ? 0.6 : 0.25)) continue; acts.push([0.25 + rnd() * (tEnd - 0.25), ['c' + c.k + '=' + c.n[Math.floor(rnd() * c.n.length)]]]); } });
    acts.sort((a, b) => a[0] - b[0]);
    if (sim(lv, acts, maxT).safe) rWins++;
  }
  let tWins = 0; const NT = Math.round(N / 2);
  for (let k = 0; k < NT; k++) {
    const times = sol.map(() => 0.25 + rnd() * (tEnd - 0.25)).sort((a, b) => a - b);
    if (sim(lv, sol.map((a, i) => [times[i], a[1]]), maxT).safe) tWins++;
  }
  const STEP = 0.03;
  const windows = sol.map((a, k) => {
    const ta = a[0], prev = k ? sol[k - 1][0] : 0, next = k < sol.length - 1 ? sol[k + 1][0] : ta + 3;
    const test = (t) => sim(lv, sol.map((b, j) => (j === k ? [t, b[1]] : b)), maxT).safe;
    let lo = ta, hi = ta;
    for (let t = ta - STEP; t >= Math.max(prev + 0.01, ta - 1.2); t -= STEP) { if (!test(t)) break; lo = t; }
    for (let t = ta + STEP; t <= Math.min(next - 0.01, ta + 1.2); t += STEP) { if (!test(t)) break; hi = t; }
    const open = lo <= Math.max(prev + 0.01, ta - 1.2) + STEP && hi >= Math.min(next - 0.01, ta + 1.2) - STEP;
    return { w: +(hi - lo + STEP).toFixed(2), open };
  });
  const mw = Math.min(...windows.filter((x) => !x.open).map((x) => x.w).concat([9]));
  const drops = sol.length > 1 ? sol.map((a, k) => (sim(lv, sol.filter((b, j) => j !== k), maxT).safe ? 'free' : 'need')) : [];
  const need = sol.length > 1 ? drops.filter((d) => d === 'need').length : 1;
  const rand = rWins / N, time = tWins / NT;
  const p = time ** (1 / Math.max(1, sol.length)); const c1 = 1 - Math.min(rand / 0.1, 1), c2 = 1 - Math.min(p / 0.8, 1), c3 = mw < 9 ? Math.min(0.3 / mw, 1) : 0, c4 = Math.min((need - 1) / 3, 1);
  const hard = +(10 * (0.25 * c1 + 0.3 * c2 + 0.25 * c3 + 0.2 * c4)).toFixed(2);
  return { hard, rand: +rand.toFixed(3), time: +time.toFixed(3), minW: mw, windows: windows.map((x) => (x.open ? 'open' : x.w)), need, T: +solRun.t.toFixed(2), all: solRun.all };
}
module.exports = { hardness, sim };
if (require.main === module) {
  const lv = JSON.parse(require('fs').readFileSync(process.argv[2], 'utf8'));
  console.log(JSON.stringify(hardness(lv)));
}
