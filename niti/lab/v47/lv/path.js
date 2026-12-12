// where the puppets go: torso every dt, events, the end
// usage: node path.js level.json [solutionJSON] [--dt 0.1] [--t 8]
const fs = require('fs'), C = require('../../../src/core.js'), I = C.idx;
const lv = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
const sol = process.argv[3] && process.argv[3][0] === '[' ? JSON.parse(process.argv[3]) : lv.solution;
const arg = (k, d) => { const i = process.argv.indexOf(k); return i > 0 ? +process.argv[i + 1] : d; };
const dt = arg('--dt', 0.1), T = arg('--t', lv.size ? 18 : 12);
const w = new C.World(lv, { cosmetic: false });
const acts = sol.map((a) => ({ t: a[0], ids: a[1], done: false }));
const cen = (p) => [(p.x[I.LS] + p.x[I.RS] + p.x[I.LP] + p.x[I.RP]) / 4, (p.y[I.LS] + p.y[I.RS] + p.y[I.LP] + p.y[I.RP]) / 4];
let next = 0;
while (w.t < T) {
  for (const a of acts) if (!a.done && w.t >= a.t) { a.done = true; for (const id of a.ids) w.cutAction(id); console.log(w.t.toFixed(2), 'ACT', JSON.stringify(a.ids)); }
  w.step();
  for (const e of w.events) if (!['impact', 'rope'].includes(e.type)) console.log(w.t.toFixed(2), e.type, JSON.stringify(e).slice(0, 120));
  w.events.length = 0;
  if (w.t >= next) {
    next += dt;
    console.log('  ' + w.t.toFixed(2), w.puppets.map((p) => p.mode[0] + ' ' + cen(p).map((v) => v.toFixed(0)).join(',') + ' v' + (((p.x[I.LS] - p.px[I.LS]) / C.DT) | 0) + ',' + (((p.y[I.LS] - p.py[I.LS]) / C.DT) | 0)).join(' | ')
      + (w.weights.length ? '  W ' + w.weights.map((q) => q.x.toFixed(0) + ',' + q.y.toFixed(0) + (q.sand ? ' m' + q.m.toFixed(1) : '')).join(' ') : '')
      + (w.pins.length ? '  P ' + w.pins.map((q) => (q.up ? 'U' : 'f')).join('') : ''));
  }
  if (w.status !== 'play') break;
}
const r = C.simulate(lv, sol, { maxT: T });
console.log('status', w.status, 'sim', r.status, r.sparks + '/' + r.of);
