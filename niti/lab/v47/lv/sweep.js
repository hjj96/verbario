// try action k of the solution at many moments: the result of each, and where the puppet crosses a few lines
// usage: node sweep.js level.json k from to step [--x 250,300] [--sol JSON]
const fs = require('fs'), C = require('../../../src/core.js'), I = C.idx;
const lv = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
const k = +process.argv[3], from = +process.argv[4], to = +process.argv[5], step = +process.argv[6];
const opt = (n) => { const i = process.argv.indexOf(n); return i > 0 ? process.argv[i + 1] : null; };
const xs = opt('--x') ? opt('--x').split(',').map(Number) : [];
const base = opt('--sol') ? JSON.parse(opt('--sol')) : lv.solution;
const cen = (p) => [(p.x[I.LS] + p.x[I.RS] + p.x[I.LP] + p.x[I.RP]) / 4, (p.y[I.LS] + p.y[I.RS] + p.y[I.LP] + p.y[I.RP]) / 4];
for (let t = from; t <= to + 1e-9; t += step) {
  const sol = base.map((a, j) => (j === k ? [+t.toFixed(3), a[1]] : a));
  const w = new C.World(lv, { cosmetic: false });
  const acts = sol.map((a) => ({ t: a[0], ids: a[1], done: false }));
  const ev = [], cross = xs.map(() => null);
  let prev = null;
  const T = lv.size ? 18 : 12;
  while (w.t < T) {
    for (const a of acts) if (!a.done && w.t >= a.t) { a.done = true; for (const id of a.ids) w.cutAction(id); }
    w.step();
    for (const e of w.events) if (['hoop', 'gate', 'grip', 'wing', 'knock', 'press', 'leak', 'bounce', 'thrown', 'spark', 'catch'].includes(e.type)) ev.push(e.type + (e.id != null ? e.id : '') + '@' + w.t.toFixed(2));
    w.events.length = 0;
    const c = cen(w.puppets[0]);
    if (prev) xs.forEach((x, j) => { if (cross[j] == null && (prev[0] - x) * (c[0] - x) <= 0) cross[j] = c[1].toFixed(0); });
    prev = c;
    if (w.status !== 'play') break;
    if (w.allSafe() && acts.every((a) => a.done)) break;
  }
  const sp = w.sparks.filter((s) => s.taken).length;
  console.log(t.toFixed(2), w.allSafe() ? 'SAFE' : w.status, sp + '/' + w.sparks.length, xs.length ? 'y@x ' + cross.join(' ') : '', ev.slice(0, 8).join(' '));
}
