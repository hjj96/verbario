// where she ends up for each moment of action k (the rest of the solution as it is): the first ledge she lands on, or lost
// usage: node landing.js level.json k from to step
const fs = require('fs'), C = require('../../../src/core.js'), I = C.idx;
const lv = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
const k = +process.argv[3], from = +process.argv[4], to = +process.argv[5], step = +process.argv[6];
for (let t = from; t <= to + 1e-9; t += step) {
  const sol = lv.solution.map((a, j) => (j === k ? [+t.toFixed(3), a[1]] : a));
  const w = new C.World(lv, { cosmetic: false });
  const acts = sol.map((a) => ({ t: a[0], ids: a[1], done: false }));
  let rel = null, land = null, apex = 1e9;
  while (w.t < 9 && w.status === 'play') {
    for (const a of acts) if (!a.done && w.t >= a.t) { a.done = true; a.ids.forEach((id) => w.cutAction(id)); }
    w.step();
    const p = w.puppets[0], cx = (p.x[I.LS] + p.x[I.RS] + p.x[I.LP] + p.x[I.RP]) / 4, cy = (p.y[I.LS] + p.y[I.RS] + p.y[I.LP] + p.y[I.RP]) / 4;
    for (const e of w.events) if (e.type === 'lastcut' && !rel) rel = [w.t, cx, cy, (cx - (p.px[I.LS] + p.px[I.RS] + p.px[I.LP] + p.px[I.RP]) / 4) / C.DT];
    w.events.length = 0;
    if (rel) apex = Math.min(apex, cy);
    if (rel && !land && w.t > rel[0] + 0.1) { for (let i = 0; i < 13; i++) if (p.cn[i]) { land = [w.t, cx, cy]; break; } }
  }
  const P = w.puppets[0], cx = (P.x[I.LS] + P.x[I.RS] + P.x[I.LP] + P.x[I.RP]) / 4;
  console.log(t.toFixed(2), w.status.padEnd(5), rel ? 'free at ' + rel[0].toFixed(2) + ' (' + rel[1].toFixed(0) + ',' + rel[2].toFixed(0) + ') vx ' + rel[3].toFixed(0) : '', land ? 'lands ' + land[1].toFixed(0) + ',' + land[2].toFixed(0) : '', 'end x ' + cx.toFixed(0));
}
