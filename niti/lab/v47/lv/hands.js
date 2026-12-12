// the hands of puppet p along the first k actions of the solution: where they are, how fast, every dt
// usage: node hands.js level.json p k [dt] [T]
const fs = require('fs'), C = require('../../../src/core.js'), I = C.idx;
const lv = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
const pid = +process.argv[3], k = +process.argv[4], dt = +(process.argv[5] || 0.05), T = +(process.argv[6] || 2.5);
const w = new C.World(lv, { cosmetic: false });
const acts = lv.solution.slice(0, k).map((a) => ({ t: a[0], ids: a[1], done: false }));
let next = 0;
while (w.t < T) {
  for (const a of acts) if (!a.done && w.t >= a.t) { a.done = true; for (const id of a.ids) w.cutAction(id); }
  w.step();
  if (w.t >= next) {
    next += dt;
    const p = w.puppets[pid], f = (j) => p.x[j].toFixed(0) + ',' + p.y[j].toFixed(0), v = (j) => ((p.x[j] - p.px[j]) / C.DT).toFixed(0) + ',' + ((p.y[j] - p.py[j]) / C.DT).toFixed(0);
    const cx = (p.x[I.LS] + p.x[I.RS] + p.x[I.LP] + p.x[I.RP]) / 4, cy = (p.y[I.LS] + p.y[I.RS] + p.y[I.LP] + p.y[I.RP]) / 4;
    console.log(w.t.toFixed(2), 'LH', f(I.LH), 'RH', f(I.RH), 'v', v(I.RH), 'torso', cx.toFixed(0) + ',' + cy.toFixed(0), p.mode);
  }
}
