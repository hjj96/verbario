// the torso (and hands, feet) of each puppet along the solution, every dt while moving: to place sparks on the way
// usage: node track.js level.json [dt]
const fs = require('fs'), C = require('../../../src/core.js'), I = C.idx;
const lv = JSON.parse(fs.readFileSync(process.argv[2], 'utf8')); const dt = +(process.argv[3] || 0.1);
const w = new C.World(lv, { cosmetic: false }); w.sparks = [];
const acts = lv.solution.map((a) => ({ t: a[0], ids: a[1], done: false }));
let next = 0;
while (w.t < 14) {
  for (const a of acts) if (!a.done && w.t >= a.t) { a.done = true; for (const id of a.ids) w.cutAction(id); }
  w.step();
  if (w.t >= next) {
    next += dt;
    console.log(w.t.toFixed(2), w.puppets.map((p) => p.mode === 'phys' ? 'T' + [(p.x[I.LS] + p.x[I.RS] + p.x[I.LP] + p.x[I.RP]) / 4, (p.y[I.LS] + p.y[I.RS] + p.y[I.LP] + p.y[I.RP]) / 4].map(Math.round) + ' H' + [p.x[I.HEAD], p.y[I.HEAD]].map(Math.round) + ' F' + [(p.x[I.LF] + p.x[I.RF]) / 2, (p.y[I.LF] + p.y[I.RF]) / 2].map(Math.round) : p.mode).join(' | '));
  }
  if (w.status !== 'play' || (w.allSafe() && acts.every((a) => a.done))) break;
}
