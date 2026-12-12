// run a level JSON with a solution, print events and where the puppets end up
// usage: node run.js level.json [solutionJSON] [--trace]
const fs = require('fs'), C = require('../../../src/core.js');
const lv = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
const sol = process.argv[3] && process.argv[3][0] === '[' ? JSON.parse(process.argv[3]) : lv.solution;
const trace = process.argv.includes('--trace');
const w = new C.World(lv, { cosmetic: false });
const acts = sol.map((a) => ({ t: a[0], ids: a[1], done: false }));
const I = C.idx; let lastTr = -1;
const cen = (p) => [(p.x[I.LS] + p.x[I.RS] + p.x[I.LP] + p.x[I.RP]) / 4, (p.y[I.LS] + p.y[I.RS] + p.y[I.LP] + p.y[I.RP]) / 4];
while (w.t < 14) {
  for (const a of acts) if (!a.done && w.t >= a.t) { a.done = true; for (const id of a.ids) w.cutAction(id); }
  w.step();
  for (const e of w.events) if (!['impact', 'cut', 'rope'].includes(e.type) || process.argv.includes('--all')) console.log(w.t.toFixed(2), e.type, JSON.stringify(e).slice(0, 140));
  w.events.length = 0;
  if (trace && Math.floor(w.t * 4) !== lastTr) { lastTr = Math.floor(w.t * 4); console.log('  t', w.t.toFixed(2), w.puppets.map((p) => p.mode + ' ' + cen(p).map((v) => v.toFixed(0)).join(',')).join(' | '), (w.pins || []).map((q) => (q.up ? 'U' : 'F') + q.bx.toFixed(0) + ',' + q.by.toFixed(0)).join(' '), w.weights.map((q) => 'w' + q.x.toFixed(0) + ',' + q.y.toFixed(0) + (q.sand ? ' m' + q.m.toFixed(1) : '')).join(' ')); }
  if (w.status !== 'play') break;
  if (w.allSafe() && acts.every((a) => a.done)) break;
}
const r = C.simulate(lv, sol, { maxT: 14 });
console.log('status', w.status, 'safe', w.allSafe(), 't', w.t.toFixed(2), 'sim', r.status, r.sparks + '/' + r.of);
