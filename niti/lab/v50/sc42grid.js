// sc42 Balloon and Two Snips (v50), made from sc35 Knife on a Balloon (v49). The knife on the balloon is gone: the balloon
// presses a button under a shelf below her swing, and the button closes a second pair of scissors on the right cable. For
// each variant: the bands of balloon releases (after the sandbag at 0.29 s) that save her with all three sparks.
// usage: node lab/v50/sc42grid.js [--pick]   (--pick: only the variant that went into the game)
const C = require('../../src/core.js');
const orig = JSON.parse(require('fs').readFileSync(__dirname + '/lv/sc35-v49.json', 'utf8'));
function make(o) {
  const lv = JSON.parse(JSON.stringify(orig));
  lv.weights[0] = { x: o.bx, y: o.by, r: 14, m: 10, lift: o.lift };
  lv.strings[2] = { w: 0, x: o.bx, y: o.by + 70 };
  lv.platforms = [[o.d0, 600, o.d1, 600, 'door'], [322, 206, 390, 206], [340, 200, 372, 200, 'plate'],
    [o.bx - 30, o.ly, o.bx + 30, o.ly], [o.bx - 16, o.ly + 6, o.bx + 16, o.ly + 6, 'plate']];
  if (o.wall) lv.platforms.push([o.d0 - 4, 500, o.d0 - 4, 600]);
  lv.wires = [[2, 'r0'], [4, 'r1']];
  lv.rigs = [{ t: 'snip', cx: 56, cy: 126, ang: 180, open: 30, T: 0.16 }, { t: 'snip', cx: 258, cy: 128, ang: 180, open: 30, T: 0.16 }];
  lv.blades = [{ rig: 0, side: -1, len: 56 }, { rig: 0, side: 1, len: 56 }, { rig: 1, side: -1, len: 72 }, { rig: 1, side: 1, len: 72 }];
  return lv;
}
function bands(lv) {
  const ok = [];
  for (let t = 0.4; t <= 4.6; t += 0.02) {
    const r = C.simulate(lv, [[0.29, [3]], [+t.toFixed(2), [2]]], { maxT: 14 });
    ok.push(r.status === 'safe' ? r.sparks : -1);
  }
  const out = []; let s = -1;
  for (let i = 0; i <= ok.length; i++) {
    const g = i < ok.length && ok[i] === 3;
    if (g && s < 0) s = i;
    if (!g && s >= 0) { out.push([+(0.4 + s * 0.02).toFixed(2), +(0.4 + (i - 1) * 0.02).toFixed(2)]); s = -1; }
  }
  return { out, best: out.reduce((m, b) => Math.max(m, b[1] - b[0] + 0.02), 0) };
}
const PICK = { bx: 265, ly: 400, by: 600, lift: 0.8, d0: 94, d1: 166, wall: 1 };
module.exports = { make, PICK };
if (require.main === module) {
  const grid = [];
  if (process.argv.includes('--pick')) grid.push(PICK);
  else for (const bx of [265, 285]) for (const ly of [400, 430]) for (const by of [560, 600]) for (const lift of [0.8, 1.2]) for (const wall of [0, 1])
    grid.push({ bx, ly, by, lift, d0: wall ? 94 : 102, d1: wall ? 166 : 158, wall });
  for (const o of grid) { const b = bands(make(o)); console.log(JSON.stringify(o), 'widest', b.best.toFixed(2), JSON.stringify(b.out)); }
}
