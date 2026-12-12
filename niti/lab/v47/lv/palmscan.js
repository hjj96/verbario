// where to hang the catcher: for each place of her open palm, at which release moments the flyer is caught
const fs = require('fs'), C = require('../../../src/core.js');
const lv0 = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
const [x0, x1, y0, y1, st] = process.argv[3].split(',').map(Number);
const [t0, t1, ts] = process.argv[4].split(',').map(Number);
for (let py = y0; py <= y1; py += st) {
  let row = '';
  for (let px = x0; px <= x1; px += st) {
    const lv = JSON.parse(JSON.stringify(lv0));
    const cx = px + 6, cy = py - 45;
    lv.puppets[0].x = cx; lv.puppets[0].y = cy; lv.strings[0].x = cx - 8; lv.strings[1].x = cx + 8;
    let s = '';
    for (let t = t0; t <= t1 + 1e-9; t += ts) {
      const w = new C.World(lv, { cosmetic: false });
      const acts = [[0.3, [2]], [t, [3]]].map((a) => ({ t: a[0], ids: a[1], done: false }));
      let g = false;
      while (w.t < t + 1.4 && !g) { for (const a of acts) if (!a.done && w.t >= a.t) { a.done = true; a.ids.forEach((i) => w.cutAction(i)); } w.step(); for (const e of w.events) if (e.type === 'grip') g = true; w.events.length = 0; }
      s += g ? '#' : '.';
    }
    row += (px + ',' + py).padEnd(8) + s + '  ';
  }
  console.log(row);
}
