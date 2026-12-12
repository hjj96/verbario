// for each moment of action k: how close the free puppet's hands come to an open palm, where and when
// usage: node reach.js level.json k from to step [--pal 0]
const fs = require('fs'), C = require('../../../src/core.js'), I = C.idx;
const lv = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
const k = +process.argv[3], from = +process.argv[4], to = +process.argv[5], step = +process.argv[6];
const HANDS = [I.LH, I.RH];
for (let t = from; t <= to + 1e-9; t += step) {
  const sol = lv.solution.map((a, j) => (j === k ? [+t.toFixed(3), a[1]] : a)).filter((a, j) => j <= k);
  const w = new C.World(lv, { cosmetic: false });
  const q = w.palms[0], P = w.puppets[q.pid];
  const acts = sol.map((a) => ({ t: a[0], ids: a[1], done: false }));
  let best = 1e9, at = null, grip = null;
  while (w.t < t + 2.5) {
    for (const a of acts) if (!a.done && w.t >= a.t) { a.done = true; for (const id of a.ids) w.cutAction(id); }
    w.step();
    for (const e of w.events) if (e.type === 'grip') grip = w.t.toFixed(2);
    w.events.length = 0;
    for (const p of w.puppets) {
      if (p === P || p.mode !== 'phys' || w.heldUp(p.id)) continue;
      for (const j of HANDS) { const d = Math.hypot(p.x[j] - P.x[q.part], p.y[j] - P.y[q.part]); if (d < best) { best = d; at = [w.t.toFixed(2), p.x[j].toFixed(0), p.y[j].toFixed(0)]; } }
    }
    if (w.status !== 'play') break;
  }
  console.log(t.toFixed(2), 'closest', best.toFixed(0), at ? 'at t=' + at[0] + ' hand ' + at[1] + ',' + at[2] : '', 'palm', P.x[q.part].toFixed(0) + ',' + P.y[q.part].toFixed(0), grip ? 'GRIP ' + grip : '');
}
